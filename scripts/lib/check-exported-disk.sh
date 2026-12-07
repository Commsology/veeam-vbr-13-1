#!/bin/bash
# usage: chkvhd.sh <vhd|vhdx file>; needs qemu-utils (qemu-nbd)
set -e
command -v qemu-nbd >/dev/null || { apt-get -qq update >/dev/null && apt-get -qq install -y qemu-utils >/dev/null; }
modprobe nbd max_part=8
qemu-img info "$1" | egrep 'file format|virtual size'
qemu-nbd -r -c /dev/nbd0 "$1"; sleep 2
mkdir -p /mnt/y
for p in 1 2 3 4; do
  if mount -o ro /dev/nbd0p$p /mnt/y 2>/dev/null; then
    f=$(find /mnt/y -maxdepth 6 -path '*vbr-marker/root.txt' 2>/dev/null | head -1)
    [ -n "$f" ] && { echo "found $f"; cat "$f"; }
    umount /mnt/y
  fi
done
qemu-nbd -d /dev/nbd0 >/dev/null
