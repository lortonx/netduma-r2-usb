#!/bin/sh
# Compare disassembly of stock .ko modules with freshly built ones
# (labels/relocations stripped). SAME means struct layouts match.
#
# Usage: cmp_modules.sh <stock-rootfs> <openwrt-dir>
STOCK=${1:?stock rootfs (unsquashed)}
O=${2:?openwrt dir}
K=$O/build_dir/target-mipsel_24kc_musl/linux-ramips_mt7621
OD=$O/staging_dir/toolchain-mipsel_24kc_gcc-8.3.0_musl/bin/mipsel-openwrt-linux-objdump

dis() {
	$OD -d --no-show-raw-insn "$1" | sed -E '1,/^Disassembly/d; s/^ *[0-9a-f]+:\s*//; s/<[^>]*>//g' |
		grep -v '^$' | grep -vE '^[0-9a-f]+ :$'
}

for f in "$STOCK"/lib/modules/4.14.156/*.ko; do
	n=$(basename "$f")
	new=$(find "$K" -name "$n" -not -path '*/ipkg-*' | head -1)
	[ -z "$new" ] && { echo "MISSING $n"; continue; }
	if [ "$(dis "$f" | md5sum)" = "$(dis "$new" | md5sum)" ]; then
		echo "SAME $n"
	else
		echo "DIFF $n $(dis "$f" > /tmp/a.$$; dis "$new" | diff /tmp/a.$$ - | grep -c '^[<>]')"
	fi
done
rm -f /tmp/a.$$
