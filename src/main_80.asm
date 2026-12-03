; resident for N80-BASIC (mkII): below its work area at E600h
        include "common.inc"
RESBASE equ 0E600h-RES_NSEC*256
        include "main.asm"
