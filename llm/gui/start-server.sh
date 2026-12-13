set -eu
if ! command -v agx_apply_idle_patch >/dev/null; then
    script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
    . "$script_dir/../idle-exit.sh"
fi
cd /data/outputs/llm
src=/data/src/llama.cpp
server="$src/build/bin/llama-server"
model=/data/models/qwen3/Qwen3-14B-Q4_K_M.gguf
healthy() { curl -fsS --max-time 2 http://127.0.0.1:8080/health >/dev/null 2>&1; }
supports_idle_exit() { "$server" --help 2>/dev/null | grep -F 'AGX_EXIT_ON_IDLE=1' >/dev/null; }

# Serialize preparation as well as startup if two clients click at once.
exec 9>.gui-start.lock
flock 9
healthy && exit 0
if ! ss -ltnH 'sport = :8080' | grep -q .; then
    test -x "$server" || { echo "llama-server 실행 파일을 찾을 수 없습니다." >&2; exit 1; }
    test -r "$model" || { echo "Qwen3 모델 파일을 읽을 수 없습니다." >&2; exit 1; }
    if [ -f .gui-idle-build-pending ] || ! supports_idle_exit; then
        echo "AGX에서 5분 유휴 종료 기능을 준비하는 중…"
        # A disconnected first-time build may have updated --help before linking the server.
        touch .gui-idle-build-pending
        agx_apply_idle_patch
        export PATH=/data/tools/cmake/bin:/usr/local/cuda/bin:$PATH
        cmake --build "$src/build" -j2 --target llama-server
        supports_idle_exit || { echo "빌드한 서버의 유휴 종료 옵션을 확인할 수 없습니다." >&2; exit 1; }
        rm -f .gui-idle-build-pending
    fi
    AGX_EXIT_ON_IDLE=1 nohup flock -n .gui-server.lock "$server" -m "$model" -ngl 99 -c 16384 --jinja \
        --host 127.0.0.1 --port 8080 --sleep-idle-seconds 300 9>&- </dev/null >>server.log 2>&1 &
fi
for attempt in $(seq 1 60); do
    healthy && exit 0
    sleep 1
done
echo "서버에서 준비 응답을 받지 못했습니다." >&2
tail -n 5 server.log >&2
exit 1
