; SPDX-License-Identifier: MIT (see LICENSE)
;
; HTML's names for format-html.asm: the tags with their actions (Act*, In*) and the entities with their characters.
; Another language of tags takes its own table in this one's place.
;
; The tags' names by their first letter: tagGroups the offset of each letter's names from its place there; the rest of
; a name, its action (bit 7 set), a 0 after the letter's last. The frequent ones first.
tagGroups
        db tagsA-tagGroups-0,tagsB-tagGroups-1,tagsC-tagGroups-2,tagsD-tagGroups-3
        db tagsE-tagGroups-4,tagsF-tagGroups-5,tagsNone-tagGroups-6,tagsH-tagGroups-7
        db tagsI-tagGroups-8,tagsNone-tagGroups-9,tagsK-tagGroups-10,tagsL-tagGroups-11
        db tagsM-tagGroups-12,tagsN-tagGroups-13,tagsO-tagGroups-14,tagsP-tagGroups-15
        db tagsNone-tagGroups-16,tagsNone-tagGroups-17,tagsS-tagGroups-18,tagsT-tagGroups-19
        db tagsU-tagGroups-20,tagsV-tagGroups-21,tagsNone-tagGroups-22,tagsNone-tagGroups-23
        db tagsNone-tagGroups-24,tagsNone-tagGroups-25
tagsA
        db InStyle+StyleLink+#80
        db "rticle",ActBreak+#80
        db "side",ActBreak+#80
        db "ddress",ActBreak+#80
        db 0
tagsB
        db InStyle+StyleBold+#80
        db "r",ActBr+#80
        db "lockquote",ActQuote+#80
        db "ody",ActBreak+#80
        db 0
tagsC
        db "ode",InStyle+StyleMono+#80
        db "ite",InStyle+StyleItalic+#80
        db "aption",ActBreak+#80
        db "enter",ActBreak+#80
        db 0
tagsD
        db "iv",ActBreak+#80
        db "fn",InStyle+StyleItalic+#80
        db "l",ActGap+#80
        db "t",ActBreak+#80
        db "d",ActBreak+#80
        db "etails",ActBreak+#80
        db 0
tagsE
        db "m",InStyle+StyleItalic+#80
        db 0
tagsF
        db "ooter",ActBreak+#80
        db "igure",ActBreak+#80
        db "igcaption",ActBreak+#80
        db "orm",ActBreak+#80
        db 0
tagsH
        db "1",ActHeading+#80
        db "2",ActHeading+1+#80
        db "3",ActHeading+2+#80
        db "4",ActHeading+3+#80
        db "5",ActHeading+4+#80
        db "6",ActHeading+5+#80
        db "r",ActRule+#80
        db "eader",ActBreak+#80
        db 0
tagsI
        db InStyle+StyleItalic+#80
        db "mg",InImage+#80
        db 0
tagsK
        db "bd",InStyle+StyleMono+#80
        db 0
tagsL
        db "i",ActItem+#80
        db 0
tagsM
        db "ain",ActBreak+#80
        db 0
tagsN
        db "av",ActBreak+#80
        db 0
tagsO
        db "l",ActOrdered+#80
        db 0
tagsP
        db ActGap+#80
        db "re",ActPre+#80
tagsNone                        ;(for the letters with no names)
        db 0
tagsS
        db "trong",InStyle+StyleBold+#80
        db "amp",InStyle+StyleMono+#80
        db "cript",ActScript+#80
        db "tyle",ActStyle+#80
        db "ection",ActBreak+#80
        db "ummary",ActBreak+#80
        db 0
tagsT
        db "d",InCell+#80
        db "r",ActRow+#80
        db "h",InHeadCell+#80
        db "able",ActTable+#80
        db "t",InStyle+StyleMono+#80
        db "itle",ActTitle+#80
        db "head",ActBreak+#80
        db "body",ActBreak+#80
        db "foot",ActBreak+#80
        db 0
tagsU
        db "l",ActList+#80
        db 0
tagsV
        db "ar",InStyle+StyleItalic+#80
        db 0
        assert tagsNone-tagGroups <= #FF

; The named entities: the name (its last character's bit 7 set), its character (putSign's).
entities
        db "nbs","p"+#80,7
        db "l","t"+#80,"<"
        db "g","t"+#80,">"
        db "am","p"+#80,"&"
        db "quo","t"+#80,#22
        db "apo","s"+#80,"'"
        db "laqu","o"+#80,#DD
        db "raqu","o"+#80,#DC
        db "ndas","h"+#80,#DE
        db "mdas","h"+#80,#DF
        db "helli","p"+#80,1
        db "cop","y"+#80,2
        db "re","g"+#80,3
        db "trad","e"+#80,4
        db "rar","r"+#80,5
        db "lar","r"+#80,6
        db "middo","t"+#80,"-"
        db "bul","l"+#80,"*"
        db "de","g"+#80,"o"
        db "time","s"+#80,"x"
        db "minu","s"+#80,"-"
        db "ldqu","o"+#80,#22
        db "rdqu","o"+#80,#22
        db "bdqu","o"+#80,#22
        db "lsqu","o"+#80,"'"
        db "rsqu","o"+#80,"'"
        db "sh","y"+#80,0
        db "ens","p"+#80," "
        db "ems","p"+#80," "
        db "thins","p"+#80," "
        db 0
