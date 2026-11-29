#!/usr/bin/env python3
import struct, sys, os

PEB = 128 * 1024
src, outdir = sys.argv[1], sys.argv[2]
os.makedirs(outdir, exist_ok=True)
d = open(src, 'rb').read()

vols = {}
names = {}
for off in range(0, len(d) - PEB + 1, PEB):
    peb = d[off:off + PEB]
    if peb[:4] != b'UBI#':
        continue
    vid_off, data_off = struct.unpack('>II', peb[16:24])
    vh = peb[vid_off:vid_off + 64]
    if vh[:4] != b'UBI!':
        continue
    vol_id, lnum = struct.unpack('>II', vh[8:16])
    data_size = struct.unpack('>I', vh[20:24])[0]
    sqnum = struct.unpack('>Q', vh[40:48])[0]
    leb = peb[data_off:]
    if vol_id == 0x7fffefff:
        if lnum == 0:
            for i in range(128):
                rec = leb[i * 172:(i + 1) * 172]
                nlen = struct.unpack('>H', rec[14:16])[0]
                if nlen:
                    names[i] = rec[16:16 + nlen].decode(errors='replace')
        continue
    prev = vols.setdefault(vol_id, {}).get(lnum)
    if prev is None or prev[0] < sqnum:
        vols[vol_id][lnum] = (sqnum, leb)

for vid, lebs in sorted(vols.items()):
    name = names.get(vid, 'vol%d' % vid)
    path = os.path.join(outdir, '%d_%s.bin' % (vid, name))
    with open(path, 'wb') as f:
        for ln in range(max(lebs) + 1):
            f.write(lebs[ln][1] if ln in lebs else b'\xff' * (PEB - 4096))
    print(vid, name, len(lebs), 'LEBs ->', path)
