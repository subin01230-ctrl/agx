#!/bin/bash
# AGX Xavier용 Jetson Linux 35.6.5 파일 2개 내려받기
set -u
mkdir -p /root/agx
cd /root/agx
BASE=https://developer.nvidia.com/downloads/embedded/l4t/r35_release_v6.5/release
rm -f jetson_linux_r35.6.5_aarch64.tbz2 rootfs_r35.6.5_aarch64.tbz2
wget -nv -O jetson_linux_r35.6.5_aarch64.tbz2 "$BASE/jetson_linux_r35.6.5_aarch64.tbz2" &
P1=$!
wget -nv -O rootfs_r35.6.5_aarch64.tbz2 "$BASE/tegra_linux_sample-root-filesystem_r35.6.5_aarch64.tbz2" &
P2=$!
wait $P1; R1=$?
wait $P2; R2=$?
echo "wget exit: bsp=$R1 rootfs=$R2"
stat -c '%s %n' *.tbz2
echo "expected: 800885881 (bsp) / 1487724624 (rootfs)"
lbzip2 -t jetson_linux_r35.6.5_aarch64.tbz2 && echo BSP_ARCHIVE_OK
lbzip2 -t rootfs_r35.6.5_aarch64.tbz2 && echo ROOTFS_ARCHIVE_OK
sha256sum *.tbz2
echo DOWNLOAD_SCRIPT_END
