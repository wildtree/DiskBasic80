; resident for N80-BASIC (mkII): below its work area at E600h
        include "common.inc"
RESBASE equ 0E600h-(RES_NSEC-1)*256   ; resident; the image starts a sector lower
        include "main.asm"
