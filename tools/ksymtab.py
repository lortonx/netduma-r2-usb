#!/usr/bin/env python3
import struct, sys

LOAD = 0x80001000
d = open(sys.argv[1], 'rb').read()
end = LOAD + len(d)


def cstr(va):
    o = va - LOAD
    return d[o:d.index(b'\0', o)].decode(errors='replace')


def valid_name(va):
    if not LOAD <= va < end:
        return False
    o = va - LOAD
    s = d[o:o + 64]
    n = s.find(b'\0')
    return n > 0 and all(32 < c < 127 for c in s[:n])


anchor = d.index(b'\0register_netdev\0') + 1 + LOAD
ref = d.find(struct.pack('<I', anchor))
assert ref >= 0 and ref % 4 == 0, 'anchor ref not found'
ent = ref - 4


def walk(start, step):
    o = start
    while 0 <= o < len(d) - 8:
        val, name = struct.unpack('<II', d[o:o + 8])
        if not (valid_name(name) and val != 0xffffffff):
            break
        o += step
    return o


lo = walk(ent, -8) + 8
hi = walk(ent, 8)
syms = []
for o in range(lo, hi, 8):
    syms.append(cstr(struct.unpack('<I', d[o + 4:o + 8])[0]))
# __ksymtab_gpl follows directly after __ksymtab
hi2 = walk(hi, 8)
gpl = [cstr(struct.unpack('<I', d[o + 4:o + 8])[0]) for o in range(hi, hi2, 8)]
for s in syms + gpl:
    print(s)
print('ksymtab %d, gpl-guess %d' % (len(syms), len(gpl)), file=sys.stderr)
