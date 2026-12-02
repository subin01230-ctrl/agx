#!/bin/bash
# agx-image-job.sh — agx 쪽 작업 실행기. 맥북의 agx-image 명령이 SSH로 부른다.
# agx 위치: /data/outputs/agx-image-job.sh  (맥북에서 `agx-image --setup`으로 설치·갱신)
#
# 하위 명령:
#   start <이름> <폭> <높이> <스텝> <시드> <확대 0|1> <최대전원 0|1> <후처리 none|4k|4kp>   프롬프트는 표준 입력
#   follow <이름>    진행 상황을 끝날 때까지 출력
#   result <이름>    결과 정보 출력
#   clean <이름>     작업 폴더 삭제
#   list | status | cancel | version
#
# 전원 모드는 최대전원=1로 요청받은 작업에서만 바꾸고, 끝나면 원래 모드로 되돌린다.
# 어느 온도 센서든 85°C를 넘으면 sd-cli를 멈춘다.
set -u
VERSION=1

SD=/data/src/stable-diffusion.cpp/build/bin/sd-cli
M=/data/models/z-image
UP=/data/models/upscalers/4xNomos2_hq_mosr.pth
JOBS=/data/outputs/jobs
SELF=$(readlink -f "$0")
LIMIT=85000   # 밀리°C

die()   { echo "ERROR $*"; exit 1; }
okid()  { case "${1:-}" in ''|*[!A-Za-z0-9_-]*) return 1;; esac; return 0; }
isnum() { case "${1:-}" in ''|*[!0-9]*) return 1;; esac; return 0; }
unit()  { echo "agx-image-$1"; }
mode()  { sudo -n nvpmodel -q 2>/dev/null | tail -1; }
setst() { echo "$2" > "$1/status.tmp" && mv "$1/status.tmp" "$1/status"; }
busy()  {
  pgrep -x sd-cli >/dev/null && return 0
  systemctl list-units 'agx-image-*' --state=active --no-legend 2>/dev/null | grep -q . && return 0
  return 1
}
# 로그에서 <표시> 뒤에 나온 마지막 진행 표시("3/8 - 30.49s/it")를 꺼낸다
progress() {
  local f=$1 mark=${2:-}
  if [ -n "$mark" ]; then tr '\r' '\n' < "$f" 2>/dev/null | sed -n "/$mark/,\$p"
  else tr '\r' '\n' < "$f" 2>/dev/null; fi | grep -a -o '[0-9]\+/[0-9]\+ - *[0-9.]\+s/it' | tail -1 | tr -s ' '
}

cmd=${1:-}; [ $# -gt 0 ] && shift

case "$cmd" in

start)
  [ $# -eq 8 ] || die "인자 개수가 맞지 않음"
  id=$1; W=$2; H=$3; STEPS=$4; SEED=$5; UPS=$6; MAXN=$7; POST=$8
  okid "$id" || die "작업 이름이 올바르지 않음"
  for v in "$W" "$H" "$STEPS" "$SEED"; do isnum "$v" || die "숫자가 아님: $v"; done
  { [ $((W % 16)) -eq 0 ] && [ $((H % 16)) -eq 0 ]; } || die "크기는 16의 배수여야 함"
  { [ "$W" -ge 256 ] && [ "$H" -ge 256 ] && [ "$W" -le 2048 ] && [ "$H" -le 2048 ] && [ $((W * H)) -le 2359296 ]; } || die "크기 범위를 벗어남(한 변 256~2048, 넓이 2048x1152 이하)"
  { [ "$STEPS" -ge 1 ] && [ "$STEPS" -le 50 ]; } || die "스텝은 1~50"
  case "$UPS" in 0|1) ;; *) die "확대 값";; esac
  case "$MAXN" in 0|1) ;; *) die "최대전원 값";; esac
  case "$POST" in none|4k|4kp) ;; *) die "후처리 값";; esac
  [ -x "$SD" ] || die "sd-cli가 없음"
  for f in z_image_turbo-Q8_0.gguf ae.safetensors Qwen3-4B-Instruct-2507-Q4_K_M.gguf; do
    [ -s "$M/$f" ] || die "모델 파일이 없음: $f"
  done
  { [ "$UPS" = 0 ] || [ -s "$UP" ]; } || die "확대 모델이 없음"
  avail=$(df --output=avail -k / | tail -1)
  [ "$avail" -ge 524288 ] || die "agx 저장 공간이 500MB보다 적음"
  mkdir -p "$JOBS" || die "작업 폴더를 만들지 못함"
  exec 9> "$JOBS/.lock"; flock -w 10 9 || die "잠금을 얻지 못함"
  if busy; then echo "BUSY"; exit 3; fi
  d=$JOBS/$id
  [ -e "$d" ] && die "같은 이름의 작업이 이미 있음"
  mkdir "$d" || die "작업 폴더를 만들지 못함"
  cat > "$d/prompt.txt"
  [ -s "$d/prompt.txt" ] || { rm -rf "$d"; die "프롬프트가 비어 있음"; }
  printf 'W=%s\nH=%s\nSTEPS=%s\nSEED=%s\nUPS=%s\nMAXN=%s\nPOST=%s\n' "$W" "$H" "$STEPS" "$SEED" "$UPS" "$MAXN" "$POST" > "$d/params"
  setst "$d" "queued"
  sudo -n systemd-run --quiet --collect --unit "$(unit "$id")" --uid=subin --gid=subin "$SELF" run "$id" 9>&- \
    || { setst "$d" "failed 시작하지 못함"; die "작업을 시작하지 못함"; }
  echo "STARTED $id"
  ;;

run)   # systemd 서비스 안에서 실행된다
  id=${1:-}; okid "$id" || exit 1
  d=$JOBS/$id
  . "$d/params" || exit 1
  ORIG=""; WD=""
  cleanup() {
    [ -n "$WD" ] && kill "$WD" 2>/dev/null
    if [ -n "$ORIG" ]; then
      timeout 30 sudo -n nvpmodel -m "$ORIG" </dev/null >/dev/null 2>&1
      echo "RESTORED=$(mode)" >> "$d/result"
    fi
  }
  trap cleanup EXIT
  trap 'setst "$d" "failed 중단됨"; exit 143' HUP INT TERM
  fail() {
    if [ -s "$d/overheat" ]; then setst "$d" "failed 온도가 85°C를 넘어 중단함"; else setst "$d" "failed $1"; fi
    exit 1
  }
  ( while sleep 2; do
      for z in /sys/class/thermal/thermal_zone*/temp; do
        t=$(cat "$z" 2>/dev/null || echo 0)
        if [ "$t" -gt "$LIMIT" ] 2>/dev/null; then echo "$z $t" > "$d/overheat"; pkill -x sd-cli; fi
      done
    done ) &
  WD=$!
  : > "$d/result"
  if [ "$MAXN" = 1 ]; then
    ORIG=$(mode)
    isnum "$ORIG" || { ORIG=""; fail "현재 전원 모드를 읽지 못함"; }
    echo "$ORIG" > "$d/orig_mode"
    timeout 30 sudo -n nvpmodel -m 0 </dev/null >/dev/null 2>&1
    sleep 2
  fi
  echo "MODE=$(mode)" >> "$d/result"
  TIL=""
  [ $((W * H)) -gt 1048576 ] && TIL="--vae-tiling --vae-tile-size 1024x1024 --vae-tile-overlap 0.25"
  setst "$d" "running generate"
  T0=$(date +%s)
  "$SD" --diffusion-model "$M/z_image_turbo-Q8_0.gguf" --vae "$M/ae.safetensors" --llm "$M/Qwen3-4B-Instruct-2507-Q4_K_M.gguf" \
        --prompt-file "$d/prompt.txt" --cfg-scale 1.0 --steps "$STEPS" -W "$W" -H "$H" --seed "$SEED" \
        -o "$d/base.png" -v $TIL > "$d/log" 2>&1
  rc=$?
  T1=$(date +%s)
  { [ $rc -eq 0 ] && [ -s "$d/base.png" ]; } || fail "생성 실패(rc=$rc)"
  echo "ELAPSED_GEN=$((T1 - T0))" >> "$d/result"
  if [ "$UPS" = 1 ]; then
    setst "$d" "running upscale"
    "$SD" -M upscale --upscale-model "$UP" -i "$d/base.png" -o "$d/x4.png" --upscale-tile-size 512 -v > "$d/log.up" 2>&1
    rc=$?
    T2=$(date +%s)
    { [ $rc -eq 0 ] && [ -s "$d/x4.png" ]; } || fail "확대 실패(rc=$rc)"
    echo "ELAPSED_UP=$((T2 - T1))" >> "$d/result"
  fi
  ( cd "$d" && for f in base.png x4.png; do
      [ -s "$f" ] && echo "FILE $f $(sha256sum "$f" | cut -d' ' -f1) $(stat -c %s "$f")"
    done ) >> "$d/result"
  setst "$d" "done"
  ;;

follow)
  id=${1:-}; okid "$id" || die "작업 이름이 올바르지 않음"
  d=$JOBS/$id
  [ -d "$d" ] || die "그런 작업이 없음: $id"
  T0=$(stat -c %Y "$d/params" 2>/dev/null || date +%s)
  last=""; miss=0; st=""
  while :; do
    st=$(cat "$d/status" 2>/dev/null)
    p=""
    case "$st" in
      "running upscale")  sub=upscale; p=$(progress "$d/log.up") ;;
      "running generate")
        if grep -a -q "sampling completed" "$d/log" 2>/dev/null; then sub=decode; p=$(progress "$d/log" "sampling completed")
        elif grep -a -q "sampling started" "$d/log" 2>/dev/null; then sub=sample; p=$(progress "$d/log" "sampling started")
        else sub=load; fi ;;
      "done") sub=finish ;;
      *) sub=wait ;;
    esac
    cur="$sub ${p:--}"
    if [ "$cur" != "$last" ]; then echo "P $(( $(date +%s) - T0 )) $cur"; last=$cur; fi
    case "$st" in done|failed*) break ;; esac
    if systemctl is-active --quiet "$(unit "$id")"; then miss=0
    else
      miss=$((miss + 1))
      if [ $miss -ge 3 ]; then
        st=$(cat "$d/status" 2>/dev/null)
        case "$st" in done|failed*) ;; *) st="failed 작업이 예기치 않게 끝남"; setst "$d" "$st" ;; esac
        break
      fi
    fi
    sleep 3
  done
  echo "S $st"
  case "$st" in
    done) exit 0 ;;
    *) for f in "$d/log.up" "$d/log"; do
         [ -s "$f" ] && { tr '\r' '\n' < "$f" | grep -a -E '^\[E\]|rror' | tail -3 | sed 's/^/E /'; break; }
       done
       exit 1 ;;
  esac
  ;;

result)
  id=${1:-}; okid "$id" || die "작업 이름이 올바르지 않음"
  d=$JOBS/$id
  [ -d "$d" ] || die "그런 작업이 없음: $id"
  echo "STATE=$(cat "$d/status" 2>/dev/null)"
  cat "$d/params" 2>/dev/null
  cat "$d/result" 2>/dev/null
  echo "PROMPT_B64=$(base64 -w0 "$d/prompt.txt" 2>/dev/null)"
  ;;

clean)
  id=${1:-}; okid "$id" || die "작업 이름이 올바르지 않음"
  systemctl is-active --quiet "$(unit "$id")" && die "아직 돌고 있는 작업임"
  rm -rf "${JOBS:?}/$id"
  echo "CLEANED $id"
  ;;

list)
  for d in "$JOBS"/*/; do
    [ -d "$d" ] || continue
    echo "JOB $(basename "$d") $(cat "$d/status" 2>/dev/null)"
  done
  ;;

status)
  echo "MODE=$(mode)"
  if pgrep -x sd-cli >/dev/null; then echo "SDCLI=running"; else echo "SDCLI=idle"; fi
  for z in /sys/class/thermal/thermal_zone*; do
    [ "$(cat "$z/type" 2>/dev/null)" = "GPU-therm" ] && echo "GPU_TEMP=$(awk '{printf "%.1f", $1/1000}' "$z/temp")"
  done
  echo "DISK_AVAIL=$(df -h --output=avail / | tail -1 | tr -d ' ')"
  for d in "$JOBS"/*/; do
    [ -d "$d" ] || continue
    id=$(basename "$d"); st=$(cat "$d/status" 2>/dev/null); p=""
    case "$st" in
      "running upscale")  p=$(progress "$d/log.up") ;;
      "running generate") p=$(progress "$d/log" "sampling started") ;;
    esac
    echo "JOB $id $st${p:+ ($p)}"
  done
  ;;

cancel)
  n=0
  for d in "$JOBS"/*/; do
    [ -d "$d" ] || continue
    id=$(basename "$d"); st=$(cat "$d/status" 2>/dev/null)
    case "$st" in
      running*|queued)
        sudo -n systemctl stop "$(unit "$id")" 2>/dev/null
        if [ -s "$d/orig_mode" ] && isnum "$(cat "$d/orig_mode")"; then
          timeout 30 sudo -n nvpmodel -m "$(cat "$d/orig_mode")" </dev/null >/dev/null 2>&1
        fi
        rm -f "$d/base.png" "$d/x4.png"
        setst "$d" "failed 취소됨"
        n=$((n + 1)); echo "CANCELLED $id" ;;
    esac
  done
  echo "COUNT=$n"
  echo "MODE=$(mode)"
  ;;

version)
  echo "VERSION=$VERSION"
  ;;

*)
  die "모르는 명령: $cmd"
  ;;
esac
