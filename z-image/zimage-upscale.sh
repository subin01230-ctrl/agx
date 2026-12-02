#!/bin/bash
# agx에서 실행: sd-cli 확대 모드로 이미지 한 장을 4배 확대 + tegrastats 기록
# 사용법: zimage-upscale.sh <이름> <입력 PNG> [추가 옵션...]
set -u
NAME=$1; IN=$2; shift 2
SD=/data/src/stable-diffusion.cpp/build/bin/sd-cli
UP=/data/models/upscalers/4xNomos2_hq_mosr.pth
OUT=/data/outputs/z-image
mkdir -p "$OUT"
sudo -n tegrastats --interval 1000 > "$OUT/$NAME.tegrastats.log" 2>/dev/null &
TS=$!
sleep 2
echo "mode=$(sudo -n nvpmodel -q 2>/dev/null | grep -E '^[0-9]+$') start=$(date '+%F %T')" > "$OUT/$NAME.meta.txt"
TIMEFORMAT="WALL_SECONDS=%R USER=%U SYS=%S"
{ time "$SD" -M upscale --upscale-model "$UP" -i "$IN" -o "$OUT/$NAME.png" -v "$@" ; } > "$OUT/$NAME.log" 2>&1
RC=$?
echo "rc=$RC end=$(date '+%F %T')" >> "$OUT/$NAME.meta.txt"
sleep 2
sudo -n pkill -f "tegrastats --interval 1000" 2>/dev/null
kill $TS 2>/dev/null
echo "RC=$RC"
ls -la "$OUT/$NAME.png" 2>&1
