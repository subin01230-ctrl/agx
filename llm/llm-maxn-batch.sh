#!/bin/sh
# MAXN에서 검색·요약 질문 여러 개를 차례로 돌린다. 끝나거나 실패하면 원래 전원 모드로 복구.
# 사용: sh llm-maxn-batch.sh <출력접두어>   (질문 목록은 아래 Q 함수)
cd /data/outputs/llm
P=${1:-run}
ORIG=$(sudo -n nvpmodel -q </dev/null 2>/dev/null | grep -E "^[0-9]+$" | tail -1)
restore() { sudo -n nvpmodel -m "${ORIG:-7}" </dev/null >/dev/null 2>&1; echo "복구 모드=$(sudo -n nvpmodel -q </dev/null 2>/dev/null | head -1) 코어=$(cat /sys/devices/system/cpu/online)"; }
trap restore EXIT
echo "원래 모드=$ORIG"
sudo -n nvpmodel -m 0 </dev/null >/dev/null 2>&1; sleep 3
echo "측정 모드=$(sudo -n nvpmodel -q </dev/null 2>/dev/null | head -1) 코어=$(cat /sys/devices/system/cpu/online)"
python3 agx-search.py "엔비디아 젯슨은 어떤 제품군이고 주로 어디에 쓰이나?" "엔비디아 젯슨" </dev/null > ${P}_jetson.txt 2>&1; tail -1 ${P}_jetson.txt
python3 agx-search.py "클라우드플레어는 어떤 회사이고 어떤 서비스를 제공하나?" "클라우드플레어" </dev/null > ${P}_cloudflare.txt 2>&1; tail -1 ${P}_cloudflare.txt
python3 agx-search.py "도메인 네임 시스템은 어떻게 동작하나?" "도메인 네임 시스템" </dev/null > ${P}_dns.txt 2>&1; tail -1 ${P}_dns.txt
