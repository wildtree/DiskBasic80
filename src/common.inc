; ---------------------------------------------------------------------------
; common.inc  - constants shared by the IPL, the main-side resident and the
;               PC-80S31 sub-side file system
; ---------------------------------------------------------------------------

; --- disk layout (N88-DISK BASIC compatible 2D) ------------------------------
; logical track = cylinder*2 + head, 16 sectors/track, 256 bytes/sector
; cluster = half a track (8 sectors), clusters 0..159
DIRTRK      equ 37          ; cylinder 18, head 1
DIRSEC1     equ 1           ; directory: sectors 1..12 (16 entries each)
DIRSECS     equ 12
IDSEC       equ 13
FATSEC      equ 14          ; FAT: sectors 14,15,16 (three identical copies)
NCLUST      equ 160

FAT_FREE    equ 0FFh
FAT_RSV     equ 0FEh
FAT_LAST    equ 0C0h        ; C1..C8 = last cluster, low nibble = sectors used

; directory entry: name(6) ext(3) attr(1) cluster(1) reserved(5)
ATTR_BIN    equ 01h         ; machine language: header start(LE), end+1(LE), data
ATTR_PROT   equ 10h         ; SAVE ,P (protected)
ATTR_BAS    equ 80h         ; tokenized BASIC (non-ASCII): FFh, program image
                            ; attribute 00h = ASCII text (CR LF lines, 1Ah at the end)

; --- system area on the boot disk ---------------------------------------------
; track 0 (cyl 0 head 0): S1 IPL, S2..S9  N-BASIC image
; track 1 (cyl 0 head 1): S1..S8 sub-system program (loaded to sub 6000h),
;                         S9..S16 N80-BASIC image
; image = 1 transient sector (init, banner, AUTO.BAS) + 7 resident sectors,
; loaded at memory top - 8 * 256
RES_NSEC    equ 8
RES_N_TRK   equ 0
RES_N_SEC   equ 2
RES_80_TRK  equ 1
RES_80_SEC  equ 9
SUB_TRK     equ 1
SUB_NSEC    equ 8

SUBBASE     equ 6000h       ; sub-side program (PC-80S31 user RAM 6000h-7EFFh)
TOOLBASE    equ 0C000h      ; tools (FORMAT, DCOPY, DELETE, COPY, REN) load address (main RAM)

; --- sub-side operations (sent after PC-80S31 command 0Dh "execute") --------
OP_FILES    equ 1           ; drive               -> list
OP_OPEN     equ 2           ; drive name[9]       -> status, attr
OP_READ     equ 3           ; len(lo,hi)          -> chunks [n][data]..[0], status
OP_LINE     equ 4           ;                     -> 0,n,data | 1 (EOF) | code
OP_SAVE     equ 5           ; drive name[9] attr  -> status; chunks..[0] -> status
OP_SYSRD    equ 6           ;                     -> status (system tracks of drive 1 -> sub RAM)
OP_FORMAT   equ 7           ; drive               -> 1 per track .. status
OP_SYSWR    equ 8           ; drive               -> status (system tracks from sub RAM)
OP_COPY     equ 9           ; source dest         -> 1 per track .. status
OP_DELETE   equ 10          ; drive pattern[9] mode -> {1, name[9]}* 0, status
                            ;   pattern: '?' = any character; mode 0 = list, 1 = delete
OP_FCOPY    equ 11          ; sdrive sname[9] ddrive dname[9] -> status (file copy)
OP_RENAME   equ 12          ; drive old[9] new[9] -> status (E_EXISTS: new name taken)
OP_LAST     equ 12
PROGRESS    equ 1           ; per-track progress byte (never a status code)

; --- error codes (BASIC level) ----------------------------------------------
E_FC        equ 5           ; Illegal function call
E_OM        equ 7           ; Out of memory
E_BADDATA   equ 25          ; Bad File Data (N-BASIC message)
E_NOTFOUND  equ 53          ; File not found
E_IO        equ 57          ; Disk I/O error
E_EXISTS    equ 58          ; File already exists
E_FULL      equ 61          ; Disk full
E_NAME      equ 64          ; Bad file name
E_DIRECT    equ 66          ; Direct statement in file
E_TOOMANY   equ 67          ; Too many files
E_WP        equ 70          ; Disk write protected
E_DRIVE     equ 76          ; Bad drive number
E_FIRST     equ 50          ; first code of the resident's message table
