#!/bin/bash
# agx에서 root로 실행(systemd-run): MAXN에서 GPU+CPU 최대 부하 15분 -> 식히기 60초 -> 원래 모드 복구
# 안전장치: 어느 온도 센서든 85°C 넘으면 부하 즉시 중단
set -u
D=/root/soak
mkdir -p "$D"
LOG="$D/tegrastats.log"; FANLOG="$D/fan.log"; ST="$D/status"
SOAK=${SOAK:-900}
BURN=/home/subin/cuda-check/gpu_burn
LIMIT=85000
FANP=$(ls /sys/devices/platform/pwm-fan/hwmon/hwmon*/pwm1 2>/dev/null | head -1)
RPMF=$(ls /sys/devices/platform/*tachometer*/hwmon/hwmon*/rpm 2>/dev/null | head -1)
ORIG=$(nvpmodel -q 2>/dev/null | tail -1)
: > "$LOG"; : > "$FANLOG"
PIDS=""; WD=""; FS=""; TS=""

stop_load() { [ -n "$PIDS" ] && kill $PIDS 2>/dev/null; pkill -x gpu_burn 2>/dev/null; pkill -x yes 2>/dev/null; PIDS=""; }
cleanup() {
  stop_load
  for p in $WD $FS $TS; do kill "$p" 2>/dev/null; done
  pkill -f "tegrastats --interval 1000" 2>/dev/null
  timeout 30 nvpmodel -m "${ORIG:-7}" </dev/null >/dev/null 2>&1
  sleep 2
  echo "DONE $(date +%s) 복구 모드=$(nvpmodel -q 2>/dev/null | tail -1) 코어=$(cat /sys/devices/system/cpu/online) gpu_burn=$(pgrep -c -x gpu_burn) yes=$(pgrep -c -x yes)" >> "$ST"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

phase() { echo "PHASE $1 $(date +%s)" >> "$ST"; echo "$1" > "$D/phase"; }

# 온도 감시
( while true; do
    for z in /sys/class/thermal/thermal_zone*; do
      t=$(cat "$z/temp" 2>/dev/null || echo 0)
      if [ "$t" -gt "$LIMIT" ] 2>/dev/null; then
        echo "ABORT $(date +%s) $(cat $z/type) ${t}" >> "$ST"; pkill -x gpu_burn; pkill -x yes
      fi
    done
    sleep 1
  done ) &
WD=$!
# 팬 기록(5초마다)
( while true; do echo "$(date +%s) pwm=$( [ -n "$FANP" ] && cat "$FANP") rpm=$( [ -n "$RPMF" ] && cat "$RPMF")" >> "$FANLOG"; sleep 5; done ) &
FS=$!

echo "START $(date +%s) 원래모드=$ORIG SOAK=${SOAK}s" > "$ST"
timeout 30 nvpmodel -m 0 </dev/null >/dev/null 2>&1
sleep 3
echo "MAXN 모드=$(nvpmodel -q 2>/dev/null | tail -1) 코어=$(cat /sys/devices/system/cpu/online)" >> "$ST"

# tegrastats 연속 기록(단계 이름을 앞에 붙임)
( tegrastats --interval 1000 | while IFS= read -r l; do echo "$(cat $D/phase 2>/dev/null) $(date +%s) $l"; done >> "$LOG" ) &
TS=$!

phase B; sleep 10
phase S
"$BURN" "$SOAK" > "$D/gpu_burn.out" 2>&1 & PIDS="$!"
for i in 0 1 2 3 4 5 6 7; do yes > /dev/null & PIDS="$PIDS $!"; done
sleep $((SOAK + 3))
SP="$PIDS"; stop_load; wait $SP 2>/dev/null
phase D; sleep 60
phase E
pkill -f "tegrastats --interval 1000" 2>/dev/null
