; ===========================================================================
; ren.asm - REN tool: RUN "REN"
; renames the files matching "[d:]name[.ext]" ('*' '?' wildcards) to
; "name[.ext]"; a '?' in the new name keeps the old character there.
;   OLD.BAS  NEW.BAS      one file
;   *.BAS    *.BAK        every .BAS file gets the extension .BAK
; If the new name is already taken, that rename fails and the file keeps
; its name (REN stops there).
; ===========================================================================
        include "common.inc"
        include "rom_nbasic.inc"

        org TOOLBASE

start:  ld hl,m_title
        call PRTSTR
        ld hl,m_old
        call getline
        ret c
        ld de,pat
        call parse
        jp c,bad
        ld a,(pat)
        cp ' '
        jp z,bad
        call drvdef
        ld hl,m_new
        call getline
        ret c
        ld de,dpat
        call parse
        jp c,bad
        ld a,(dpat)
        cp ' '
        jp z,bad
        ld a,(pdrv)             ; a drive in the new name must be the same
        inc a
        jr z,.l
        dec a
        ld b,a
        ld a,(drv)
        cp b
        jp nz,bad
.l:     ld a,1
        ld (store),a
        xor a
        ld hl,pat
        call delop
        jp nz,errmsg
        ld a,(count)
        or a
        ld hl,m_nf
        jp z,PRTSTR
        ld (left),a
        xor a
        ld (ndone),a
        ld hl,names
        ld (cur),hl
.file:  ld hl,(cur)
        call mkname
        ld hl,(cur)
        call prname
        ld hl,m_arrow
        call PRTSTR
        ld hl,dname
        call prname
        call crlf
        ld a,OP_RENAME
        call subop
        ld a,(drv)
        call sndbyte
        ld hl,(cur)
        call snd9
        ld hl,dname
        call snd9
        call rcvbyte
        or a
        jp nz,errmsg
        ld hl,ndone
        inc (hl)
        ld hl,(cur)
        ld de,9
        add hl,de
        ld (cur),hl
        ld hl,left
        dec (hl)
        jr nz,.file
        ld a,(ndone)
        ld hl,m_renamed
        jp prcnt

        include "toolcom.inc"

m_title:   db "REN for DISK BASIC", 0Dh, 0Ah, 0
m_old:     db "Old name ([d:]name, * ?)? ", 0
m_new:     db "New name (name, * ?)? ", 0
m_renamed: db " file(s) renamed", 0Dh, 0Ah, 0
left:   db 0
ndone:  db 0
cur:    dw 0

        include "fname.inc"
