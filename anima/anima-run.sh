#!/bin/bash
# agx에서 실행: sd-cli로 Anima 이미지 한 장 생성 + tegrastats 기록
# 사용법: [EXTRA="--type f16"] anima-run.sh <이름> <폭> <높이> <스텝> <cfg> "<프롬프트>" ["<부정 프롬프트>"]
set -u
NAME=$1; W=$2; H=$3; STEPS=$4; CFG=$5; PROMPT=$6; NEG=${7:-}
SD=/data/src/stable-diffusion.cpp/build/bin/sd-cli
M=/data/models/anima
OUT=/data/outputs/anima
mkdir -p "$OUT"
sudo -n tegrastats --interval 1000 > "$OUT/$NAME.tegrastats.log" 2>/dev/null &
TS=$!
sleep 2
echo "mode=$(sudo -n nvpmodel -q 2>/dev/null | grep -E '^[0-9]+$') start=$(date '+%F %T')" > "$OUT/$NAME.meta.txt"
ARGS=(--diffusion-model "$M/anima-base-v1.0.safetensors" --vae "$M/qwen_image_vae.safetensors" --llm "$M/qwen_3_06b_base.safetensors"
      -p "$PROMPT" --cfg-scale "$CFG" --sampling-method euler --steps "$STEPS" -W "$W" -H "$H" --seed 42 -o "$OUT/$NAME.png" -v)
[ -n "$NEG" ] && ARGS+=(-n "$NEG")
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
