#!/bin/bash
# Z-Image-Turbo 실행에 필요한 파일 3개 내려받기 (맥북 경유 터널 127.0.0.1:1080)
# 본체 Q8_0: leejet/Z-Image-Turbo-GGUF, 텍스트 인코더 Q4_K_M: unsloth/Qwen3-4B-Instruct-2507-GGUF, VAE: Comfy-Org/Z-Image-Turbo
cd /data/models/z-image || exit 1
H=https://huggingface.co
for u in \
  "$H/Comfy-Org/Z-Image-Turbo/resolve/main/split_files/vae/ae.safetensors" \
  "$H/unsloth/Qwen3-4B-Instruct-2507-GGUF/resolve/main/Qwen3-4B-Instruct-2507-Q4_K_M.gguf" \
  "$H/leejet/Z-Image-Turbo-GGUF/resolve/main/z_image_turbo-Q8_0.gguf"; do
  n=$(basename "$u")
  echo "START $n $(date +%T)"
  curl -sS -L --fail --retry 5 --retry-delay 5 -C - --socks5-hostname 127.0.0.1:1080 -o "$n" "$u"
  echo "END $n rc=$? size=$(stat -c %s "$n" 2>/dev/null) $(date +%T)"
done
echo ALL_DONE
