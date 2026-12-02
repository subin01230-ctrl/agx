#!/bin/bash
# agx에서 실행: sd-cli로 Z-Image-Turbo 이미지 한 장 생성 + tegrastats 기록
# 사용법: [EXTRA="--type f16"] zimage-run.sh <이름> <폭> <높이> <스텝> <cfg> "<프롬프트>"
set -u
NAME=$1; W=$2; H=$3; STEPS=$4; CFG=$5; PROMPT=$6
SD=/data/src/stable-diffusion.cpp/build/bin/sd-cli
M=/data/models/z-image
OUT=/data/outputs/z-image
mkdir -p "$OUT"
sudo -n tegrastats --interval 1000 > "$OUT/$NAME.tegrastats.log" 2>/dev/null &
TS=$!
sleep 2
echo "mode=$(sudo -n nvpmodel -q 2>/dev/null | grep -E '^[0-9]+$') start=$(date '+%F %T')" > "$OUT/$NAME.meta.txt"
ARGS=(--diffusion-model "$M/z_image_turbo-Q8_0.gguf" --vae "$M/ae.safetensors" --llm "$M/Qwen3-4B-Instruct-2507-Q4_K_M.gguf"
      -p "$PROMPT" --cfg-scale "$CFG" --steps "$STEPS" -W "$W" -H "$H" --seed 42 -o "$OUT/$NAME.png" -v)
# 추가 옵션은 환경변수 EXTRA 로 (예: EXTRA="--type f16")
[ -n "${EXTRA:-}" ] && ARGS+=($EXTRA)
TIMEFORMAT="WALL_SECONDS=%R USER=%U SYS=%S"
{ time "$SD" "${ARGS[@]}" ; } > "$OUT/$NAME.log" 2>&1
RC=$?
echo "rc=$RC end=$(date '+%F %T')" >> "$OUT/$NAME.meta.txt"
sleep 2
sudo -n pkill -f "tegrastats --interval 1000" 2>/dev/null
kill $TS 2>/dev/null
echo "RC=$RC"
ls -la "$OUT/$NAME.png" 2>&1
