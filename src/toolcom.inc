; ---------------------------------------------------------------------------
; toolcom.inc - shared part of the disk tools (FORMAT, DISKCOPY)
; The tools are machine-language files loaded at TOOLBASE by RUN "name"; they
; talk to the sub-side program through the same link as the resident, use the
; BASIC ROM for the console, and return to BASIC with RET.
; ---------------------------------------------------------------------------
        include "link.inc"

; ask for a drive number. HL = prompt. -> A = 0..3; CY: cancelled (ESC/STOP)
askdrv: call PRTSTR
.k:     call CHGET
        call iscancel
        jr z,cancel
        cp '1'
        jr c,.k
        cp '5'
        jr nc,.k
        call CHPUT
        sub '1'
        push af
        call crlf
        pop af
        ret

; wait for RETURN. HL = prompt. CY: cancelled
waitret:
        call PRTSTR
.k:     call CHGET
        call iscancel
        jr z,cancel
        cp 0Dh
        jr nz,.k
        jr crlf

cancel: ld hl,m_cancel
        call PRTSTR
        scf
        ret

; Y/N question. HL = prompt. -> Z: yes
yesno:  call PRTSTR
.k:     call CHGET
        and 0DFh                ; upper case
        cp 'Y'
        jr z,.a
        cp 'N'
        jr z,.a
        cp 1Bh                  ; ESC = no
        jr nz,.k
        ld a,'N'
.a:     push af
        call CHPUT
        call crlf
        pop af
        cp 'Y'
        ret

; Z if A is ESC or STOP (Ctrl-C)
iscancel:
        cp 1Bh
        ret z
        cp 03h
        ret

crlf:   push af
        ld a,0Dh
        call CHPUT
        ld a,0Ah
        call CHPUT
        pop af
        or a
        ret

; progress bytes from the sub until the status: a dot every 4 tracks.
; -> A = status, Z: ok
waitst: ld c,0
.l:     call rcvbyte
        cp PROGRESS
        jr nz,.st
        inc c
        ld a,c
        and 3
        jr nz,.l
        ld a,'.'
        call CHPUT
        jr .l
.st:    call crlf
        or a
        ret

; status byte -> Z: ok, else the message printed
getst:  call rcvbyte
        or a
        ret z
; print the message for error code A (NZ)
errmsg: ld hl,m_wp
        cp E_WP
        jr z,.p
        ld hl,m_drv
        cp E_DRIVE
        jr z,.p
        ld hl,m_io
.p:     call PRTSTR
        or 1
        ret

; drive number A (0..3) as a digit at (HL)
putdrv: add a,'1'
        ld (hl),a
        ret

m_cancel: db "Cancelled", 0Dh, 0Ah, 0
m_wp:     db "Disk write protected", 0Dh, 0Ah, 0
m_drv:    db "Bad drive number", 0Dh, 0Ah, 0
m_io:     db "Disk I/O error", 0Dh, 0Ah, 0
