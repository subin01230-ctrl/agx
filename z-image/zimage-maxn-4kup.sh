#!/bin/bash
# agx에서 root로 실행(systemd-run): MAXN으로 바꿔 "밑그림(1920x1088) 생성 -> 확대 모델 4배 확대"를 돌리고 원래 전원 모드로 복구
# 안전장치: 어느 온도 센서든 85°C 넘으면 sd-cli 중단
set -u
ST=/data/outputs/z-image/maxn2.status
LIMIT=85000
ORIG=$(nvpmodel -q 2>/dev/null | tail -1)
WD=""

cleanup() {
  pkill -x sd-cli 2>/dev/null
  pkill -f "tegrastats --interval 1000" 2>/dev/null
  [ -n "$WD" ] && kill "$WD" 2>/dev/null
  timeout 30 nvpmodel -m "${ORIG:-7}" </dev/null >/dev/null 2>&1
  sleep 2
  echo "DONE $(date +%s) 복구 모드=$(nvpmodel -q 2>/dev/null | tail -1) 코어=$(cat /sys/devices/system/cpu/online) sd-cli=$(pgrep -c -x sd-cli)" >> "$ST"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

mkdir -p /data/outputs/z-image
echo "START $(date +%s) 원래모드=$ORIG" > "$ST"
chown subin:subin "$ST"

( while true; do
    for z in /sys/class/thermal/thermal_zone*; do
      t=$(cat "$z/temp" 2>/dev/null || echo 0)
      if [ "$t" -gt "$LIMIT" ] 2>/dev/null; then
        echo "ABORT $(date +%s) $(cat $z/type) ${t}" >> "$ST"; pkill -x sd-cli
      fi
    done
    sleep 1
  done ) &
WD=$!

timeout 30 nvpmodel -m 0 </dev/null >/dev/null 2>&1
sleep 3
echo "MAXN 모드=$(nvpmodel -q 2>/dev/null | tail -1) 코어=$(cat /sys/devices/system/cpu/online) GPU최대=$(cat /sys/devices/gpu.0/devfreq/17000000.gv11b/max_freq)" >> "$ST"

echo "RUN6 $(date +%s)" >> "$ST"
sudo -u subin /data/outputs/zimage-job.sh run6_1920_8step_q8_maxn 1920 1088 8 --vae-tiling --vae-tile-size 1024x1024 --vae-tile-overlap 0.25 >> "$ST" 2>&1
cat /data/outputs/z-image-run6_1920_8step_q8_maxn.status >> "$ST" 2>/dev/null
if [ -s /data/outputs/z-image/run6_1920_8step_q8_maxn.png ]; then
  echo "RUN7 $(date +%s)" >> "$ST"
  sudo -u subin /data/outputs/zimage-upscale.sh run7_8k_mosr_x4_maxn /data/outputs/z-image/run6_1920_8step_q8_maxn.png --upscale-tile-size 512 >> "$ST" 2>&1
fi
echo "RUNS_END $(date +%s)" >> "$ST"
