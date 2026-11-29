#!/usr/bin/env python3
"""Compare per-function instruction (mnemonic) sequences between the stock and
a rebuilt kernel, for functions whose name matches a regex.

Usage: cmp_funcs.py <regex> <stock-vmlinux.bin> <stock-addr.map> <openwrt-dir>
  stock-addr.map: output of kallsyms.py --addr on the stock raw vmlinux
"""
import re, subprocess, sys

pat = re.compile(sys.argv[1])
stock_bin, stock_map, O = sys.argv[2:5]
OD = O + '/staging_dir/toolchain-mipsel_24kc_gcc-8.3.0_musl/bin/mipsel-openwrt-linux-objdump'
KD = O + '/build_dir/target-mipsel_24kc_musl/linux-ramips_mt7621'


def load_map(path):
    syms = []
    for line in open(path):
        p = line.split()
        if len(p) >= 3:
            syms.append((int(p[0][-8:], 16), p[1], p[2]))
    syms.sort()
    out = {}
    for (a, t, n), nxt in zip(syms, syms[1:]):
        if t in 'Tt' and nxt[0] > a:
            out.setdefault(n, (a, nxt[0]))
    return out


def mnems(binf, a, b):
    r = subprocess.run([OD, '-D', '-b', 'binary', '-m', 'mips:isa32r2', '-EL',
                        '--adjust-vma=0x80001000', '--start-address=%#x' % a,
                        '--stop-address=%#x' % b, binf], capture_output=True, text=True).stdout
    return [l.split('\t')[2].split()[0] for l in r.splitlines() if l.count('\t') >= 2]


stock = load_map(stock_map)
new = load_map(KD + '/linux-4.14.156/System.map')
same, bad = 0, []
for n in sorted(set(stock) & set(new)):
    if not pat.search(n):
        continue
    ms, mn = mnems(stock_bin, *stock[n]), mnems(KD + '/vmlinux', *new[n])
    if ms == mn:
        same += 1
    else:
        bad.append('%s (%d vs %d insns)' % (n, len(ms), len(mn)))
print('same=%d diff=%d stock-only=%d' % (same, len(bad), sum(1 for n in set(stock) - set(new) if pat.search(n))))
for b in bad[:40]:
    print('  DIFF', b)
