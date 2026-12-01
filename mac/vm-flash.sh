#!/bin/bash
# 가상 머신 안에서 root로 실행: agx 내장 eMMC에 Jetson Linux 35.6.5 굽기
# NVIDIA 빠른 시작 문서의 명령: sudo ./flash.sh jetson-agx-xavier-devkit internal
set -u
cd /root/agx/Linux_for_Tegra
echo "--- 가상 머신에서 보이는 NVIDIA USB 장치"
if ! lsusb | grep -i '0955:7019'; then
  echo "복구 모드 장치(0955:7019)가 가상 머신에 보이지 않음 - 굽기 중단"
  lsusb
  exit 2
fi
echo "--- 굽기 시작: $(date '+%F %T')"
./flash.sh jetson-agx-xavier-devkit internal 2>&1 | tee /root/agx/flash.log
RC=${PIPESTATUS[0]}
echo "--- 굽기 종료: $(date '+%F %T') / flash.sh 종료 코드 = $RC"
exit "$RC"
