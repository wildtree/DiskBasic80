; ===========================================================================
; main.asm - resident part on the main CPU (PC-8001 N-BASIC / mkII N80-BASIC)
;
; Included by main_n.asm (N-BASIC, RESBASE E300h) and main_80.asm (N80-BASIC,
; RESBASE DF00h: N80-BASIC keeps its own work area at E600h-E9FFh).
; Both BASICs share the N-BASIC core (Ver 1.1 / 1.3), so every ROM address
; used here is the same; only the cold start differs.
;
; Only parses the statements and moves bytes: everything that knows about
; the directory, the FAT and clusters runs on the PC-80S31 (sub.asm).
;
;   LOAD "[d:]name"[,addr][,R]
;   SAVE "[d:]name"[,addr,length][,A][,P]
;   RUN  "[d:]name"[,addr]
;   FILES [d]
; ===========================================================================

        include "rom_nbasic.inc"


        org RESBASE-256

; ===========================================================================
; transient part (one sector below the resident, in the BASIC string area):
; used only until the first "Ok", then free for BASIC strings
; ===========================================================================
; ---------------------------------------------------------------------------
; init - jumped to by the IPL once the resident and the sub program are loaded
; ---------------------------------------------------------------------------
init:
        ld hl,hooktab
.h:     ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,d
        or e
        jr z,.cold
        ld a,0C3h               ; JP handler
        ld (de),a
        inc de
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        ld a,(hl)
        ld (de),a
        inc hl
        jr .h
.cold:  ld hl,RESBASE-1           ; memory top below us
        ld (MEMSIZ),hl
        ld de,0FED5h            ; 300 bytes of string space
        add hl,de
        dec hl
        ld sp,hl
        ld (STKTOP),hl
        ld (CW_EF8F),hl
        ld hl,(6000h)           ; N80-BASIC extension ROM ("AB") present?
        ld de,'B'*256+'A'
        or a
        sbc hl,de
        jr nz,.nbas
        ; N80-BASIC: the ROM booted us from its own cold start (604Ch-60C7h,
        ; return address 60CAh).  Redo the memory-top dependent part with
        ; the top below us, then carry on where the disk boot would return.
        ld hl,RESBASE-1
        ld (0EA50h),hl
        call NEWC
        jp N80BOOTRET
        ; N-BASIC cold start (ROM 17AFh-17D7h) with the memory top below us
.nbas:  xor a
        ld (CW_EB4D),a
        ld (CW_ED98),a
        ld (CW_EB46),a
        ld hl,0EF58h
        ld (CW_EF56),hl
        ld hl,0EFC2h
        ld (CW_F02A),hl
        jp COLD2

hooktab:
        dw H_LOAD,  load_stmt
        dw H_SAVE,  save_stmt
        dw H_FILES, files_stmt
        dw H_RUN,   run_hook
        dw H_ERRMSG,errmsg_hook
        dw H_INSERT,insert_hook
        dw H_READY, banner
        dw 0

; ---------------------------------------------------------------------------
; one-time banner before the first "Ok", then AUTO.BAS if there is one
; ---------------------------------------------------------------------------
banner:
        push hl
        push de
        push bc
        push af
        ld hl,bannermsg
        call PRTSTR
        ld hl,(STREND)          ; free = SP - end of arrays, as FRE(0)
        ex de,hl
        ld hl,0
        add hl,sp
        or a
        sbc hl,de
        dec hl                  ; as seen by FRE(0) at the "Ok" prompt
        dec hl
        call LINPRT
        ld hl,bytesmsg
        call PRTSTR
        ld a,0C9h               ; RET: back to the ROM default
        ld (H_READY),a
        ; AUTO.BAS on drive 1: load and run it (as RUN "AUTO.BAS")
        xor a
        ld (drive),a
        ld hl,autoname
        ld de,fname
        ld bc,9
        ldir
        ld a,OP_OPEN
        call subop
        call sndname
        call rcvbyte            ; status
        or a
        jr nz,.no               ; none (or no disk): just "Ok"
        call rcvbyte            ; attribute (lrgo opens the file again)
        ld a,1
        ld (runflg),a
        xor a
        ld (hasadr),a
        pop af
        pop bc
        pop de
        pop hl
        jp lrgo
.no:    pop af
        pop bc
        pop de
        pop hl
        ret

autoname:
        db "AUTO  BAS"

transend:
        assert transend <= RESBASE, "transient part larger than a sector"
        ds RESBASE-transend

; ===========================================================================
; resident part
; ===========================================================================

        include "link.inc"

; drive + file name
sndname:
        push hl
        push bc
        ld a,(drive)
        call sndbyte
        ld hl,fname
        ld b,9
.l:     ld a,(hl)
        call sndbyte
        inc hl
        djnz .l
        pop bc
        pop hl
        ret

; send HL..HL+DE-1 as chunks of up to 255 bytes
sndblk:
        ld a,d
        or e
        ret z
        ld b,255
        ld a,d
        or a
        jr nz,.n
        ld a,e
        cp b
        jr nc,.n
        ld b,a
.n:     ld a,b
        call sndbyte
        ld a,e
        sub b
        ld e,a
        jr nc,.l
        dec d
.l:     ld a,(hl)
        call sndbyte
        inc hl
        djnz .l
        jr sndblk

; read up to DE bytes of the open file to HL.  -> HL = end
rdblk:
        ld a,OP_READ
        call subop
        ld a,e
        call sndbyte
        ld a,d
        call sndbyte
.c:     call rcvbyte
        or a
        jr z,chkst
        ld b,a
.b:     call rcvbyte
        ld (hl),a
        inc hl
        djnz .b
        jr .c

; status byte from the sub: 0 = ok, else BASIC error code
chkst:
        call rcvbyte
        or a
        ret z
raise:  ld e,a
        jp ERROR

fcerr:  ld e,E_FC
        jp ERROR

; ---------------------------------------------------------------------------
; parsing helpers
; ---------------------------------------------------------------------------
; current significant character: A, Z at the end of the statement
curchr:
        dec hl
        rst 10h
        ret

; is the character at HL the option letter C (followed by end or ',')?
; Z: yes, HL past it and A = following char.  NZ: no, HL/A unchanged
isopt:
        and 0DFh
        cp c
        ret nz
        push hl
        rst 10h
        jr z,.yes
        cp ','
        jr z,.yes
        pop hl
        ld a,(hl)
        or a
        ret
.yes:   pop de
        cp a
        ret

; expression -> DE (16 bit)
getaddr:
        call FRMEVL
        push hl
        call GETADR
        ex de,hl
        pop hl
        ret

; string expression "[d:]name[.ext]" -> drive, fname (6+3, space padded)
getfname:
        call FRMEVL
        push hl
        call STRDSC             ; DE = text
        dec hl
        dec hl
        ld b,(hl)               ; length (> 0)
        ld hl,fname
        ld c,9
.sp:    ld (hl),' '
        inc hl
        dec c
        jr nz,.sp
        xor a
        ld (drive),a
        ld a,b
        cp 2
        jr c,.nod
        inc de
        ld a,(de)
        dec de
        cp ':'
        jr nz,.nod
        ld a,(de)
        sub '1'
        cp 4
        jr nc,.bdrv
        ld (drive),a
        inc de
        inc de
        dec b
        dec b
.nod:   ld hl,fname
        ld c,7
.n:     ld a,b
        or a
        jr z,.chk
        ld a,(de)
        inc de
        dec b
        cp '.'
        jr z,.ext
        dec c
        jr z,.bad
        ld (hl),a
        inc hl
        jr .n
.ext:   ld hl,fname+6
        ld c,4
.e:     ld a,b
        or a
        jr z,.chk
        ld a,(de)
        inc de
        dec b
        dec c
        jr z,.bad
        ld (hl),a
        inc hl
        jr .e
.chk:   ld a,(fname)
        cp ' '
        jr z,.bad
        pop hl
        ret
.bad:   ld e,E_NAME
        jp ERROR
.bdrv:  ld e,E_DRIVE
        jp ERROR

; ---------------------------------------------------------------------------
; RUN "name"[,addr]   (hook inside the RUN statement: A = first char)
; ---------------------------------------------------------------------------
run_hook:
        cp 0Eh                  ; RUN line-number: ROM
        ret z
        cp 0Dh
        ret z
        pop af                  ; drop the return into the ROM
        ld a,1
        jr lr

; ---------------------------------------------------------------------------
; LOAD "name"[,addr][,R]
; ---------------------------------------------------------------------------
load_stmt:
        xor a
lr:     ld (runflg),a
        call getfname
        xor a
        ld (hasadr),a
        call curchr
        jr z,.go
        call SYNCHR
        db ','
        ld c,'R'
        call isopt
        jr z,.r
        call getaddr
        ld (addr),de
        ld a,1
        ld (hasadr),a
        call curchr
        jr z,.go
        call SYNCHR
        db ','
        ld c,'R'
        call isopt
        jp nz,SNERR
.r:     cp ','
        jp z,SNERR
        ld a,1
        ld (runflg),a
.go:
lrgo:   push hl                 ; text pointer (entry for AUTO.BAS)
        ld a,OP_OPEN
        call subop
        call sndname
        call chkst
        call rcvbyte            ; attribute
        ld (fattr),a
        rrca
        jr c,ldml
        ld a,(hasadr)           ; BASIC program with an address
        or a
        jp nz,fcerr
        ld a,(fattr)
        and ATTR_BAS
        jp z,ldasc

; --- tokenized BASIC --------------------------------------------------------
        ld hl,hdr
        ld de,1
        call rdblk
        ld a,(hdr)
        inc a
        ld e,E_BADDATA
        jp nz,ERROR
        ld hl,(STKTOP)          ; room: up to 300 bytes below the stack top
        ld de,-300
        add hl,de
        push hl                 ; limit
        ld de,(TXTTAB)
        or a
        sbc hl,de
        jp c,omerr
        ex de,hl                ; DE = max length, HL = TXTTAB
        call rdblk
        pop de
        push hl
        or a
        sbc hl,de
        pop hl
        jp nc,omerr             ; filled up to the limit: too big
        xor a                   ; terminate whatever came in
        ld (hl),a
        inc hl
        ld (hl),a
        inc hl
        ld (hl),a
        ld de,(TXTTAB)
        call LINKER
        ld hl,(TXTTAB)
.end:   ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,d
        or e
        jr z,.fe
        ex de,hl
        jr .end
.fe:    ld (VARTAB),hl
basrun:
        ld a,(runflg)
        or a
        jr nz,.run
        call RUNC
        jp READY
.run:   ld hl,NEWSTT
        push hl
        jp RUNC

omerr:  ld e,E_OM
        jp ERROR

; --- machine language -------------------------------------------------------
ldml:   ld hl,hdr
        ld de,4
        call rdblk
        ld a,(hasadr)
        or a
        jr nz,.a
        ld hl,(hdr)
        ld (addr),hl
.a:     ld hl,(hdr+2)
        ld de,(hdr)
        or a
        sbc hl,de
        ex de,hl
        ld hl,(addr)
        call rdblk
        pop hl                  ; text pointer
        ld a,(runflg)
        or a
        ret z
        push hl
        ld hl,(addr)
        call jphl
        pop hl
        ret
jphl:   jp (hl)

; --- ASCII program: feed the lines to the ROM's line entry ------------------
ldasc:  call NEWC               ; (new stack)
        ld a,1
        ld (aload),a
aline:  ld a,OP_LINE
        call subop
        call rcvbyte
        or a
        jr z,.ln
        dec a
        jr z,.eof
        inc a
        push af
        xor a
        ld (aload),a
        pop af
        jp raise
.ln:    call rcvbyte
        ld b,a
        ld hl,BUF
        or a
        jr z,.e
.r:     call rcvbyte
        ld (hl),a
        inc hl
        djnz .r
.e:     ld (hl),0
        ld hl,BUF-1
        rst 10h
        jr z,aline              ; blank line
        jr nc,.dir              ; no line number
        ld hl,0FFFFh
        ld (CURLIN),hl
        ld hl,BUF-1
        jp INSLIN               ; -> insert_hook
.dir:   xor a
        ld (aload),a
        ld e,E_DIRECT
        jp ERROR
.eof:   ld (aload),a
        jp basrun

; called by the ROM after each entered program line
insert_hook:
        ld a,(aload)
        or a
        ret z
        pop af
        jr aline

; ---------------------------------------------------------------------------
; SAVE "name"[,addr,length][,A][,P]
; ---------------------------------------------------------------------------
save_stmt:
        call getfname
        xor a
        ld (sflags),a
        ld (hasadr),a
.opt:   call curchr
        jr z,.go
        call SYNCHR
        db ','
        ld c,'A'
        call isopt
        jr nz,.np
        ld a,(sflags)
        or 1
        jr .set
.np:    ld c,'P'
        call isopt
        jr nz,.adr
        ld a,(sflags)
        or 2
.set:   ld (sflags),a
        ld a,(hasadr)
        or a
        jp nz,fcerr
        jr .opt
.adr:   ld a,(hasadr)
        or a
        jp nz,SNERR
        ld a,(sflags)
        or a
        jp nz,fcerr
        call getaddr
        ld (addr),de
        call SYNCHR
        db ','
        call getaddr
        ld (slen),de
        ld a,1
        ld (hasadr),a
        jr .opt
.go:    push hl
        ld a,(hasadr)
        or a
        jr z,svbas
        ; machine language: header start, end+1
        ld hl,(addr)
        ld (hdr),hl
        ld de,(slen)
        add hl,de
        ld (hdr+2),hl
        ld a,ATTR_BIN
        call wopen
        ld hl,hdr
        ld de,4
        call sndblk
        ld hl,(addr)
        ld de,(slen)
        call sndblk
        jr svdone

svbas:  call PRESAV
        ld a,(sflags)
        ld c,ATTR_PROT
        and 2
        jr nz,.p
        ld c,a
.p:     ld a,(sflags)
        rrca
        jr c,svasc
        ld a,c
        or ATTR_BAS
        call wopen
        ld hl,hdr
        ld (hl),0FFh
        ld de,1
        call sndblk
        ld hl,(VARTAB)
        ld de,(TXTTAB)
        or a
        sbc hl,de
        ex de,hl
        call sndblk
svdone: xor a
        call sndbyte
        call chkst
        pop hl
        ret

; ASCII: list the program into the file
svasc:  ld a,c
        call wopen
        ld hl,(TXTTAB)
.line:  ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,d
        or e
        jr z,.eof
        push de                 ; next line
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl                 ; text
        ex de,hl
        ld de,nbuf
        call numstr
        pop hl
        ld a,(hl)
        cp 09h
        jr z,.ns
        ld a,' '
        ld (de),a
        inc de
.ns:    push hl
        ex de,hl
        ld de,nbuf
        or a
        sbc hl,de
        ex de,hl
        ld hl,nbuf
        call sndblk
        pop hl
        call DETOK
        ld hl,BUF
        ld de,0
.len:   ld a,(hl)
        or a
        jr z,.snd
        inc hl
        inc de
        jr .len
.snd:   ld hl,BUF
        call sndblk
        ld hl,crlf
        ld de,2
        call sndblk
        pop hl
        jr .line
.eof:   ld hl,eofc
        ld de,1
        call sndblk
        jr svdone

; open a file for writing, attribute A
wopen:  ld (fattr),a
        ld a,OP_SAVE
        call subop
        call sndname
        ld a,(fattr)
        call sndbyte
        jp chkst

; HL -> decimal text at DE (no leading zeros), DE = end
numstr:
        xor a
        ld (dtmp),a             ; 0 while leading zeros are suppressed
        ld ix,dectab
.d:     ld c,(ix+0)
        ld b,(ix+1)
        ld a,b
        or c
        jr z,.last
        ld a,'0'-1
.s:     inc a
        or a
        sbc hl,bc
        jr nc,.s
        add hl,bc
        cp '0'
        jr nz,.put
        ld c,a
        ld a,(dtmp)
        or a
        ld a,c
        jr z,.nx
.put:   ld (de),a
        inc de
        ld a,1
        ld (dtmp),a
.nx:    inc ix
        inc ix
        jr .d
.last:  ld a,l
        add a,'0'
        ld (de),a
        inc de
        ret
dectab: dw 10000, 1000, 100, 10, 0

; ---------------------------------------------------------------------------
; FILES [d]
; ---------------------------------------------------------------------------
files_stmt:
        ld a,0
        jr z,.d0
        call getaddr
        ld a,d
        or a
        jr nz,.bd
        ld a,e
        dec a
        cp 4
        jr nc,.bd
.d0:    ld (drive),a
        push hl
        ld a,OP_FILES
        call subop
        ld a,(drive)
        call sndbyte
        call chkst
        ld c,0                  ; column
.l:     call rcvbyte
        or a
        jr z,.end
        inc a
        jr z,.err
        ld a,c
        or a
        ld a,' '
        jr z,.n0
        rst 18h
.n0:    ld b,9
.n:     call rcvbyte
        rst 18h
        ld a,b
        cp 4
        jr nz,.nd
        ld a,'.'
        rst 18h
.nd:    djnz .n
        call rcvbyte            ; attribute
        ld b,'M'
        rrca
        jr c,.t
        ld b,'B'
        rlca
        rlca
        jr c,.t
        ld b,'A'
.t:     ld a,' '
        rst 18h
        ld a,b
        rst 18h
        inc c
        ld a,c
        cp 3
        jr c,.l
        call newline
        ld c,0
        jr .l
.end:   ld a,c
        or a
        call nz,newline
        call rcvbyte
        ld l,a
        ld h,0
        call LINPRT
        ld hl,freemsg
        call PRTSTR
        pop hl
        ret
.err:   call rcvbyte
        jp raise
.bd:    ld e,E_DRIVE
        jp ERROR

newline:
        ld a,0Dh
        rst 18h
        ld a,0Ah
        rst 18h
        ret

; ---------------------------------------------------------------------------
; error messages for the disk error codes (hook in the ROM's error printer)
; ---------------------------------------------------------------------------
errmsg_hook:
        ld a,e
        cp E_FIRST
        ret c
        sub E_FIRST-1
        ld e,a
        ld hl,errtab
        ret


; (the banner texts live in the resident: the transient sector is full)
; banner texts (in the resident: the transient sector is full)
bannermsg:
        db "DISK VERSION By WildTree&Claude (c)2026", 0Dh, 0Ah
        db "Ver 1.0.3", 0Dh, 0Ah, 0       ; version (also in README.md)
bytesmsg:
        db " Bytes free", 0Dh, 0Ah, 0
freemsg:
        db " clusters free", 0Dh, 0Ah, 0
crlf:   db 0Dh, 0Ah
eofc:   db 1Ah

errtab: db 0
        db 0                            ; 50
        db 0                            ; 51
        db "Bad file number", 0         ; 52
        db "File not found", 0          ; 53
        db "Bad file mode", 0           ; 54
        db "File already open", 0       ; 55
        db 0                            ; 56
        db "Disk I/O error", 0          ; 57
        db "File already exists", 0     ; 58
        db 0, 0                         ; 59 60
        db "Disk full", 0               ; 61
        db "Input past end", 0          ; 62
        db 0                            ; 63
        db "Bad file name", 0           ; 64
        db 0                            ; 65
        db "Direct statement in file", 0 ; 66
        db "Too many files", 0          ; 67
        db 0, 0                         ; 68 69
        db "Disk write protected", 0    ; 70
        db 0, 0, 0, 0, 0                ; 71-75
        db "Bad drive number", 0        ; 76

; ---------------------------------------------------------------------------
; variables
; ---------------------------------------------------------------------------
drive:  db 0
fname:  ds 9
fattr:  db 0
runflg: db 0
hasadr: db 0
sflags: db 0
aload:  db 0
dtmp:   db 0
addr:   dw 0
slen:   dw 0
hdr:    ds 4
nbuf:   ds 8

resend:
        assert resend <= RESBASE+(RES_NSEC-1)*256, "resident too large"
