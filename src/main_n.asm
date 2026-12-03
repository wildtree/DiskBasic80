; resident for N-BASIC: up to the work area at EA00h
        include "common.inc"
RESBASE equ 0EA00h-RES_NSEC*256
        include "main.asm"
