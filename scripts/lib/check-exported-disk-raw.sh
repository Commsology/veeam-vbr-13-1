#!/bin/bash
# usage: chkexp.sh <flat-image> <partition-number-guess-list>
cd "$(dirname "$1")" || exit 1
L=$(losetup -fP --show -r "$1")
lsblk -no NAME,SIZE,FSTYPE "$L"
mkdir -p /mnt/x
for p in 1 2 3 4; do
  if mount -o ro "${L}p$p" /mnt/x 2>/dev/null; then
    f=$(find /mnt/x -maxdepth 6 -path '*vbr-marker/root.txt' 2>/dev/null | head -1)
    [ -n "$f" ] && { echo "found $f"; cat "$f"; }
    umount /mnt/x
  fi
done
losetup -d "$L"
