; ===========================================================================
; format.asm - FORMAT tool: RUN "FORMAT"
; formats a 2D disk (N88-DISK BASIC layout) and optionally makes it bootable
; by transferring this system (IPL, residents and sub program: tracks 0-1).
; ===========================================================================
        include "common.inc"
        include "rom_nbasic.inc"

        org TOOLBASE

start:  ld hl,m_title
        call PRTSTR
        ld a,OP_SYSRD           ; keep the system tracks of drive 1 in the sub
        call subop              ; while the disks are being changed
        call rcvbyte
        ld (sysst),a
again:  ld hl,m_drive
        call askdrv
        ret c
        ld (drv),a
        ld hl,m_ins_n
        call putdrv
        ld hl,m_ins
        call waitret
        ret c
        ld hl,m_fmt
        call PRTSTR
        ld a,OP_FORMAT
        call subop
        ld a,(drv)
        call sndbyte
        call waitst
        jp nz,errmsg
        ld hl,m_sys
        call yesno
        jr nz,done
        ld a,(sysst)
        or a
        ld hl,m_nosys
        jr nz,.pr
        ld a,OP_SYSWR
        call subop
        ld a,(drv)
        call sndbyte
        call getst
        ret nz
        ld hl,m_sysok
.pr:    call PRTSTR
done:   ld hl,m_done
        call PRTSTR
        ld hl,m_more
        call yesno
        jr z,again
        ret

        include "toolcom.inc"

m_title: db "FORMAT for DISK BASIC (2D)", 0Dh, 0Ah, 0
m_drive: db "Drive (1-4)? ", 0
m_ins:   db "Insert a disk into drive "
m_ins_n: db "1", 0Dh, 0Ah
         db "and press RETURN (ESC to quit) ", 0
m_fmt:   db "Formatting", 0
m_sys:   db "Transfer system (Y/N)? ", 0
m_nosys: db "No system disk in drive 1", 0Dh, 0Ah, 0
m_sysok: db "System transferred", 0Dh, 0Ah, 0
m_done:  db "Format complete", 0Dh, 0Ah, 0
m_more:  db "Format another (Y/N)? ", 0
drv:     db 0
sysst:   db 0
