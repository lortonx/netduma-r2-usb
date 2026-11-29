#!/bin/sh
# Full rebuild of the R2 USB kernel. Run from the repo root on a Linux host
# with sudo (WSL2 works). Takes ~1 h on 4 cores.
set -e
REPO=$(cd "$(dirname "$0")/.." && pwd)
WORK=${WORK:-$REPO/work}
mkdir -p "$WORK"
cd "$WORK"

[ -d /srv/bionic ] || sudo debootstrap --variant=buildd --arch=amd64 bionic /srv/bionic http://archive.ubuntu.com/ubuntu/
sudo chroot /srv/bionic sh -c 'grep -q universe /etc/apt/sources.list || echo "deb http://archive.ubuntu.com/ubuntu bionic main universe" > /etc/apt/sources.list; apt-get update -q && DEBIAN_FRONTEND=noninteractive apt-get install -y -q build-essential libncurses5-dev gawk git subversion libssl-dev gettext zlib1g-dev swig unzip time rsync python python3 wget file bc flex bison xsltproc'
sudo cp /etc/resolv.conf /srv/bionic/etc/resolv.conf

# Last upstream commit with kernel 4.14.156 (stock R2 runs 4.14.156).
[ -d openwrt ] || git clone https://github.com/openwrt/openwrt.git
git -C openwrt checkout -q a9b9592196
git -C openwrt apply "$REPO/kernel/r2-usb-kernel.patch" 2>/dev/null || echo "patch already applied?"
cp "$REPO/kernel/openwrt.config" openwrt/.config

C="$REPO/kernel/chroot.sh"
WORKDIR=$WORK $C 'cd openwrt && make defconfig && make -j$(nproc) download && make -j$(nproc) tools/install toolchain/install && make -j$(nproc) target/linux/compile'
# target/linux/install fails at the initramfs step (no rootfs) after vmlinux is built; that is expected.
WORKDIR=$WORK $C 'cd openwrt && make -j1 target/linux/install' || true

dtc -I dts -O dtb -o "$WORK/r2.dtb" "$REPO/dts/netduma-r2.dts"
"$REPO/kernel/pack.sh" "$WORK/openwrt" "$WORK/r2.dtb" "$WORK/out"
