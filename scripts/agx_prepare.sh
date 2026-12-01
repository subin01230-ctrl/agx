#!/bin/bash
# 압축 풀기 -> NVIDIA 드라이버를 루트 파일시스템에 적용 -> 굽기 도구 의존 패키지 설치
set -eu
cd /root/agx
if [ ! -d Linux_for_Tegra/bootloader ]; then
  echo "[1/4] BSP 풀기"
  tar xf jetson_linux_r35.6.5_aarch64.tbz2
fi
if [ ! -f Linux_for_Tegra/rootfs/etc/os-release ] && [ ! -L Linux_for_Tegra/rootfs/etc/os-release ]; then
  echo "[2/4] 루트 파일시스템 풀기"
  tar xpf rootfs_r35.6.5_aarch64.tbz2 -C Linux_for_Tegra/rootfs/
fi
cd Linux_for_Tegra
echo "[3/4] 굽기 도구 의존 패키지"
export DEBIAN_FRONTEND=noninteractive
./tools/l4t_flash_prerequisites.sh 2>&1 | tail -5
echo "[4/4] apply_binaries"
./apply_binaries.sh 2>&1 | tail -15
echo "--- 결과"
cat rootfs/etc/nv_tegra_release 2>/dev/null | head -1
grep -E '^(PRETTY_NAME|VERSION_ID)' rootfs/etc/os-release
ls jetson-agx-xavier-devkit.conf
du -sh /root/agx/Linux_for_Tegra | tail -1
echo PREPARE_SCRIPT_END
