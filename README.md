# DISKBASIC — PC-8001 N-BASIC / mkII N80-BASIC disk LOAD/SAVE

A boot disk `DISKBASIC.d88` (2D) that adds LOAD / SAVE / RUN / FILES on the disk.
The disk layout is the same as N88-DISK BASIC's.
The file-system logic (directory, FAT, cluster handling) runs on the PC-80S31's sub CPU.
The main side keeps only parsing and the data transfer (1.75 KB).

## Supported environments
| Machine / mode | Resident area | BASIC free memory reduction |
|---|---|---|
| PC-8001 N-BASIC 1.1 | E300h-E9FFh | 1.75 KB |
| PC-8001mkII N-BASIC 1.3 | E300h-E9FFh | 1.75 KB |
| PC-8001mkII N80-BASIC 1.0 | DF00h-E5FFh | 1.75 KB |

## Commands
```
load "[d:]name"[,addr][,r]       BASIC (ASCII/binary) or machine code. ,r = run / jump
save "[d:]name"[,a][,p]          BASIC (binary; ,a = ASCII; ,p = protect attribute)
save "[d:]name",start,length     machine code (,a and ,p cannot be combined → Illegal function call)
run  "[d:]name"[,addr]           = load ...,r (the type is detected from the attribute)
files [d]                        list the directory (M = machine code / B = binary / A = ASCII)
```
- Drive: `1:` to `4:` (default 1).
- A start address on a BASIC file → Illegal function call.

## Tools (included on the disk)
```
run "format"     format a 2D disk → "Transfer system (Y/N)?" → Y makes the disk bootable
run "dcopy"      DISKCOPY: asks for the source and destination drives (they must differ), formats the destination and copies the whole disk
```
- Both are machine code loaded at C000h. A BASIC program in memory may be overwritten.
- The format and copy work runs on the PC-80S31 side (format: the ROM routine 01E7h, per track).
- The system to transfer (tracks 0-1 of drive 1) is read into sub RAM when FORMAT starts, so the system disk in drive 1 can be swapped out.
- N88 file names are 6+3 characters, so DISKCOPY is stored as `DCOPY`.

## File format (N88-DISK BASIC compatible)
- Directory: track 37 (cylinder 18, back side) S1-12; FAT S14-16.
- Attributes: 00h = ASCII, 80h = binary BASIC (FFh + program image), 01h = machine code (start, end+1, data), +10h = ,P.

## Build
`python build.py` (needs `tools/z80asm`: Rust, which uses `../emu/crates/emu-asm`).
Tests: `python tools/mktest.py machines/pc8001mk2.toml mk2n80` → `python tools/emu.py build/mk2n80.json`.

## Limitations
- ,P only sets the attribute (no encryption or LIST protection).
- File names are case-sensitive.
- The startup "xxxxx Bytes free" is the same value as FRE(0) at the Ok prompt.
- A variable named `a` / `p` / `r` written right after a comma is taken as an option.
