#!/bin/bash
# Z-Image-Turbo 첫 시험: 전원 모드는 바꾸지 않는다(현재 모드 그대로)
# 사용법: zimage-test.sh <이름> [추가 옵션...]
NAME=$1; shift
P="A candid photograph of an elderly fisherman mending a fishing net on a wooden pier at golden hour, weathered hands, natural skin texture, soft warm sunlight, calm sea in the background, shallow depth of field, 50mm lens"
EXTRA="$*" /data/outputs/zimage-run.sh "$NAME" 1024 1024 8 1.0 "$P" > "/data/outputs/z-image-$NAME.status" 2>&1
echo "TEST_DONE $(date +%T)" >> "/data/outputs/z-image-$NAME.status"
