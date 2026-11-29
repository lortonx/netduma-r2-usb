#!/bin/sh
# Run a command inside an Ubuntu 18.04 build chroot (OpenWrt 2019 does not
# build with modern host compilers). The work directory is bind-mounted at the
# same path inside the chroot.
#
#   sudo debootstrap --variant=buildd --arch=amd64 bionic /srv/bionic http://archive.ubuntu.com/ubuntu/
#   ./chroot.sh 'cd openwrt && make defconfig'
#
# Env: CHROOT (default /srv/bionic), BUILD_USER (default $USER), WORKDIR (default $PWD)
R=${CHROOT:-/srv/bionic}
U=${BUILD_USER:-$USER}
W=${WORKDIR:-$PWD}

for m in proc sys dev dev/pts; do
	mountpoint -q "$R/$m" || sudo mount --bind "/$m" "$R/$m"
done
sudo mkdir -p "$R$W"
mountpoint -q "$R$W" || sudo mount --bind "$W" "$R$W"
sudo chroot "$R" id "$U" >/dev/null 2>&1 || sudo chroot "$R" useradd -m -u "$(id -u)" -s /bin/bash "$U"
exec sudo chroot "$R" /bin/su - "$U" -c "cd '$W' && $*"
