#!/bin/bash
# agx에서 root로 실행(systemd-run): MAXN으로 바꿔 Anima 2회 생성 -> 원래 전원 모드로 복구
# 안전장치: 어느 온도 센서든 85°C 넘으면 sd-cli 중단
set -u
ST=/data/outputs/anima/maxn.status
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

run() { sudo -u subin env EXTRA="--type f16" /data/outputs/anima-run.sh "$@" >> "$ST" 2>&1; }

echo "RUN4 $(date +%s)" >> "$ST"
run run4_512_20step_f16_maxn 512 512 20 6.0 "a lovely cat holding a sign says 'anima.cpp'"
echo "RUN5 $(date +%s)" >> "$ST"
run run5_1024_30step_f16_maxn 1024 1024 30 4.5 "masterpiece, best quality, scenery, no humans, mountain lake at sunrise, cherry blossoms, reflection on water, soft lighting, detailed background" "worst quality, low quality, blurry, jpeg artifacts"
echo "RUNS_END $(date +%s)" >> "$ST"
