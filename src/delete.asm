; ===========================================================================
; delete.asm - DELETE tool: RUN "DELETE"
; asks for "[d:]name[.ext]" ('*' and '?' wildcards, see fname.inc), lists
; the matching files and deletes them after a Y/N confirmation.
; ===========================================================================
        include "common.inc"
        include "rom_nbasic.inc"

        org TOOLBASE

start:  ld hl,m_title
        call PRTSTR
        ld hl,m_name
        call getline
        ret c
        ld de,pat
        call parse
        jp c,bad
        ld a,(pat)
        cp ' '
        jp z,bad
        call drvdef
        ld a,1                  ; list the matches
        ld (store),a
        xor a
        ld hl,pat
        call delop
        jp nz,errmsg
        ld a,(count)
        or a
        ld hl,m_nf
        jp z,PRTSTR
        ld b,a
        ld hl,names
.p:     push bc
        call prname
        call crlf
        pop bc
        djnz .p
        ld hl,m_ask1
        call PRTSTR
        ld a,(count)
        ld l,a
        ld h,0
        call LINPRT
        ld hl,m_ask2
        call yesno
        ret nz
        xor a
        ld (store),a
        inc a                   ; delete them
        ld hl,pat
        call delop
        jp nz,errmsg
        ld a,(count)
        ld hl,m_deleted
        jp prcnt

        include "toolcom.inc"

m_title:   db "DELETE for DISK BASIC", 0Dh, 0Ah, 0
m_name:    db "File name ([d:]name, * ?)? ", 0
m_ask1:    db "Delete ", 0
m_ask2:    db " file(s) (Y/N)? ", 0
m_deleted: db " file(s) deleted", 0Dh, 0Ah, 0

        include "fname.inc"
