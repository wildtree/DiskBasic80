; ===========================================================================
; delete.asm - DELETE tool: RUN "DELETE"
; asks for "[d:]name[.ext]" ('*' and '?' wildcards), lists the matching
; files and deletes them after a Y/N confirmation.
;   *  = the rest of the name (or extension) is anything
;   ?  = any one character
;   no "." = only files without an extension ("*.*" for everything)
; ===========================================================================
        include "common.inc"
        include "rom_nbasic.inc"

        org TOOLBASE

start:  ld hl,m_title
        call PRTSTR
        ld hl,m_name
        call PRTSTR
        call getline
        ret c
        call parse
        ld hl,m_bad
        jp c,PRTSTR
        xor a                   ; list the matches
        call delop
        jp nz,errmsg
        ld a,(count)
        or a
        ld hl,m_nf
        jp z,PRTSTR
        ld hl,m_ask1
        call PRTSTR
        call prcount
        ld hl,m_ask2
        call yesno
        ret nz
        ld a,1                  ; delete them
        call delop
        jp nz,errmsg
        call prcount
        ld hl,m_deleted
        jp PRTSTR

; OP_DELETE with mode A; prints the names in mode 0. -> Z: ok (else A = code)
delop:  push af
        ld a,OP_DELETE
        call subop
        ld a,(drv)
        call sndbyte
        ld hl,pat
        ld b,9
.p:     ld a,(hl)
        call sndbyte
        inc hl
        djnz .p
        pop af
        ld (mode),a
        call sndbyte
        xor a
        ld (count),a
.l:     call rcvbyte
        or a
        jr z,.st
        ld hl,nbuf
        ld b,9
.n:     call rcvbyte
        ld (hl),a
        inc hl
        djnz .n
        ld hl,count
        inc (hl)
        ld a,(mode)
        or a
        jr nz,.l
        ld hl,nbuf              ; "name  .ext"
        ld b,6
        call prn
        ld a,'.'
        call CHPUT
        ld b,3
        call prn
        call crlf
        jr .l
.st:    call rcvbyte
        or a
        ret
prn:    ld a,(hl)
        call CHPUT
        inc hl
        djnz prn
        ret

prcount:
        ld a,(count)
        ld l,a
        ld h,0
        jp LINPRT

; line input into lbuf (0-terminated). CY: cancelled
getline:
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

; lbuf -> drv, pat (9 bytes, '?' wildcards). CY: bad name
parse:  ld hl,pat
        ld b,9
.sp:    ld (hl),' '
        inc hl
        djnz .sp
        xor a
        ld (drv),a
        ld hl,lbuf
        ld a,(lbuf+1)           ; "d:"
        cp ':'
        jr nz,.n
        ld a,(hl)
        sub '1'
        cp 4
        ccf
        ret c
        ld (drv),a
        inc hl
        inc hl
.n:     ld a,(hl)               ; the name must not be empty
        or a
        jr z,.bad
        cp '.'
        jr z,.bad
        ld de,pat
        ld b,6
        call field
        ret c
        ld a,(hl)
        or a
        ret z
        inc hl                  ; '.'
        ld de,pat+6
        ld b,3
        call field
        ret c
        ld a,(hl)
        or a
        ret z
.bad:   scf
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

        include "toolcom.inc"

m_title:   db "DELETE for DISK BASIC", 0Dh, 0Ah, 0
m_name:    db "File name ([d:]name, * ?)? ", 0
m_bad:     db "Bad file name", 0Dh, 0Ah, 0
m_nf:      db "File not found", 0Dh, 0Ah, 0
m_ask1:    db "Delete ", 0
m_ask2:    db " file(s) (Y/N)? ", 0
m_deleted: db " file(s) deleted", 0Dh, 0Ah, 0
drv:    db 0
mode:   db 0
count:  db 0
pat:    ds 9
nbuf:   ds 9
lbuf:   ds 20
lbufend:
