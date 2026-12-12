set -eu
cd /data/outputs/llm
server=/data/src/llama.cpp/build/bin/llama-server
model=/data/models/qwen3/Qwen3-14B-Q4_K_M.gguf
healthy() { curl -fsS --max-time 2 http://127.0.0.1:8080/health >/dev/null 2>&1; }
healthy && exit 0
if ! ss -ltnH 'sport = :8080' | grep -q .; then
    test -x "$server" || { echo "llama-server 실행 파일을 찾을 수 없습니다." >&2; exit 1; }
    test -r "$model" || { echo "Qwen3 모델 파일을 읽을 수 없습니다." >&2; exit 1; }
    nohup flock -n .gui-server.lock "$server" -m "$model" -ngl 99 -c 16384 --jinja \
        --host 127.0.0.1 --port 8080 </dev/null >>server.log 2>&1 &
fi
for attempt in $(seq 1 60); do
    healthy && exit 0
    sleep 1
done
echo "서버에서 준비 응답을 받지 못했습니다." >&2
tail -n 5 server.log >&2
exit 1
