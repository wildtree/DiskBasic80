#!/usr/bin/env python3
"""N88-DISK BASIC compatible 2D disk images (D88) for the PC-8001 disk LOAD/SAVE system.

usage:
  d88disk.py build OUT.d88 --ipl ipl.bin --res main.bin --sub sub.bin [--add HOSTFILE:NAME.EXT[:type[:addr]]]...
      type: bas (tokenized BASIC, as is), asc (ASCII text), bin (machine language;
            addr = load address, a 4-byte header is added)
  d88disk.py blank OUT.d88                 formatted data disk
  d88disk.py ls IMAGE.d88                  directory
  d88disk.py get IMAGE.d88 NAME.EXT OUT    extract a file (raw sectors, up to the FAT length)

Layout (logical track = cylinder*2 + head, 16 x 256-byte sectors, cluster = 8 sectors):
  track 37 (cyl 18, head 1): directory S1-12, ID S13, FAT S14-16 (3 copies)
  system disk: track 0 S1 IPL, S2-9 N-BASIC image; track 1 S1-8 sub program, S9-16 N80 image
"""
import struct
import sys

TRACKS = 80          # 40 cylinders x 2 heads
SECS = 16
SSIZE = 256
DIRTRK = 37
NCLUST = 160

ATTR_BIN, ATTR_PROT, ATTR_BAS, ATTR_ASC = 0x01, 0x10, 0x80, 0x00


class Disk:
    def __init__(self, fill=0xFF):
        self.t = [[bytearray([fill]) * SSIZE for _ in range(SECS)] for _ in range(TRACKS)]
        self.name = b""
        self.wp = 0

    # ----- raw access (sector 1-based)
    def rd(self, trk, sec):
        return self.t[trk][sec - 1]

    def wr(self, trk, sec, data):
        data = bytes(data)
        assert len(data) <= SSIZE
        self.t[trk][sec - 1][:] = data + bytes(SSIZE - len(data))

    def write_run(self, trk, sec, data):
        """write data into consecutive sectors of one track"""
        n = (len(data) + SSIZE - 1) // SSIZE
        assert sec - 1 + n <= SECS, "does not fit in the track"
        for i in range(n):
            self.wr(trk, sec + i, data[i * SSIZE:(i + 1) * SSIZE])

    # ----- file system
    def format(self, reserved=()):
        for s in range(1, 13):
            self.wr(DIRTRK, s, b"\xFF" * SSIZE)
        self.wr(DIRTRK, 13, bytes(SSIZE))              # ID sector
        fat = bytearray(b"\xFF" * SSIZE)
        for c in (DIRTRK * 2, DIRTRK * 2 + 1) + tuple(reserved):
            fat[c] = 0xFE
        for c in range(NCLUST, SSIZE):
            fat[c] = 0xFF
        self.set_fat(fat)

    def fat(self):
        return bytearray(self.rd(DIRTRK, 14))

    def set_fat(self, fat):
        for s in (14, 15, 16):
            self.wr(DIRTRK, s, fat)

    def entries(self):
        for s in range(1, 13):
            sec = self.rd(DIRTRK, s)
            for i in range(16):
                e = sec[i * 16:(i + 1) * 16]
                if e[0] == 0xFF:
                    return
                yield s, i, bytes(e)

    @staticmethod
    def norm(name):
        if "." in name:
            n, x = name.split(".", 1)
        else:
            n, x = name, ""
        n, x = n.encode("ascii"), x.encode("ascii")
        if not n or len(n) > 6 or len(x) > 3:
            raise ValueError("bad file name: " + name)
        return n.ljust(6) + x.ljust(3)

    def alloc(self, fat):
        order = list(range(DIRTRK * 2 + 2, NCLUST)) + list(range(0, DIRTRK * 2))
        for c in order:
            if fat[c] == 0xFF:
                return c
        raise RuntimeError("disk full")

    def add(self, name, data, attr):
        key = self.norm(name)
        fat = self.fat()
        slot = None
        for s in range(1, 13):
            sec = self.rd(DIRTRK, s)
            for i in range(16):
                b0 = sec[i * 16]
                if sec[i * 16:i * 16 + 9] == key and b0 not in (0, 0xFF):
                    raise RuntimeError("file exists: " + name)
                if slot is None and b0 in (0, 0xFF):
                    slot = (s, i)
        if slot is None:
            raise RuntimeError("directory full")
        pad = 0x1A if attr & (ATTR_BIN | ATTR_BAS) == 0 else 0x00
        if not data:
            data = bytes([pad])
        first = prev = None
        for off in range(0, len(data), 8 * SSIZE):
            chunk = data[off:off + 8 * SSIZE]
            c = self.alloc(fat)
            nsec = (len(chunk) + SSIZE - 1) // SSIZE
            chunk = chunk + bytes([pad]) * (nsec * SSIZE - len(chunk))
            fat[c] = 0xC0 + nsec
            self.write_run(c >> 1, (c & 1) * 8 + 1, chunk)
            if prev is None:
                first = c
            else:
                fat[prev] = c
            prev = c
        self.set_fat(fat)
        s, i = slot
        sec = self.rd(DIRTRK, s)
        sec[i * 16:(i + 1) * 16] = key + bytes([attr, first]) + bytes(5)

    def read_file(self, e):
        fat = self.fat()
        c = e[10]
        out = bytearray()
        for _ in range(NCLUST):
            v = fat[c]
            n = v & 0x0F if v >= 0xC0 else 8
            for k in range(n):
                out += self.rd(c >> 1, (c & 1) * 8 + 1 + k)
            if v >= 0xC0:
                break
            c = v
        return bytes(out)

    # ----- D88
    def save(self, path):
        hdr = bytearray(0x2B0)
        hdr[0:17] = self.name[:16].ljust(17, b"\0")
        hdr[0x1A] = self.wp
        hdr[0x1B] = 0x00                                # 2D
        body = bytearray()
        offs = []
        for trk in range(TRACKS):
            offs.append(0x2B0 + len(body))
            c, h = trk >> 1, trk & 1
            for s in range(SECS):
                body += struct.pack("<BBBBHBBB5xH", c, h, s + 1, 1, SECS, 0x00, 0, 0, SSIZE)
                body += self.t[trk][s]
        for i, o in enumerate(offs):
            struct.pack_into("<I", hdr, 0x20 + 4 * i, o)
        struct.pack_into("<I", hdr, 0x1C, 0x2B0 + len(body))
        with open(path, "wb") as f:
            f.write(hdr + body)

    @classmethod
    def load(cls, path):
        d = cls()
        raw = open(path, "rb").read()
        for i in range(TRACKS):
            o = struct.unpack_from("<I", raw, 0x20 + 4 * i)[0]
            if o == 0:
                continue
            n = struct.unpack_from("<H", raw, o + 4)[0]
            for _ in range(n):
                c, h, r, nn, _, _, _, _, size = struct.unpack_from("<BBBBHBBB5xH", raw, o)
                trk = c * 2 + h
                if 1 <= r <= SECS and size == SSIZE and trk < TRACKS:
                    d.t[trk][r - 1][:] = raw[o + 16:o + 16 + SSIZE]
                o += 16 + size
        return d


def attr_str(a):
    if a & ATTR_BIN:
        t = "bin"
    elif a & ATTR_BAS:
        t = "bas"
    else:
        t = "asc"
    return t + ("+P" if a & ATTR_PROT else "")


def main(argv):
    if len(argv) < 3:
        print(__doc__)
        return 2
    cmd, path = argv[1], argv[2]
    if cmd in ("build", "blank"):
        d = Disk()
        args = argv[3:]
        opts, adds = {}, []
        i = 0
        while i < len(args):
            if args[i] == "--add":
                adds.append(args[i + 1])
            else:
                opts[args[i].lstrip("-")] = args[i + 1]
            i += 2
        if cmd == "build":
            d.name = b"DISKBASIC"
            d.format(reserved=(0, 1, 2, 3))
            ipl = open(opts["ipl"], "rb").read()
            assert len(ipl) <= SSIZE
            d.wr(0, 1, ipl)
            d.write_run(0, 2, open(opts["res"], "rb").read())
            if "res80" in opts:
                d.write_run(1, 9, open(opts["res80"], "rb").read())
            sub = open(opts["sub"], "rb").read()
            assert len(sub) <= 8 * SSIZE, "sub program larger than 8 sectors"
            d.write_run(1, 1, sub)
        else:
            d.format()
        for a in adds:
            parts = a.split(":")
            host, name = parts[0], parts[1]
            if len(parts) > 2 and len(host) == 1:      # Windows drive letter
                host, name, parts = parts[0] + ":" + parts[1], parts[2], [None] + parts[2:]
            typ = parts[2] if len(parts) > 2 else "asc"
            data = open(host, "rb").read()
            if typ == "bin":
                addr = int(parts[3], 16)
                data = struct.pack("<HH", addr, addr + len(data)) + data
                d.add(name, data, ATTR_BIN)
            elif typ == "bas":
                d.add(name, data, ATTR_BAS)
            else:
                data = data.replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")
                if not data.endswith(b"\x1a"):
                    data += b"\x1a"
                d.add(name, data, ATTR_ASC)
        d.save(path)
        return 0
    d = Disk.load(path)
    if cmd == "ls":
        fat = d.fat()
        for s, i, e in d.entries():
            if e[0] == 0:
                continue
            nm = e[0:6].decode("latin1") + "." + e[6:9].decode("latin1")
            print(f"{nm}  {attr_str(e[9]):6s} attr={e[9]:02X} cluster={e[10]}")
        print(sum(1 for c in range(NCLUST) if fat[c] == 0xFF), "clusters free")
        return 0
    if cmd == "get":
        key = Disk.norm(argv[3])
        for s, i, e in d.entries():
            if e[0] != 0 and e[0:9] == key:
                open(argv[4], "wb").write(d.read_file(e))
                return 0
        print("not found")
        return 1
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
