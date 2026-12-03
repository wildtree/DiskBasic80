; ===========================================================================
; diskcopy.asm - DISKCOPY tool: RUN "DISKCOPY"
; copies a whole 2D disk track by track (the destination is formatted on the
; way), from one drive to another.
; ===========================================================================
        include "common.inc"
        include "rom_nbasic.inc"

        org TOOLBASE

start:  ld hl,m_title
        call PRTSTR
        ld hl,m_src
        call askdrv
        ret c
        ld (src),a
        ld hl,m_go_s
        call putdrv
        ld hl,m_dst
        call askdrv
        ret c
        ld (dst),a
        ld hl,m_go_d
        call putdrv
        ld hl,m_lost_d
        ld a,(dst)
        call putdrv
        ld a,(src)
        ld hl,dst
        cp (hl)
        ld hl,m_same
        jp z,PRTSTR
        ld hl,m_go
        call waitret
        ret c
        ld hl,m_copy
        call PRTSTR
        ld a,OP_COPY
        call subop
        ld a,(src)
        call sndbyte
        ld a,(dst)
        call sndbyte
        call waitst
        jp nz,errmsg
        ld hl,m_done
        jp PRTSTR

        include "toolcom.inc"

m_title: db "DISKCOPY for DISK BASIC (2D)", 0Dh, 0Ah, 0
m_src:   db "Source drive (1-4)? ", 0
m_dst:   db "Destination drive (1-4)? ", 0
m_same:  db "Source and destination must differ", 0Dh, 0Ah, 0
m_go:    db "Copy drive "
m_go_s:  db "1 to drive "
m_go_d:  db "2", 0Dh, 0Ah
         db "All data in drive "
m_lost_d: db "2 will be lost", 0Dh, 0Ah
         db "Press RETURN (ESC to quit) ", 0
m_copy:  db "Copying", 0
m_done:  db "Copy complete", 0Dh, 0Ah, 0
src:     db 0
dst:     db 0
