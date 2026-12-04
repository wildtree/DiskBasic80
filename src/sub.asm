; ===========================================================================
; sub.asm - file system running on the PC-80S31 sub CPU
;
; Loaded by the IPL into sub RAM at 6000h (PC-80S31 command 0Eh).
; The main side calls it through the ROM command 0Dh (execute 6000h) followed
; by an operation byte and its parameters; every operation ends by returning
; to the ROM command loop (00C1h), so the unit stays an ordinary PC-80S31
; between operations.
;
; All directory / FAT / cluster handling is done here: the main side only
; sends file names and streams data.
; Note: the ROM's send routine (rst 18h) returns with A destroyed.
; ===========================================================================

        include "common.inc"

; --- PC-80S31 ROM ---------------------------------------------------------------
IDLE    equ 00C1h               ; command loop
RDSEC   equ 02D5h               ; read  B sectors: C=drive D=track E=sector HL=buf, CY=error
WRSEC   equ 0396h               ; write B sectors (same registers)
DMODE   equ 7F1Ch               ; per-drive mode, FFh = double sided (track = cyl*2+head)
FDCST1  equ 7F0Eh               ; ST1 of the last FDC command (bit1 = not writable)
RECAL   equ 0196h               ; recalibrate drive C (CY: bad drive)
FMTTRK  equ 01E7h               ; format track D of drive C: 16 x 256 bytes, filler FFh

; --- sub RAM --------------------------------------------------------------------
WRBUF   equ 4000h               ; one cluster (2KB) being written
RDBUF   equ 5000h               ; one cluster (2KB) being read
FATBUF  equ 7000h
DIRBUF  equ 7100h
LINEBUF equ 7200h
VARS    equ 7300h
SYSBUF  equ 4000h               ; tracks 0-1 (8KB) kept from OP_SYSRD to OP_SYSWR
CHAIN   equ 7400h               ; cluster list of the file being copied (OP_FCOPY)

drive   equ VARS+0
fname   equ VARS+1              ; 9 bytes
attr    equ VARS+10
dirsec  equ VARS+11             ; sector held in DIRBUF
dirent  equ VARS+12             ; (word) entry found by find
fssec   equ VARS+14             ; first free directory slot: sector (0 = none)
fsptr   equ VARS+15             ; (word)                     entry pointer
rdcur   equ VARS+17             ; next cluster to read (>= NCLUST: none)
rdcnt   equ VARS+18             ; (word) bytes left in RDBUF
rdptr   equ VARS+20             ; (word)
rdeof   equ VARS+22
oldclu  equ VARS+23             ; chain of the file being replaced
wrfirst equ VARS+24
wrlast  equ VARS+25
wrptr   equ VARS+26             ; (word)
wrerr   equ VARS+28
nsec    equ VARS+29
remain  equ VARS+30             ; (word)
srcdrv  equ VARS+32
dstdrv  equ VARS+33
dmode   equ VARS+34
dirty   equ VARS+35             ; directory sector changed
anydel  equ VARS+36             ; FAT changed
dstname equ VARS+37             ; 9 bytes: second name (OP_FCOPY, OP_RENAME)

        org SUBBASE

entry:
        ld hl,DMODE             ; all drives double sided
        ld a,0FFh
        ld (hl),a
        inc hl
        ld (hl),a
        inc hl
        ld (hl),a
        inc hl
        ld (hl),a
        rst 10h                 ; operation
        or a
        jp z,IDLE
        cp OP_LAST+1
        jp nc,IDLE
        add a,a
        ld e,a
        ld d,0
        ld hl,optab-2
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld de,IDLE
        push de
        jp (hl)

optab:  dw op_files, op_open, op_read, op_line, op_save
        dw op_sysrd, op_format, op_syswr, op_copy, op_delete
        dw op_fcopy, op_rename

; ---------------------------------------------------------------- helpers
sendret:
        rst 18h
        ret

; drive and 9-byte name from the main side
getname:
        rst 10h
        ld (drive),a
        ld hl,fname
        jr getn9
; second 9-byte name -> dstname
getnew: ld hl,dstname
getn9:  ld b,9
.l:     rst 10h
        ld (hl),a
        inc hl
        djnz .l
        ret

; exchange fname and dstname
swapn:  ld hl,fname
        ld de,dstname
        ld b,9
.l:     ld a,(de)
        ld c,(hl)
        ld (hl),a
        ld a,c
        ld (de),a
        inc hl
        inc de
        djnz .l
        ret

; read / write B sectors at track D sector E <-> HL. CY: error, A = code
rdsecs:
        push bc
        push de
        push hl
        ld a,(drive)
        ld c,a
        call RDSEC
        pop hl
        pop de
        pop bc
        ld a,E_IO
        ret

wrsecs:
        push bc
        push de
        push hl
        ld a,(drive)
        ld c,a
        call WRSEC
        pop hl
        pop de
        pop bc
        ret nc
; after a failed write or format: CY, A = E_WP or E_IO
wrerrc: ld a,(FDCST1)
        and 02h
        ld a,E_WP
        scf
        ret nz
        ld a,E_IO
        scf
        ret

; cluster A -> D = track, E = first sector
clupos:
        push af
        srl a
        ld d,a
        pop af
        and 1
        rlca
        rlca
        rlca
        inc a
        ld e,a
        ret

; HL = FATBUF + A
fatptr:
        ld hl,FATBUF
        add a,l
        ld l,a
        ret                     ; FATBUF is page aligned and A < 256

rdfat:
        ld hl,FATBUF
        ld de,DIRTRK*256+FATSEC
        ld b,1
        jp rdsecs

wrfat:
        ld e,FATSEC
.l:     ld d,DIRTRK
        ld b,1
        ld hl,FATBUF
        call wrsecs
        ret c
        inc e
        ld a,e
        cp FATSEC+3
        jr c,.l
        xor a
        ret

; read directory sector A into DIRBUF
rddir:
        ld (dirsec),a
        ld e,a
        ld d,DIRTRK
        ld b,1
        ld hl,DIRBUF
        jp rdsecs

wrdir:
        ld a,(dirsec)
        ld e,a
        ld d,DIRTRK
        ld b,1
        ld hl,DIRBUF
        jp wrsecs

; find fname. NC: found, HL = (dirent) = entry in DIRBUF.
; CY: A = E_NOTFOUND or E_IO. Records the first free slot in fssec/fsptr.
find:
        xor a
        ld (fssec),a
        ld a,DIRSEC1
.sec:   push af
        call rddir
        jr nc,.rd
        pop bc
        scf
        ret
.rd:    ld hl,DIRBUF
        ld b,16
.ent:   ld a,(hl)
        cp 0FFh
        jr z,.end
        or a
        jr z,.free
        push bc
        push hl
        ld de,fname
        ld b,9
.cmp:   ld a,(de)
        cp (hl)
        jr nz,.ne
        inc de
        inc hl
        djnz .cmp
        pop hl
        pop bc
        pop af
        ld (dirent),hl
        or a
        ret
.ne:    pop hl
        pop bc
        jr .next
.free:  call .mark
.next:  ld de,16
        add hl,de
        djnz .ent
        pop af
        inc a
        cp DIRSEC1+DIRSECS
        jr c,.sec
        ld a,E_NOTFOUND
        scf
        ret
.end:   call .mark
        pop af
        ld a,E_NOTFOUND
        scf
        ret
.mark:  ld a,(fssec)
        or a
        ret nz
        ld a,(dirsec)
        ld (fssec),a
        ld (fsptr),hl
        ret

; free the chain starting at cluster A
freechain:
        ld b,NCLUST
.l:     cp NCLUST
        ret nc
        call fatptr
        ld a,(hl)
        ld (hl),FAT_FREE
        djnz .l
        ret

; find a free cluster: A = cluster (NC) or CY, A = E_FULL
; searches outward from the directory track like a fresh N88 disk fills up
alloc:
        ld c,DIRTRK*2+2
        ld b,NCLUST-(DIRTRK*2+2)
        call .scan
        ret nc
        ld c,0
        ld b,DIRTRK*2
        call .scan
        ret nc
        ld a,E_FULL
        ret
.scan:  ld a,c
        call fatptr
.l:     ld a,(hl)
        inc a
        jr z,.got
        inc hl
        inc c
        djnz .l
        scf
        ret
.got:   ld a,c
        or a
        ret

; ---------------------------------------------------------------- OP_FILES
; in : drive
; out: status; if 0: { 1, name[9], attr }* 0, free clusters
;      a disk error during the listing is sent as FFh, code
op_files:
        rst 10h
        ld (drive),a
        call rdfat
        jp c,sendret
        xor a
        rst 18h
        ld a,DIRSEC1
.sec:   push af
        call rddir
        jr c,.err
        ld hl,DIRBUF
        ld b,16
.ent:   ld a,(hl)
        cp 0FFh
        jr z,.done
        or a
        jr z,.next
        ld a,1
        rst 18h
        push hl
        push bc
        ld b,10
.s:     ld a,(hl)
        rst 18h
        inc hl
        djnz .s
        pop bc
        pop hl
.next:  ld de,16
        add hl,de
        djnz .ent
        pop af
        inc a
        cp DIRSEC1+DIRSECS
        jr c,.sec
        push af
.done:  pop af
        xor a
        rst 18h
        ld hl,FATBUF
        ld bc,NCLUST*256
.f:     ld a,(hl)
        inc a
        jr nz,.nf
        inc c
.nf:    inc hl
        djnz .f
        ld a,c
        rst 18h
        ret
.err:   pop bc
        push af
        ld a,0FFh
        rst 18h
        pop af
        rst 18h
        ret

; ---------------------------------------------------------------- OP_OPEN
; in : drive, name[9]      out: status; if 0: attr
op_open:
        call getname
        call rdfat
        jp c,sendret
        call find
        jp c,sendret
        ld de,9
        add hl,de
        ld a,(hl)
        ld (attr),a
        inc hl
        ld a,(hl)
        ld (rdcur),a
        ld hl,0
        ld (rdcnt),hl
        xor a
        ld (rdeof),a
        rst 18h
        ld a,(attr)
        rst 18h
        ret

; load the next cluster of the open file into RDBUF
; NC: rdcnt > 0.  CY: A = 0 end of file, else error code
fill:
        ld a,(rdcur)
        cp NCLUST
        jr nc,.eof
        ld c,a
        call fatptr
        ld a,(hl)
        cp NCLUST
        jr c,.mid
        cp FAT_LAST+1
        jr c,.bad
        cp FAT_LAST+9
        jr nc,.bad
        and 0Fh
        ld b,a
        ld a,0FFh
        jr .go
.mid:   ld b,8
.go:    ld (rdcur),a
        ld a,c
        call clupos
        ld hl,RDBUF
        ld (rdptr),hl
        call rdsecs
        ret c
        ld a,b
        ld (rdcnt+1),a
        xor a
        ld (rdcnt),a
        ret
.bad:   ld a,0FFh
        ld (rdcur),a
        ld a,E_BADDATA
        scf
        ret
.eof:   xor a
        scf
        ret

; next byte of the open file: NC A = byte, CY as fill
getbyte:
        ld hl,(rdcnt)
        ld a,h
        or l
        jr nz,.g
        call fill
        ret c
.g:     ld hl,(rdcnt)
        dec hl
        ld (rdcnt),hl
        ld hl,(rdptr)
        ld a,(hl)
        inc hl
        ld (rdptr),hl
        or a
        ret

; ---------------------------------------------------------------- OP_READ
; in : length (lo, hi)
; out: chunks [n 1..255][n bytes] ... [0], status (0 = ok / end of file)
op_read:
        rst 10h
        ld l,a
        rst 10h
        ld h,a
        ld (remain),hl
.loop:  ld hl,(remain)
        ld a,h
        or l
        jr z,.ok
        ld hl,(rdcnt)
        ld a,h
        or l
        jr nz,.have
        call fill
        jr nc,.have
        or a
        jr z,.ok
        push af
        xor a
        rst 18h
        pop af
        rst 18h
        ret
.have:  ld b,255
        ld hl,(remain)
        ld a,h
        or a
        jr nz,.r1
        ld a,l
        cp b
        jr nc,.r1
        ld b,a
.r1:    ld hl,(rdcnt)
        ld a,h
        or a
        jr nz,.r2
        ld a,l
        cp b
        jr nc,.r2
        ld b,a
.r2:    ld a,b
        rst 18h
        ld c,b
        ld hl,(rdptr)
.s:     ld a,(hl)
        rst 18h
        inc hl
        djnz .s
        ld (rdptr),hl
        ld hl,(rdcnt)
        or a
        sbc hl,bc
        ld (rdcnt),hl
        ld hl,(remain)
        or a
        sbc hl,bc
        ld (remain),hl
        jr .loop
.ok:    xor a
        rst 18h
        xor a                   ; (rst 18h does not keep A)
        rst 18h
        ret

; ---------------------------------------------------------------- OP_LINE
; out: 0, n, n bytes (one text line without CR/LF) | 1 (end of file) | code
op_line:
        ld a,(rdeof)
        or a
        jr nz,.eof
        ld hl,LINEBUF
        ld c,0
.l:     push hl
        push bc
        call getbyte
        pop bc
        pop hl
        jr c,.end
        cp 0Dh
        jr z,.line
        cp 1Ah
        jr z,.eofm
        cp 0Ah
        jr z,.l
        or a
        jr z,.l
        ld b,a
        ld a,c
        inc a
        jr z,.l                 ; longer than 255: drop the rest
        ld (hl),b
        inc hl
        ld c,a
        jr .l
.end:   or a
        jr nz,.err
.eofm:  ld a,1
        ld (rdeof),a
        ld a,c
        or a
        jr z,.eof
.line:  xor a
        rst 18h
        ld a,c
        rst 18h
        ld a,c
        or a
        ret z
        ld b,c
        ld hl,LINEBUF
.s:     ld a,(hl)
        rst 18h
        inc hl
        djnz .s
        ret
.eof:   ld a,1
.err:   rst 18h
        ret

; ---------------------------------------------------------------- OP_SAVE
; in : drive, name[9], attr      out: status
; then (if 0) in: chunks [n][n bytes] ... [0]      out: status
op_save:
        call getname
        rst 10h
        ld (attr),a
        call rdfat
        jp c,sendret
        call newent
        jp c,sendret
        call wrinit
        rst 18h                 ; A = 0: go ahead
        ld hl,WRBUF
.chunk: rst 10h
        or a
        jr z,.close
        ld b,a
.byte:  rst 10h
        ld (hl),a
        inc hl
        ld a,h
        cp high(WRBUF+800h)
        call z,.full
        djnz .byte
        jr .chunk
.full:  push bc
        ld a,8
        call flush
        pop bc
        ld hl,WRBUF
        ret
.close: ld (wrptr),hl
        ld de,WRBUF
        or a
        sbc hl,de               ; bytes in the last cluster (< 800h)
        ld b,h
        ld a,l
        or a
        jr z,.np
        inc b
        ld a,(attr)
        and ATTR_BIN|ATTR_BAS
        ld c,0
        jr nz,.p0
        ld c,1Ah
.p0:    ld hl,(wrptr)
.pad:   ld (hl),c
        inc hl
        ld a,l
        or a
        jr nz,.pad
.np:    ld a,b
        or a
        jr nz,.fl
        ld a,(wrfirst)
        inc a
        jr nz,commit
        ld hl,WRBUF             ; empty file: one sector
        ld c,0
.z:     ld (hl),c
        inc l
        jr nz,.z
        ld a,1
.fl:    call flush
; write the directory entry and the FAT, free the replaced chain; send status
commit: ld a,(wrerr)
        or a
        jr nz,.reply
        ld a,(oldclu)
        call freechain
        ld a,(fssec)
        call rddir
        jr c,.reply
        ld de,(fsptr)
        ld hl,fname
        ld bc,9
        ldir
        ld a,(attr)
        ld (de),a
        inc de
        ld a,(wrfirst)
        ld (de),a
        inc de
        xor a
        ld b,5
.zz:    ld (de),a
        inc de
        djnz .zz
        call wrdir
        jr c,.reply
        call wrfat
        jr c,.reply
        xor a
.reply: rst 18h
        ret

; directory slot for fname (FAT in FATBUF): the entry of an existing file
; (its chain goes to oldclu) or the first free one. CY: A = code
newent: call find
        jr nc,.exist
        cp E_NOTFOUND
        scf
        ret nz
        ld a,(fssec)
        or a
        ld a,E_TOOMANY
        scf
        ret z
        ld a,0FFh
        ld (oldclu),a
        or a
        ret
.exist: ld de,10
        add hl,de
        ld a,(hl)
        ld (oldclu),a
        ld a,(dirsec)
        ld (fssec),a
        ld hl,(dirent)
        ld (fsptr),hl
        or a
        ret

; start a new chain -> A = 0
wrinit: xor a
        ld (wrerr),a
        dec a
        ld (wrfirst),a
        ld (wrlast),a
        inc a
        ret

; write A sectors of WRBUF to a newly allocated cluster and chain it
flush:
        ld (nsec),a
        ld a,(wrerr)
        or a
        ret nz
        call alloc
        jr c,.err
        ld c,a
        call clupos
        ld a,(nsec)
        ld b,a
        ld hl,WRBUF
        call wrsecs
        jr c,.err
        ld a,(wrlast)
        cp 0FFh
        jr nz,.lk
        ld a,c
        ld (wrfirst),a
        jr .mk
.lk:    call fatptr
        ld (hl),c
.mk:    ld a,c
        ld (wrlast),a
        call fatptr
        ld a,(nsec)
        or FAT_LAST
        ld (hl),a
        ret
.err:   ld (wrerr),a
        ret

; ---------------------------------------------------------------- disk tools
; status byte: CY -> A (code), NC -> 0
status: jp c,sendret
        xor a
        jp sendret

; read / write a whole track D of (drive) <-> HL
rdtrk:  ld e,1
        ld b,16
        jp rdsecs
wrtrk:  ld e,1
        ld b,16
        jp wrsecs

; prepare drive A for formatting: forget cached data, recalibrate. CY: error
fmtprep:
        ld c,a
        ld a,(7F17h)            ; the ROM's read cache (as command 05h does)
        or a
        jr z,.n
        ld a,(7F18h)
        sub c
        jr nz,.n
        dec a
        ld (7F18h),a
.n:     call RECAL
        ld a,E_DRIVE
        ret

; format track D of drive (dstdrv). CY: A = code
fmtone: push de
        ld a,(dstdrv)
        ld c,a
        call FMTTRK
        pop de
        ret nc
        jp wrerrc

; ---------------------------------------------------------------- OP_SYSRD
op_sysrd:
        xor a
        ld (drive),a
        ld hl,SYSBUF
        ld d,0
        call rdtrk
        jr c,.e
        ld hl,SYSBUF+1000h
        ld d,1
        call rdtrk
        jr c,.e
        ld a,(SYSBUF)           ; boot sector of a data disk: RET
        cp 0C9h
        jr z,.ns
        cp 0FFh
        jr z,.ns
        or a
        jr .e
.ns:    ld a,E_NOTFOUND
        scf
.e:     jr status

; ---------------------------------------------------------------- OP_FORMAT
op_format:
        rst 10h
        ld (drive),a
        ld (dstdrv),a
        call fmtprep
        jp c,status
        ld d,0
.t:     call fmtone
        jp c,status
        ld a,PROGRESS
        rst 18h
        inc d
        ld a,d
        cp 80
        jr c,.t
        ; empty file system
        ld hl,DIRBUF            ; directory: all FFh
        ld a,0FFh
.d:     ld (hl),a
        inc l
        jr nz,.d
        ld de,DIRTRK*256+DIRSEC1
.ds:    ld b,1
        call wrsecs
        jp c,status
        inc e
        ld a,e
        cp DIRSEC1+DIRSECS
        jr c,.ds
        ld hl,FATBUF            ; FAT: free, but the directory track
.f:     ld (hl),0FFh
        inc l
        jr nz,.f
        ld l,DIRTRK*2
        ld (hl),FAT_RSV
        inc l
        ld (hl),FAT_RSV
        call wrfat
        jp c,status
        ld hl,DIRBUF            ; ID sector: zeros
.z:     ld (hl),0
        inc l
        jr nz,.z
        ld de,DIRTRK*256+IDSEC
        ld b,1
        call wrsecs
        jp c,status
        ld (hl),0C9h            ; boot sector: RET (BASIC starts as usual)
        ld de,0001h
        ld b,1
        call wrsecs
        jp status

; ---------------------------------------------------------------- OP_SYSWR
op_syswr:
        rst 10h
        ld (drive),a
        ld hl,SYSBUF
        ld d,0
        call wrtrk
        jr c,.e
        ld hl,SYSBUF+1000h
        ld d,1
        call wrtrk
        jr c,.e
        call rdfat
        jr c,.e
        ld b,4                  ; clusters 0-3 (tracks 0-1): reserved
.r:     ld (hl),FAT_RSV
        inc l
        djnz .r
        call wrfat
.e:     jp status

; ---------------------------------------------------------------- OP_COPY
op_copy:
        rst 10h
        ld (srcdrv),a
        rst 10h
        ld (dstdrv),a
        call fmtprep
        jr c,.e
        ld d,0
.t:     ld a,(srcdrv)
        ld (drive),a
        ld hl,SYSBUF
        call rdtrk
        jr c,.e
        call fmtone
        jr c,.e
        ld a,(dstdrv)
        ld (drive),a
        ld hl,SYSBUF
        call wrtrk
        jr c,.e
        ld a,PROGRESS
        rst 18h
        inc d
        ld a,d
        cp 80
        jr c,.t
        or a
.e:     jp status

; ---------------------------------------------------------------- OP_DELETE
; in : drive, pattern[9] ('?' = any), mode (0 = list, 1 = delete)
; out: {1, name[9]} for every match, 0, status
op_delete:
        call getname
        rst 10h
        ld (dmode),a
        xor a
        ld (anydel),a
        call rdfat
        jr c,.fail
        ld a,DIRSEC1
.sec:   push af
        call rddir
        jr c,.err
        xor a
        ld (dirty),a
        ld hl,DIRBUF
        ld b,16
.ent:   ld a,(hl)
        inc a
        jr z,.last              ; FFh: end of the directory
        dec a
        jr z,.next              ; 00h: deleted
        push bc
        push hl
        ld de,fname
        ld b,9
.cmp:   ld a,(de)
        cp '?'
        jr z,.eq
        cp (hl)
        jr nz,.ne
.eq:    inc de
        inc hl
        djnz .cmp
        pop hl
        push hl
        ld a,1
        rst 18h
        ld b,9
.s:     ld a,(hl)
        rst 18h
        inc hl
        djnz .s
        ld a,(dmode)
        or a
        jr z,.ne
        ld a,(hl)               ; HL = entry+9: attribute, then cluster
        inc hl
        ld a,(hl)
        call freechain
        pop hl
        push hl
        ld (hl),0               ; deleted
        ld a,1
        ld (dirty),a
        ld (anydel),a
.ne:    pop hl
        pop bc
.next:  ld de,16
        add hl,de
        djnz .ent
        call .wr
        jr c,.err
        pop af
        inc a
        cp DIRSEC1+DIRSECS
        jr c,.sec
        jr .fat
.last:  call .wr
        jr c,.err
        pop af
.fat:   ld a,(anydel)
        or a
        call nz,wrfat
        jr .fail                ; NC: ok
.err:   pop bc
.fail:  push af                 ; end of the list, then the status
        xor a
        rst 18h
        pop af
        jp status
.wr:    ld a,(dirty)
        or a
        ret z
        jp wrdir

; ---------------------------------------------------------------- OP_FCOPY
; in : src drive, src name[9], dst drive, dst name[9]    out: status
; copies cluster by cluster; an existing destination file is replaced
op_fcopy:
        call getname
        ld a,(drive)
        ld (srcdrv),a
        rst 10h
        ld (dstdrv),a
        call getnew
        call rdfat
        jr c,.e
        call find
        jr c,.e
        ld de,9
        add hl,de
        ld a,(hl)
        ld (attr),a
        inc hl
        ld a,(hl)
        ld de,CHAIN             ; clusters, then the last-cluster mark
        ld b,NCLUST
.c:     ld (de),a
        inc de
        cp NCLUST
        jr nc,.ce
        call fatptr
        ld a,(hl)
        djnz .c
.bad:   ld a,E_BADDATA
        scf
.e:     jp status
.ce:    sub FAT_LAST+1
        cp 8
        jr nc,.bad
        call swapn              ; destination
        ld a,(dstdrv)
        ld (drive),a
        call rdfat
        jr c,.e
        call newent
        jr c,.e
        call wrinit
        ld hl,CHAIN
.l:     ld a,(hl)
        cp NCLUST
        jp nc,commit
        inc hl
        push hl
        ld b,8                  ; sectors in this cluster
        ld a,(hl)
        cp NCLUST
        jr c,.n8
        and 0Fh
        ld b,a
.n8:    dec hl
        ld a,(hl)
        call clupos
        ld a,(srcdrv)
        ld (drive),a
        ld hl,WRBUF
        call rdsecs
        push af
        ld a,(dstdrv)
        ld (drive),a
        pop af
        jr c,.rerr
        ld a,b
        call flush
        jr .nx
.rerr:  ld (wrerr),a
.nx:    pop hl
        ld a,(wrerr)
        or a
        jr z,.l
        jp commit

; ---------------------------------------------------------------- OP_RENAME
; in : drive, old name[9], new name[9]    out: status
; fails with E_EXISTS if the new name is taken (nothing changes)
op_rename:
        call getname
        call getnew
        call swapn
        call find               ; the new name must be free
        jr c,.nf
        ld a,E_EXISTS
        jp sendret
.nf:    cp E_NOTFOUND
        jp nz,sendret
        call swapn
        call find
        jp c,sendret
        ex de,hl
        ld hl,dstname
        ld bc,9
        ldir
        call wrdir
        jp status

subend:
        assert subend <= SUBBASE+SUB_NSEC*256, "sub program too large"
        assert subend <= FATBUF, "sub program overlaps buffers"
