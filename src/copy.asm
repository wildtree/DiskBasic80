; ===========================================================================
; copy.asm - COPY tool: RUN "COPY"
; copies (or moves) the files matching "[d:]name[.ext]" ('*' '?' wildcards)
; to "[d:][name[.ext]]": a '?' in the destination keeps the source's
; character there, an empty destination name keeps the names.
;   1:*.BAS  2:         every .BAS file of drive 1 to drive 2
;   PROG.BAS PROG2.BAS  a copy on the same drive
;   *.BAS    *.BAK      copies with another extension
; An existing destination file is replaced only after a Y/N confirmation.
; Move = copy, then delete the source (within one drive: just a rename).
; ===========================================================================
        include "common.inc"
        include "rom_nbasic.inc"

        org TOOLBASE

start:  ld hl,m_title
        call PRTSTR
        ld hl,m_src
        call getline
        ret c
        ld de,pat
        call parse
        jp c,bad
        ld a,(pat)
        cp ' '
        jp z,bad
        call drvdef
        ld (sdrv),a
        ld hl,m_dst
        call getline
        ret c
        ld de,dpat
        call parse
        jp c,bad
        ld a,(pdrv)             ; no drive: the source drive
        inc a
        jr nz,.d
        ld a,(sdrv)
        inc a
.d:     dec a
        ld (ddrv),a
        ld a,(dpat)             ; no name: keep the names
        cp ' '
        jr nz,.t
        ld hl,dpat
        ld b,9
.q:     ld (hl),'?'
        inc hl
        djnz .q
.t:     ld hl,m_move
        call yesno
        ld a,0
        jr nz,.m
        inc a
.m:     ld (move),a
        ld a,1                  ; the source files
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
        ld (store),a
        ld (ndone),a
        ld hl,names
        ld (cur),hl

.file:  ld hl,(cur)
        call mkname
        ld hl,(cur)             ; "NAME  .EXT -> d:NAME  .EXT"
        call prname
        ld hl,m_arrow
        call PRTSTR
        ld a,(ddrv)
        add a,'1'
        call CHPUT
        ld a,':'
        call CHPUT
        ld hl,dname
        call prname
        call crlf
        ld a,(sdrv)             ; not onto itself
        ld b,a
        ld a,(ddrv)
        cp b
        jr nz,.diff
        ld hl,(cur)
        ld de,dname
        ld b,9
.c:     ld a,(de)
        cp (hl)
        jr nz,.diff
        inc hl
        inc de
        djnz .c
        ld hl,m_same
        jp PRTSTR
.diff:  ld a,(ddrv)             ; the destination exists?
        ld (drv),a
        xor a
        ld hl,dname
        call delop
        jp nz,errmsg
        ld a,(count)
        or a
        jr z,.go
        ld hl,m_over
        call yesno
        jr nz,.next
        call samemv             ; a rename does not replace: delete it first
        jr nz,.go
        ld a,1
        ld hl,dname
        call delop
        jp nz,errmsg
.go:    call samemv
        jr nz,.cp
        ld a,OP_RENAME
        call subop
        ld a,(sdrv)
        call sndbyte
        ld hl,(cur)
        call snd9
        ld hl,dname
        call snd9
        call rcvbyte
        or a
        jp nz,errmsg
        jr .ok
.cp:    ld a,OP_FCOPY
        call subop
        ld a,(sdrv)
        call sndbyte
        ld hl,(cur)
        call snd9
        ld a,(ddrv)
        call sndbyte
        ld hl,dname
        call snd9
        call rcvbyte
        or a
        jp nz,errmsg
        ld a,(move)
        or a
        jr z,.ok
        ld a,(sdrv)             ; move: delete the source
        ld (drv),a
        ld a,1
        ld hl,(cur)
        call delop
        jp nz,errmsg
.ok:    ld hl,ndone
        inc (hl)
.next:  ld hl,(cur)
        ld de,9
        add hl,de
        ld (cur),hl
        ld hl,left
        dec (hl)
        jp nz,.file
        ld a,(move)
        or a
        ld hl,m_copied
        jr z,.pr
        ld hl,m_moved
.pr:    ld a,(ndone)
        jp prcnt

; Z if moving within one drive
samemv: ld a,(move)
        or a
        jr z,.n
        ld a,(sdrv)
        ld b,a
        ld a,(ddrv)
        cp b
        ret
.n:     inc a
        ret

        include "toolcom.inc"

m_title:  db "COPY for DISK BASIC", 0Dh, 0Ah, 0
m_src:    db "Source ([d:]name, * ?)? ", 0
m_dst:    db "Destination ([d:][name])? ", 0
m_move:   db "Move (delete the source) (Y/N)? ", 0
m_over:   db "File exists. Overwrite (Y/N)? ", 0
m_same:   db "Cannot copy a file onto itself", 0Dh, 0Ah, 0
m_copied: db " file(s) copied", 0Dh, 0Ah, 0
m_moved:  db " file(s) moved", 0Dh, 0Ah, 0
sdrv:   db 0
ddrv:   db 0
move:   db 0
left:   db 0
ndone:  db 0
cur:    dw 0

        include "fname.inc"
