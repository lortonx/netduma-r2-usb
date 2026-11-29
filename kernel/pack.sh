#!/bin/sh
# Netduma R2 kernel uImage: raw vmlinux + R2 DTB (appended) -> lzma -> uImage,
# with the same lzma parameters and load/entry address as the stock image.
#
# Usage: pack.sh <openwrt-dir> <r2.dtb> <out-dir>
#   dtc -I dts -O dtb -o r2.dtb ../dts/netduma-r2.dts
set -e
O=${1:?openwrt dir}
DTB=${2:?r2 dtb}
OUT=${3:?out dir}
KD=$O/build_dir/target-mipsel_24kc_musl/linux-ramips_mt7621
LZMA=$O/staging_dir/host/bin/lzma
MKIMAGE=$O/staging_dir/host/bin/mkimage
mkdir -p "$OUT"

cp "$KD/vmlinux" "$OUT/vmlinux.bin"
cat "$DTB" >> "$OUT/vmlinux.bin"
"$LZMA" e "$OUT/vmlinux.bin" -lc1 -lp2 -pb2 -d21 "$OUT/vmlinux.bin.lzma"
"$MKIMAGE" -A mips -O linux -T kernel -C lzma -a 0x80001000 -e 0x80001000 \
	-n 'MIPS OpenWrt Linux-4.14.156' -d "$OUT/vmlinux.bin.lzma" "$OUT/r2-usb-uImage.bin"
cp "$OUT/r2-usb-uImage.bin" "$OUT/r2-usb-kernel-4M.bin"
truncate -s 4194304 "$OUT/r2-usb-kernel-4M.bin"
(cd "$OUT" && sha256sum r2-usb-uImage.bin r2-usb-kernel-4M.bin)
