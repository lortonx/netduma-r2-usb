#!/usr/bin/env python3
"""Dump kallsyms from a raw 32-bit LE MIPS vmlinux built with OpenWrt's
KALLSYMS_UNCOMPRESSED (names stored as <len><type><name>) and
KALLSYMS_BASE_RELATIVE. Prints "addr type name" sorted as in the kernel.

Usage: kallsyms.py <vmlinux.bin>
"""
import struct, sys

d = open(sys.argv[1], 'rb').read()


def ok(o):
    ln = d[o]
    if not 2 <= ln < 128 or o + 1 + ln > len(d):
        return False
    s = d[o + 1:o + 1 + ln]
    return chr(s[0]) in 'TtDdBbRrAaVvWwUuNn' and all(32 < c < 127 for c in s)


anchor = d.find(b'\x0dTstart_kernel')
assert anchor > 0, 'start_kernel not found (compressed kallsyms?)'

start = anchor
while True:
    for ln in range(2, 128):
        p = start - 1 - ln
        if p >= 0 and d[p] == ln and ok(p):
            start = p
            break
    else:
        break

names = []
o = start
while ok(o):
    names.append(d[o + 1:o + 1 + d[o]].decode())
    o += 1 + d[o]
n = len(names)

k = next(p for p in range(start - 4, start - 64, -4) if struct.unpack('<I', d[p:p + 4])[0] == n)
rb = next(p for p in range(k - 4, k - 64, -4) if 0x80000000 <= struct.unpack('<I', d[p:p + 4])[0] < 0x81000000)
base = struct.unpack('<I', d[rb:rb + 4])[0]
offs = struct.unpack('<%di' % n, d[rb - 4 * n:rb])

for s, off in zip(names, offs):
    addr = base + off if off >= 0 else base - 1 - off
    print('%08x %s %s' % (addr, s[0], s[1:]))
