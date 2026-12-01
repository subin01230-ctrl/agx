#!/bin/bash
# 가상 머신 안에서 root로 한 번 실행: 필요한 패키지 설치 + 준비된 굽기 폴더 받아서 풀기
# 굽기 폴더 묶음은 맥북이 127.0.0.1:8099 로 잠시 내주고, 가상 머신에서는 10.0.2.2 로 보인다.
set -eu
export DEBIAN_FRONTEND=noninteractive
echo "[1/4] 패키지 설치: $(date '+%T')"
apt-get update -qq
apt-get install -y -qq zstd usbutils curl >/dev/null
mkdir -p /root/agx
cd /root/agx
if [ ! -d Linux_for_Tegra/bootloader ]; then
  echo "[2/4] 굽기 폴더 받아서 풀기: $(date '+%T')"
  curl -fsS http://10.0.2.2:8099/Linux_for_Tegra_r35.6.5_prepared.tar.zst \
    | zstd -d -q \
    | tar --numeric-owner --xattrs --xattrs-include='*' --acls -xpf -
fi
cd Linux_for_Tegra
echo "[3/4] 굽기 도구 의존 패키지: $(date '+%T')"
./tools/l4t_flash_prerequisites.sh >/root/agx/prerequisites.log 2>&1 || { tail -5 /root/agx/prerequisites.log; exit 1; }
echo "[4/4] 확인: $(date '+%T')"
head -1 rootfs/etc/nv_tegra_release
grep -E '^PRETTY_NAME' rootfs/etc/os-release
awk -F: '$3==1000 {print "account=" $1}' rootfs/etc/passwd
echo "hostname=$(cat rootfs/etc/hostname)"
stat -c '%U:%G %a %n' rootfs/etc/shadow rootfs/usr/bin/sudo
du -sh /root/agx/Linux_for_Tegra | tail -1
df -h / | tail -1
echo PROVISION_END
