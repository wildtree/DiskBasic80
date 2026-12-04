; resident for N-BASIC: up to the work area at EA00h
        include "common.inc"
RESBASE equ 0EA00h-(RES_NSEC-1)*256   ; resident; the image starts a sector lower
        include "main.asm"
