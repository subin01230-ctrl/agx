#!/bin/bash
# 4K 재시도: 밑그림(1920x1088) 생성 -> 확대 모델로 4배 확대(7680x4352). 전원 모드는 바꾸지 않는다.
ST=/data/outputs/z-image/4kup.status
echo "START $(date +%T) mode=$(sudo -n nvpmodel -q | tail -1)" > "$ST"
echo "BASE $(date +%T)" >> "$ST"
/data/outputs/zimage-job.sh run4_1920_8step_q8 1920 1088 8 --vae-tiling --vae-tile-size 1024x1024 --vae-tile-overlap 0.25
cat /data/outputs/z-image-run4_1920_8step_q8.status >> "$ST"
if [ -s /data/outputs/z-image/run4_1920_8step_q8.png ]; then
  echo "UPSCALE $(date +%T)" >> "$ST"
  /data/outputs/zimage-upscale.sh run5_8k_mosr_x4 /data/outputs/z-image/run4_1920_8step_q8.png --upscale-tile-size 512 >> "$ST" 2>&1
fi
echo "ALL_DONE $(date +%T)" >> "$ST"
