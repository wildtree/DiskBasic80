; ---------------------------------------------------------------------------
; fname.inc - file names for the file tools (DELETE, COPY, REN)
; Include it last: the name list (names) runs past the end of the binary.
;   "[d:]name[.ext]"   *  = the rest of the name (or extension) is anything
;                      ?  = any one character
;                      no "." = only files without an extension
; ---------------------------------------------------------------------------

; line input into lbuf (0-terminated). HL = prompt. CY: cancelled
getline:
        call PRTSTR
        ld hl,lbuf
        ld b,0
.k:     call CHGET
        call iscancel
        jp z,cancel
        cp 0Dh
        jr z,.e
        cp 08h                  ; BS / DEL
        jr z,.bs
        cp ' '+1                ; no control characters, no spaces
        jr c,.k
        ld c,a
        ld a,b
        cp lbufend-lbuf-1
        jr nc,.k
        ld a,c
        ld (hl),a
        inc hl
        inc b
        call CHPUT
        jr .k
.bs:    ld a,b
        or a
        jr z,.k
        dec hl
        dec b
        ld a,08h
        call CHPUT
        jr .k
.e:     ld (hl),0
        jp crlf

; lbuf -> 9 bytes at DE ('?' wildcards, space padded; an empty name stays
; all spaces), pdrv = drive 0..3 or FFh if none. CY: bad name
parse:  push de
        ld b,9
.sp:    ld a,' '
        ld (de),a
        inc de
        djnz .sp
        pop de
        ld a,0FFh
        ld (pdrv),a
        ld hl,lbuf
        ld a,(lbuf+1)           ; "d:"
        cp ':'
        jr nz,.n
        ld a,(hl)
        sub '1'
        cp 4
        ccf
        ret c
        ld (pdrv),a
        inc hl
        inc hl
.n:     ld a,(hl)
        cp '.'                  ; an extension without a name
        scf
        ret z
        push de
        ld b,6
        call field
        pop de
        ret c
        ld a,(hl)
        or a
        ret z
        inc hl                  ; '.'
        ex de,hl
        ld bc,6
        add hl,bc
        ex de,hl
        ld b,3
        call field
        ret c
        ld a,(hl)
        or a
        ret z
        scf
        ret

; up to B characters from HL to DE, until 0 or '.'; '*' = '?' to the end
field:  ld a,(hl)
        or a
        ret z
        cp '.'
        ret z
        cp '*'
        jr z,.star
        inc b
        dec b
        scf
        ret z                   ; too long
        ld (de),a
        inc de
        inc hl
        dec b
        jr field
.star:  inc hl
        inc b
        dec b
        jr z,field
.q:     ld a,'?'
        ld (de),a
        inc de
        djnz .q
        jr field                ; only 0 or '.' may follow

; pdrv (FFh = drive 1) -> A, drv
drvdef: ld a,(pdrv)
        inc a
        jr nz,.d
        inc a
.d:     dec a
        ld (drv),a
        ret

; OP_DELETE on drive (drv) with the pattern at HL, mode A (0 list, 1 delete).
; -> count; the names are kept at names if store <> 0. Z: ok, else A = code
delop:  push af
        push hl
        ld a,OP_DELETE
        call subop
        ld a,(drv)
        call sndbyte
        pop hl
        call snd9
        pop af
        call sndbyte
        xor a
        ld (count),a
        ld de,names
.l:     call rcvbyte
        or a
        jr z,.st
        ld b,9
.n:     call rcvbyte
        ld c,a
        ld a,(store)
        or a
        jr z,.ns
        ld a,c
        ld (de),a
        inc de
.ns:    djnz .n
        ld hl,count
        inc (hl)
        jr .l
.st:    call rcvbyte
        or a
        ret

; send the 9 bytes at HL
snd9:   ld b,9
.l:     ld a,(hl)
        call sndbyte
        inc hl
        djnz .l
        ret

; print the 9-byte name at HL as "name  .ext"
prname: ld b,6
        call .p
        ld a,'.'
        call CHPUT
        ld b,3
.p:     ld a,(hl)
        call CHPUT
        inc hl
        djnz .p
        ret

; dname = the name at HL with the template dpat laid over it ('?' = keep)
mkname: ld de,dname
        ld bc,9
        ldir
        ld hl,dpat
        ld de,dname
        ld b,9
.l:     ld a,(hl)
        cp '?'
        jr z,.k
        ld (de),a
.k:     inc hl
        inc de
        djnz .l
        ret

; print the count of files A, then the message at HL
prcnt:  push hl
        ld l,a
        ld h,0
        call LINPRT
        pop hl
        jp PRTSTR

bad:    ld hl,m_bad
        jp PRTSTR

m_bad:  db "Bad file name", 0Dh, 0Ah, 0
m_arrow: db " -> ", 0
pdrv:   db 0
drv:    db 0
store:  db 0
count:  db 0
pat:    ds 9
dpat:   ds 9
dname:  ds 9
lbuf:   ds 20
lbufend:
names:                          ; up to 192 x 9 bytes (free RAM)
