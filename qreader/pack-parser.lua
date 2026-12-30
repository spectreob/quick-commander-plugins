-- SPDX-License-Identifier: MIT AND BSD-3-Clause (see LICENSE)
--
-- Pack the assembled parser and startup code as forward ZX0 streams.
-- The parse follows the ZX0 optimizer by Einar Saukas (see unzx0/LICENSE).

-- What is known of each offset lies in arrays of numbers. A block is made only where a path may go through it.
local function optimize(data)
    local gammaBits = {1}
    for i = 2, #data do gammaBits[i] = gammaBits[i >> 1] + 2 end
    local offsetBits = {}
    for i = 1, #data do offsetBits[i] = 8 + gammaBits[((i - 1) >> 7) + 1] end
    local matches = {}                                  -- the match's length so far
    local copyBits, copyAt, copyPrev = {}, {}, {}       -- the last block copying from the offset
    local literalBits, literalAt = {}, {}               -- the literals after it
    local literals = {}                                 -- the same as a block, once a match follows
    for i = 1, #data do matches[i], literalAt[i], literals[i] = 0, false, false end
    copyBits[1], copyAt[1] = -1, 0
    local optimal, optimalBits, lengths = {[0] = {at = 0}}, {[0] = -1}, {0, 2}
    local function copy(offset)
        return {at = copyAt[offset], offset = offset, prev = copyPrev[offset]}
    end
    for at = 1, #data do
        local value, bestLengthSize = data[at], 2
        local least, from, before = math.huge, 0, nil   -- the best block up to here: no block before it, literals
        for offset = 1, math.max(1, at - 1) do
            if value == data[at - offset] then
                local literal = literals[offset]
                if literalAt[offset] then
                    literal = {bits = literalBits[offset], at = literalAt[offset], offset = 0, prev = copy(offset)}
                    literals[offset], literalAt[offset] = literal, false
                end
                if literal then
                    local bits = literal.bits + 1 + gammaBits[at - literal.at]
                    copyBits[offset], copyAt[offset], copyPrev[offset] = bits, at, literal
                    if bits < least then least, from, before = bits, offset, literal end
                end
                local matched = matches[offset] + 1
                matches[offset] = matched
                if matched >= 2 then
                    while bestLengthSize < matched do
                        local old = lengths[bestLengthSize]
                        bestLengthSize = bestLengthSize + 1
                        local newCost = optimalBits[at - bestLengthSize] + gammaBits[bestLengthSize - 1]
                        local oldCost = optimalBits[at - old] + gammaBits[old - 1]
                        lengths[bestLengthSize] = newCost <= oldCost and bestLengthSize or old
                    end
                    local size = lengths[matched]
                    local bits = optimalBits[at - size] + offsetBits[offset] + gammaBits[size - 1]
                    if copyAt[offset] ~= at or copyBits[offset] > bits then
                        copyBits[offset], copyAt[offset], copyPrev[offset] = bits, at, optimal[at - size]
                        if bits < least then least, from, before = bits, offset, optimal[at - size] end
                    end
                end
            else
                matches[offset] = 0
                local start = copyAt[offset]
                if start then
                    local size = at - start
                    local bits = copyBits[offset] + 1 + gammaBits[size] + 8 * size
                    literalBits[offset], literalAt[offset] = bits, at
                    if bits < least then least, from, before = bits, offset, nil end
                end
            end
        end
        optimalBits[at] = least
        optimal[at] = {at = at, offset = before and from or 0, prev = before or copy(from)}
    end
    return optimal[#data]
end

local function bytes_at(first, last)
    local data = {}
    for address = first, last - 1 do
        data[#data + 1] = sj.get_byte(address)
    end
    return data
end

local function packed(data)
    local output = {}
    local mask, bitByte, lowBit = 0, 0, true
    local function byte(value)
        output[#output + 1] = value
    end
    local function bit(value)
        if lowBit then
            if value and #output > 0 then output[#output] = output[#output] | 1 end
            lowBit = false
            return
        end
        if mask == 0 then
            mask, bitByte = 128, #output + 1
            byte(0)
        end
        if value then output[bitByte] = output[bitByte] | mask end
        mask = mask >> 1
    end
    local function gamma(value, invert)
        local place = 1
        while place <= value do place = place << 1 end
        place = place >> 2
        while place ~= 0 do
            bit(false)
            bit(((value & place) ~= 0) ~= invert)
            place = place >> 1
        end
        bit(true)
    end
    local last = 1
    local function write(block)
        local offset, length = block.offset, block.at - block.prev.at
        bit(offset ~= 0 and offset ~= last)
        if offset == 0 then
            gamma(length, false)
            for i = block.prev.at + 1, block.at do byte(data[i]) end
        elseif offset == last then
            gamma(length, false)
        else
            gamma(((offset - 1) >> 7) + 1, true)
            byte((127 - ((offset - 1) & 127)) << 1)
            lowBit = true
            gamma(length - 1, false)
            last = offset
        end
    end
    local path, block = {}, optimize(data)
    while block.prev do
        path[#path + 1], block = block, block.prev
    end
    for i = #path, 1, -1 do write(path[i]) end
    bit(true)
    gamma(256, true)
    return output
end

local function emit(data)
    for _, value in ipairs(data) do sj.add_byte(value) end
end

function pack_reader_parser(first, last)
    local output = packed(bytes_at(first, last))
    sj.parse_line(" org " .. first)
    emit(output)
end

function pack_reader_startup(first, pages, pointer, loader, decoder, ending, startup_room, pointer_room)
    local startup_data = packed(bytes_at(first, pages))
    local pages_data = bytes_at(pages, pointer)
    local pointer_data = packed(bytes_at(pointer, loader))
    assert(#startup_data <= startup_room, "reader startup exceeds its checkpoint staging area")
    assert(#pointer_data <= pointer_room, "reader pointer exceeds its packed storage")
    local loader_data = bytes_at(loader, decoder)
    local decoder_data = bytes_at(decoder, ending)
    sj.parse_line(" org " .. first)
    emit(loader_data)
    for _, data in ipairs({decoder_data, pointer_data, pages_data, startup_data}) do
        sj.add_byte(#data & 255)
        sj.add_byte(#data >> 8)
        emit(data)
    end
end
