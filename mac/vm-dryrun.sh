#!/bin/bash
# 가상 머신 안에서 root로 실행하는 시험: 장치 없이 굽기용 이미지 생성 단계만 돌려 본다(--no-flash).
# 목적: 에뮬레이션 환경에서 NVIDIA 도구가 끝까지 도는지, 얼마나 걸리는지 확인.
# 주의: 보드 정보는 시험용 가정값이다(장치가 없어 읽을 수 없음). 실제 굽기 때는 장치에서 읽은 값으로 전부 다시 만든다.
set -u
cd /root/agx/Linux_for_Tegra
echo "--- 시험 시작: $(date '+%F %T')"
BOARDID=2888 FAB=400 BOARDSKU=0001 BOARDREV=H.0 \
  ./flash.sh --no-flash jetson-agx-xavier-devkit internal > /root/agx/dryrun.log 2>&1
RC=$?
echo "--- 시험 종료: $(date '+%F %T') / 종료 코드 = $RC"
echo "--- 로그 마지막 15줄"
tail -15 /root/agx/dryrun.log
echo "--- 만들어진 이미지"
ls -l bootloader/system.img bootloader/system.img.raw 2>/dev/null | awk '{print $5, $9}'
ls bootloader/signed 2>/dev/null | wc -l | awk '{print "signed 폴더 파일 수: " $1}'
df -h / | tail -1
exit "$RC"
