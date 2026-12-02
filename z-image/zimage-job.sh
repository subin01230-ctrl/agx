#!/bin/bash
# Z-Image-Turbo 작업 실행기: 전원 모드는 바꾸지 않는다(현재 모드 그대로)
# 사용법: zimage-job.sh <이름> <폭> <높이> <스텝> [추가 옵션...]
NAME=$1; W=$2; H=$3; STEPS=$4; shift 4
P="A candid photograph of an elderly fisherman mending a fishing net on a wooden pier at golden hour, weathered hands, natural skin texture, soft warm sunlight, calm sea in the background, shallow depth of field, 50mm lens"
EXTRA="$*" /data/outputs/zimage-run.sh "$NAME" "$W" "$H" "$STEPS" 1.0 "$P" > "/data/outputs/z-image-$NAME.status" 2>&1
echo "JOB_DONE $(date +%T)" >> "/data/outputs/z-image-$NAME.status"
