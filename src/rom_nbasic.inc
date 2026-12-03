; ---------------------------------------------------------------------------
; rom_nbasic.inc - PC-8001 N-BASIC 1.1 / mkII N-BASIC 1.3 and N80-BASIC 1.0
; (N80-BASIC = the 1.3 core + an extension ROM at 6000h; same statement table)
; entry points and work area, found by disassembling nbasic.rom
; ---------------------------------------------------------------------------
SYNCHR      equ 409Bh       ; call SYNCHR / db 'c' : check (HL)=c, then CHRGET
FRMEVL      equ 4A8Fh       ; evaluate expression at HL
STRDSC      equ 549Ch       ; after FRMEVL: string -> DE = text, (HL-2) = length
GETADR      equ 592Ah       ; after FRMEVL: FAC -> HL = 16-bit value (-32768..65535)
ERROR       equ 3BF9h       ; E = error code
SNERR       equ 3BDFh       ; Syntax error
PRTSTR      equ 52EDh       ; print 0-terminated string at HL
LINPRT      equ 2D13h       ; print HL in decimal
CHGET       equ 0F75h       ; wait for a key -> A
CHPUT       equ 0257h       ; print the character in A
LINKER      equ 3D7Ah       ; re-chain program lines starting at DE
PRESAV      equ 5C24h       ; convert line pointers back to line numbers
RUNC        equ 3DF4h       ; reset text pointer, CLEAR (new stack, returns)
NEWC        equ 3DE1h       ; NEW (falls into RUNC, returns)
READY       equ 3C82h       ; "Ok" and command loop
NEWSTT      equ 41FAh       ; statement loop
INSLIN      equ 3CF2h       ; process the line in BUF (HL = BUF-1)
DETOK       equ 5762h       ; expand tokenized line at HL into BUF (0-terminated)
COLD2       equ 17D8h       ; cold start, after the memory-top setup
N80BOOTRET  equ 60CAh       ; N80-BASIC cold start, after its disk boot call (64B0h)

BUF         equ 0EC96h      ; line input buffer
TXTTAB      equ 0EB54h      ; start of program
VARTAB      equ 0EFA0h      ; end of program / start of variables
STREND      equ 0EFA4h      ; end of arrays (FRE(0) = SP - STREND)
STKTOP      equ 0EB50h      ; top of the BASIC stack
MEMSIZ      equ 0EF54h      ; highest usable byte
CURLIN      equ 0EB52h      ; current line (FFFFh direct)

; RAM hooks (F0E1h...: JP xxxx for disk statements, RET for the others)
H_LOAD      equ 0F138h      ; LOAD statement    (jp)
H_SAVE      equ 0F14Ah      ; SAVE statement    (jp)
H_FILES     equ 0F14Dh      ; FILES statement   (jp)
H_ERRMSG    equ 0F16Bh      ; error message: E = code, HL = message table (call)
H_READY     equ 0F16Eh      ; before "Ok" (call)
H_INSERT    equ 0F17Ah      ; after a program line was entered (call)
H_RUN       equ 0F189h      ; RUN with an argument: A = char (call)

; cold-start work cells set between ROM 17AFh and 17D7h
CW_EB4D     equ 0EB4Dh
CW_ED98     equ 0ED98h
CW_EB46     equ 0EB46h
CW_EF56     equ 0EF56h
CW_F02A     equ 0F02Ah
CW_EF8F     equ 0EF8Fh
