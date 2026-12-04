; ===========================================================================
; ipl.asm - boot sector (track 0 sector 1), loaded by the BASIC ROM to C000h
;
; 1. puts the PC-80S31 in double-sided mode (track = cylinder*2 + head)
; 2. reads the image (transient sector + resident) for the BASIC ROM found
;    into main RAM, just below the BASIC work area
; 3. loads the file system program straight into the sub CPU's RAM (6000h)
; 4. jumps to the image's init (which never comes back)
; If anything goes wrong it returns, and the ROM carries on its cold start.
; ===========================================================================

        include "common.inc"

N_RESBASE  equ 0EA00h-RES_NSEC*256      ; N-BASIC 1.1 / 1.3
N80_RESBASE equ 0E600h-RES_NSEC*256     ; N80-BASIC (mkII)

        org 0C000h

ipl:
        ; which BASIC?  N80-BASIC: "N-80 BASIC" in the extension ROM at 610Ch
        ld hl,610Ch
        ld de,sig_80
        ld b,sig_80_end-sig_80
        call cmpsig
        ld hl,N80_RESBASE
        ld bc,RES_80_SEC*256+RES_80_TRK
        jr z,.found
        ; N-BASIC: "NEC PC-8001 BASIC" at 1838h (Ver 1.1 and the mkII's 1.3)
        ld hl,183Fh
        ld de,sig_n
        ld b,sig_n_end-sig_n
        call cmpsig
        ret nz                  ; unknown ROM: plain BASIC
        ld hl,N_RESBASE
        ld bc,RES_N_SEC*256+RES_N_TRK
.found: ld (resadr),hl
        ld (seq_rd+4),bc        ; track, sector

        ld hl,seq_mode          ; drives 0-3 double sided
        call sendseq
        ld hl,seq_rd            ; read the resident ...
        call sendseq
        call status
        ret nz
        ld hl,seq_send          ; ... and take it
        call sendseq
        ld hl,(resadr)
        ld bc,RES_NSEC*256
.r:     call rcv
        ld (hl),a
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,.r
        ld hl,seq_ld            ; sub program: disk -> sub RAM
        call sendseq
        call status
        ret nz
        ld hl,(resadr)
        jp (hl)

; command sequence at HL: command, parameter count, parameters
sendseq:
        ld a,(hl)
        inc hl
        call cmd
        ld b,(hl)
.l:     inc hl
        dec b
        ret m
        ld a,(hl)
        call snd
        jr .l

; result status: Z if the read went fine (bit0 = error)
status:
        ld hl,seq_st
        call sendseq
        call rcv
        and 01h
        ret

cmd:    push af
        ld a,0Fh                ; ATN=1
        out (0FFh),a
.w:     in a,(0FEh)
        and 06h
        cp 02h
        jr nz,.w
        ld a,0Eh                ; ATN=0
        out (0FFh),a
        pop af
        jr snd2
snd:    push af
.w:     in a,(0FEh)
        and 06h
        cp 02h
        jr nz,.w
        pop af
snd2:   out (0FDh),a
        ld a,09h
        out (0FFh),a
.w2:    in a,(0FEh)
        and 04h
        jr z,.w2
        ld a,08h
        out (0FFh),a
.w3:    in a,(0FEh)
        and 04h
        jr nz,.w3
        ret
rcv:    ld a,0Bh
        out (0FFh),a
.w:     in a,(0FEh)
        rrca
        jr nc,.w
        ld a,0Ah
        out (0FFh),a
        in a,(0FCh)
        push af
        ld a,0Dh
        out (0FFh),a
.w2:    in a,(0FEh)
        rrca
        jr c,.w2
        ld a,0Ch
        out (0FFh),a
        pop af
        ret

; compare B bytes at HL with DE: Z if equal
cmpsig: ld a,(de)
        cp (hl)
        ret nz
        inc hl
        inc de
        djnz cmpsig
        ret

sig_n:  db "8001"            ; "NEC PC-8001 BASIC" at 183Ch
sig_n_end:
sig_80: db "N-80"            ; "NEC N-80 BASIC" at 6108h
sig_80_end:
seq_mode: db 17h, 1, 0Fh
seq_rd:   db 02h, 4, RES_NSEC, 0, 0, 0        ; count, drive, track, sector
seq_send: db 03h, 0
seq_st:   db 06h, 0
seq_ld:   db 0Eh, 6, SUB_NSEC, 0, SUB_TRK, 1, high(SUBBASE), low(SUBBASE)
resadr: dw 0

iplend:
        assert iplend <= 0C100h, "IPL larger than a sector"
