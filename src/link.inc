; ---------------------------------------------------------------------------
; PC-80S31 link (8255 at FCh-FFh, same handshake as the ROM)
; ---------------------------------------------------------------------------
; A = command byte, sent with ATN
sndcmd:
        push af
        ld a,0Fh                ; ATN=1
        out (0FFh),a
.w:     in a,(0FEh)
        and 06h
        cp 02h                  ; RFD=1 DAC=0
        jr nz,.w
        ld a,0Eh                ; ATN=0
        out (0FFh),a
        pop af
        jr sndb2

; A = data byte (A is destroyed, other registers kept)
sndbyte:
        push af
.w:     in a,(0FEh)
        and 06h
        cp 02h
        jr nz,.w
        pop af
sndb2:  out (0FDh),a
        ld a,09h                ; DAV=1
        out (0FFh),a
.w2:    in a,(0FEh)
        and 04h                 ; DAC
        jr z,.w2
        ld a,08h                ; DAV=0
        out (0FFh),a
.w3:    in a,(0FEh)
        and 04h
        jr nz,.w3
        ret

; -> A
rcvbyte:
        ld a,0Bh                ; RFD=1
        out (0FFh),a
.w:     in a,(0FEh)
        rrca                    ; DAV
        jr nc,.w
        ld a,0Ah                ; RFD=0
        out (0FFh),a
        in a,(0FCh)
        push af
        ld a,0Dh                ; DAC=1
        out (0FFh),a
.w2:    in a,(0FEh)
        rrca
        jr c,.w2
        ld a,0Ch                ; DAC=0
        out (0FFh),a
        pop af
        ret

; start sub operation A (ROM command 0Dh: execute SUBBASE)
subop:
        push af
        ld a,0Dh
        call sndcmd
        ld a,high(SUBBASE)
        call sndbyte
        ld a,low(SUBBASE)
        call sndbyte
        pop af
        jr sndbyte

