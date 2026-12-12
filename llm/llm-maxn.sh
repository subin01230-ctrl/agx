#!/bin/sh
# MAXN 전원 모드에서 검색·요약 1건을 돌리며 tegrastats 기록. 끝나면 원래 모드로 복구.
cd /data/outputs/llm
ORIG=$(sudo -n nvpmodel -q </dev/null 2>/dev/null | grep -E "^[0-9]+$" | tail -1)
restore() { sudo -n tegrastats --stop </dev/null 2>/dev/null; sudo -n nvpmodel -m "${ORIG:-7}" </dev/null >/dev/null 2>&1; echo "복구 모드=$(sudo -n nvpmodel -q </dev/null 2>/dev/null | head -1) 코어=$(cat /sys/devices/system/cpu/online)"; }
trap restore EXIT
echo "원래 모드=$ORIG"
sudo -n nvpmodel -m 0 </dev/null >/dev/null 2>&1; sleep 3
echo "측정 모드=$(nvpmodel -q | head -1) 코어=$(cat /sys/devices/system/cpu/online)"
rm -f run4.tegrastats.log
sudo -n tegrastats --interval 1000 --logfile /data/outputs/llm/run4.tegrastats.log --start </dev/null
echo "IDLE $(date +%s)"; sleep 8; echo "RUN $(date +%s)"
python3 agx-search.py "도메인 네임 시스템은 어떻게 동작하나?" "도메인 네임 시스템" </dev/null > run4.txt 2>&1
echo "END $(date +%s)"; sleep 5
tail -1 run4.txt
