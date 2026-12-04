# DISKBASIC — PC-8001 N-BASIC / mkII N80-BASIC disk LOAD/SAVE

Version 1.0.4

A boot disk `DISKBASIC.d88` (2D) that adds LOAD / SAVE / RUN / FILES on the disk.
The disk layout is the same as N88-DISK BASIC's.
The file-system logic (directory, FAT, cluster handling) runs on the PC-80S31's sub CPU.
The main side keeps only parsing and the data transfer (1.75 KB).
If the boot disk has `AUTO.BAS`, it is loaded and run at startup.

Startup screen:
```
DISK VERSION By WildTree&Claude (c)2026
Ver 1.0.4
24994 Bytes free
Ok
```

## Supported environments
| Machine / mode | Resident area | BASIC free memory reduction |
|---|---|---|
| PC-8001 N-BASIC 1.1 | E300h-E9FFh | 1.75 KB |
| PC-8001mkII N-BASIC 1.3 | E300h-E9FFh | 1.75 KB |
| PC-8001mkII N80-BASIC 1.0 | DF00h-E5FFh | 1.75 KB |

The IPL looks at the ROM, picks the matching image, and the BASIC memory top (MEMSIZ) is lowered below the resident.
The image is one transient sector (startup code: init, startup message, AUTO.BAS) followed by the 7-sector resident. The transient sector sits in the BASIC string area and is given back to BASIC after the first "Ok", so it costs no memory.

## Memory map

### Main CPU (Z80, PC-8001 / mkII)
| Address | N-BASIC 1.1 / 1.3 | N80-BASIC (mkII) |
|---|---|---|
| 0000h-5FFFh | N-BASIC ROM | N-BASIC 1.3 core ROM |
| 6000h-7FFFh | (option ROM area) | N80 extension ROM |
| 8000h-     | BASIC program, variables, arrays | same |
| C000h-CCFFh | the tools while they run: program (up to 1.5 KB) and, for DELETE / COPY / REN, the list of matching names (the IPL also uses C000h-C0FFh at boot) | same |
| -DDFFh | | BASIC stack, string area |
| DE00h-DEFFh | | transient sector (startup only; then string area up to MEMSIZ = DEFFh) |
| DF00h-E5FFh | (BASIC) | **DISKBASIC resident** (1603 bytes) |
| -E1FFh | BASIC stack, string area | |
| E200h-E2FFh | transient sector (startup only; then string area up to MEMSIZ = E2FFh) | |
| E300h-E9FFh | **DISKBASIC resident** (1603 bytes) | N80-BASIC work area (E600h-E9FFh) |
| EA00h-FFFFh | BASIC work area, hooks (F0E1h-), VRAM | same |

The resident hooks these RAM hooks of the ROM: LOAD (F138h), SAVE (F14Ah), FILES (F14Dh), RUN "file" (F189h), error messages (F16Bh), line entry (F17Ah) and the first "Ok" (F16Eh, startup message).

### Sub CPU (Z80, PC-80S31)
| Address | Use |
|---|---|
| 0000h-07FFh | PC-80S31 ROM (command loop 00C1h, sector read/write, format) |
| 4000h-47FFh | write buffer: one cluster (2 KB) of the file being saved or copied |
| 5000h-57FFh | read buffer: one cluster (2 KB) of the file being loaded |
| 4000h-5FFFh | (FORMAT / DCOPY only) copy of tracks 0-1, or one track for DCOPY |
| 6000h-66CCh | **DISKBASIC sub program** (1741 bytes, loaded by the IPL; up to 2 KB) |
| 7000h-70FFh | FAT buffer |
| 7100h-71FFh | directory sector buffer |
| 7200h-72FFh | line buffer (ASCII LOAD) |
| 7300h-73FFh | variables |
| 7400h-74A0h | cluster list of the file being copied (file COPY) |
| 7F00h-7FFFh | PC-80S31 ROM work area, stack |

### Disk (2D, logical track = cylinder × 2 + head, 16 sectors × 256 bytes)
| Place | Contents |
|---|---|
| track 0, sector 1 | IPL (loaded to C000h by the BASIC ROM) |
| track 0, sectors 2-9 | N-BASIC image (transient sector + resident), loaded to E200h |
| track 1, sectors 1-8 | sub program (loaded straight into the sub CPU at 6000h) |
| track 1, sectors 9-16 | N80-BASIC image (transient sector + resident), loaded to DE00h |
| track 37, sectors 1-12 | directory (16 bytes × 192 entries) |
| track 37, sector 13 | ID sector |
| track 37, sectors 14-16 | FAT (3 identical copies) |

Clusters 0-3 (tracks 0-1) are marked reserved (FEh) in the FAT of a system disk, so files never overwrite the system.
On a data disk they are free, and the boot sector holds only a `RET` (the machine starts plain BASIC).

## How the work is split
The main side calls the sub program through the ROM command 0Dh (execute 6000h), followed by an operation number.
After every operation the sub CPU goes back to the ROM command loop, so between operations it is an ordinary PC-80S31.

| Op | Function (sub side) |
|---|---|
| 1 FILES | read the directory and FAT, send the entries and the number of free clusters |
| 2 OPEN | find the file, send its attribute |
| 3 READ | follow the FAT chain and stream the file data |
| 4 LINE | read one line of an ASCII file (CR LF, ends at 1Ah) |
| 5 SAVE | take the data, allocate clusters, write the data, FAT (3 copies) and directory entry; replaces a file of the same name |
| 6 SYSRD | keep tracks 0-1 of drive 1 in sub RAM (FORMAT) |
| 7 FORMAT | format 80 tracks (ROM routine 01E7h), write an empty directory, FAT, ID sector and boot sector |
| 8 SYSWR | write the kept tracks 0-1 and reserve clusters 0-3 |
| 9 COPY | read a track, format the same track on the destination, write it; 80 tracks |
| 10 DELETE | list or delete the files matching a pattern (`?` = any character): free their FAT chains, mark the entries deleted (00h) |
| 11 FCOPY | copy one file, cluster by cluster, to a drive and name (the same or another drive); replaces a file of that name |
| 12 RENAME | rename one file; fails ("File already exists") without changing anything if the new name is taken |

The main side only parses the statement, sends the file name and moves the data.
Converting tokens to text for ASCII SAVE and feeding lines into the program for ASCII LOAD use the BASIC ROM's own routines.

## Commands
```
load "[d:]name"[,addr][,r]       BASIC (ASCII/binary) or machine code. ,r = run / jump
save "[d:]name"[,a][,p]          BASIC (binary; ,a = ASCII; ,p = protect attribute)
save "[d:]name",start,length     machine code (,a and ,p cannot be combined → Illegal function call)
run  "[d:]name"[,addr]           = load ...,r (the type is detected from the attribute)
files [d]                        list the directory (M = machine code / B = binary / A = ASCII)
```
- Drive: `1:` to `4:` (default 1). File name: up to 6 characters + `.` + up to 3 characters of extension.
- A start address on a BASIC file → Illegal function call.

Examples:
```
load "hello.bas"          load a BASIC program (ASCII or binary, found from the attribute)
load "hello.bas",r        load and run
run "2:game"              load from drive 2 and run
save "prog"               save as binary BASIC
save "prog.asc",a         save as ASCII text
save "prog",p             save with the protect attribute (10h)
save "mc.bin",&hc800,256  save 256 bytes from C800h as machine code
load "mc.bin"             load at the saved address (C800h)
load "mc.bin",&hd000,r    load at D000h and jump there
run "mc.bin"              load at the saved address and jump there
files                     list drive 1
files 2                   list drive 2
```

FILES output (three entries per line, then the free space):
```
hello .bas A beep  .bin M format.     M
dcopy .     M
150 clusters free
```

Errors (besides the usual BASIC ones): File not found, Disk I/O error, Disk full, Bad file name, Direct statement in file, Too many files, Disk write protected, Bad drive number, Bad File Data.

## AUTO.BAS
If the boot disk (drive 1) has a file named `AUTO.BAS` (upper case), it is loaded and run right after the startup message, the same as `run "AUTO.BAS"`.
- It may be ASCII or binary BASIC (machine code works too: it is loaded at its saved address and jumped to).
- Without AUTO.BAS the machine just shows "Ok".
- To turn it off, delete it with the DELETE tool (`run "delete"`, then `AUTO.BAS`), or rename it with REN.
- Example: `save "AUTO.BAS",a` saves the current program as the auto-start program.

## Tools (included on the disk)

### FORMAT — `run "format"`
```
FORMAT for DISK BASIC (2D)
Drive (1-4)? 2
Insert a disk into drive 2
and press RETURN (ESC to quit)
Formatting....................
Transfer system (Y/N)? Y
System transferred
Format complete
Format another (Y/N)? N
Ok
```
1. Type the drive number (1-4). ESC or STOP cancels.
2. Insert the disk and press RETURN. The whole disk (80 tracks) is formatted and gets an empty directory and FAT. All data on it is lost.
3. "Transfer system (Y/N)?": Y writes the system (IPL, residents, sub program) and makes the disk bootable. N leaves a data disk.
4. "Format another (Y/N)?": Y repeats from step 1.

The system is read from drive 1 into the sub CPU's RAM when FORMAT starts. You can therefore take the system disk out of drive 1 and format another disk there. If drive 1 had no system disk at that time, the transfer answers "No system disk in drive 1".

### DCOPY (DISKCOPY) — `run "dcopy"`
```
DISKCOPY for DISK BASIC (2D)
Source drive (1-4)? 1
Destination drive (1-4)? 2
Copy drive 1 to drive 2
All data in drive 2 will be lost
Press RETURN (ESC to quit)
Copying....................
Copy complete
Ok
```
- Source and destination must be different drives ("Source and destination must differ" otherwise).
- The destination is formatted track by track while it is copied, so it may be a new, unformatted disk. All 80 tracks are copied, so the copy is identical, including the system.
- N88 file names are 6+3 characters, so DISKCOPY is stored as `DCOPY`.

### DELETE — `run "delete"`
```
DELETE for DISK BASIC
File name ([d:]name, * ?)? *.bas
hello .bas
prog  .bas
Delete 2 file(s) (Y/N)? Y
2 file(s) deleted
Ok
```
- Type `[d:]name[.ext]` (drive 1 when omitted). BS deletes a character; ESC or STOP cancels.
- Wildcards: `?` = any one character, `*` = the rest of the name (or of the extension) is anything.
  - `*.bas` all `.bas` files, `*.*` every file, `game?.*` `game1.bas`, `gameA.bin`, ...
  - Without a `.` only files with no extension match (`d*` matches `dcopy` but not `data.bas`).
- The matching files are listed first; nothing is deleted unless you answer Y.
- File names are case-sensitive, as everywhere else. Protected (,P) files are deleted too.

### COPY — `run "copy"`
```
COPY for DISK BASIC
Source ([d:]name, * ?)? *.bas
Destination ([d:][name])? 2:
Move (delete the source) (Y/N)? N
hello .bas -> 2:hello .bas
prog  .bas -> 2:prog  .bas
File exists. Overwrite (Y/N)? Y
2 file(s) copied
Ok
```
- Source: `[d:]name[.ext]` with the same wildcards as DELETE (drive 1 when omitted).
- Destination: `[d:][name[.ext]]`. No drive = the source drive; no name = the same names.
  A `?` (or `*`) in the destination name keeps the source's characters there:
  - `*.bas` → `2:` copies every `.bas` file to drive 2
  - `prog.bas` → `prog2.bas` makes a copy on the same drive
  - `*.bas` → `*.bak` copies them with the extension `.bak`
- If a destination file already exists, COPY asks "File exists. Overwrite (Y/N)?" for that file; N skips it.
- "Move (delete the source)": Y moves the files. Between drives the file is copied and the source deleted; within one drive it is only renamed.
- A file is never copied onto itself ("Cannot copy a file onto itself").
- The attribute (A / B / M, ,P) is kept. COPY stops at the first error (Disk full, Disk write protected, ...).

### REN — `run "ren"`
```
REN for DISK BASIC
Old name ([d:]name, * ?)? *.bas
New name (name, * ?)? *.bak
hello .bas -> hello .bak
prog  .bas -> prog  .bak
2 file(s) renamed
Ok
```
- Old name: `[d:]name[.ext]` with wildcards. New name: `name[.ext]`; a `?` (or `*`) keeps the old character there. A drive in the new name must be the same drive.
- If a file with the new name already exists, the rename fails with "File already exists" and the file keeps its old name. REN stops there.

The tools are machine code loaded at C000h (FORMAT 776 bytes, DCOPY 760 bytes, DELETE 1029 bytes, COPY 1437 bytes, REN 1106 bytes) and return to BASIC when they finish. A large BASIC program in memory may be overwritten, so save it first.

## File format (N88-DISK BASIC compatible)
- Directory entry (16 bytes): name (6), extension (3), attribute, first cluster, reserved (5). First byte 00h = deleted, FFh = end.
- FAT: one byte per cluster (cluster = 8 sectors = 2 KB, 160 clusters). FFh = free, FEh = reserved, C1h-C8h = last cluster (low nibble = sectors used), else the next cluster.
- Attributes: 00h = ASCII, 80h = binary BASIC (FFh + program image), 01h = machine code (start, end+1, data), +10h = ,P.

## Build
`python build.py` (needs `tools/z80asm`: Rust, which uses `../emu/crates/emu-asm`).
Tests: `python tools/mktest.py machines/pc8001mk2.toml mk2n80` → `python tools/emu.py build/mk2n80.json`.

| Source | Contents |
|---|---|
| `src/ipl.asm` | boot sector |
| `src/main.asm` (`main_n.asm`, `main_80.asm`) | main-side resident |
| `src/sub.asm` | sub-side program |
| `src/format.asm`, `src/diskcopy.asm`, `src/delete.asm`, `src/copy.asm`, `src/ren.asm` | tools |
| `src/toolcom.inc`, `src/fname.inc` | tools: shared console / error messages, file name input and wildcards |
| `src/link.inc` | PC-80S31 link routines (shared) |
| `src/common.inc`, `src/rom_nbasic.inc` | constants, ROM entry points |
| `tools/d88disk.py` | D88 image builder / lister |

## Limitations
- ,P only sets the attribute (no encryption or LIST protection).
- File names are case-sensitive.
- The startup "xxxxx Bytes free" is the same value as FRE(0) at the Ok prompt.
- A variable named `a` / `p` / `r` written right after a comma is taken as an option.
- The resident uses 1603 of its 1792 bytes (189 bytes left). The startup code (one sector) is at most 256 bytes.

## History
- 1.0.4: COPY (copy / move, with wildcards and overwrite confirmation) and REN tools.
- 1.0.3: DELETE tool (with wildcards).
- 1.0.2: AUTO.BAS; the startup code moved to a transient sector (new system-track layout).
- 1.0.1: FORMAT and DCOPY tools; version and "Bytes free" in the startup message.
- 1.0.0: first release (LOAD / SAVE / RUN / FILES).
