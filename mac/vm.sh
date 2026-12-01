#!/bin/bash
# agx 굽기용 가상 머신 켜기/끄기 (QEMU: 인텔 PC 에뮬레이션 + 우분투 20.04)
# 사용법: vm.sh start | wait | ssh [명령] | stop | status
export PATH=/opt/homebrew/bin:$PATH
B="$HOME/agx-flash"
VM="$B/vm"
LOG="$B/logs"
SSH_OPTS=(-i "$VM/vm_key" -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5)

running() { [ -f "$VM/vm.pid" ] && kill -0 "$(cat "$VM/vm.pid")" 2>/dev/null; }

case "${1:-status}" in
  start)
    if running; then echo "이미 켜져 있음 (pid $(cat "$VM/vm.pid"))"; exit 0; fi
    mkdir -p "$LOG"
    cd "$VM" || exit 1
    # usb-host: 복구 모드의 agx(0955:7019)가 맥북에 꽂히면 가상 머신으로 자동으로 넘긴다
    # macOS에서는 QEMU의 -daemonize 가 바로 종료되므로(fork 뒤 충돌) nohup 으로 띄운다
    rm -f "$VM/vm.pid"
    nohup qemu-system-x86_64 \
      -name agx-flash \
      -machine q35 -accel tcg,tb-size=1024 -cpu max -smp 2 -m 6144 \
      -drive if=virtio,file=disk.qcow2,format=qcow2,discard=unmap \
      -drive file=seed.iso,media=cdrom,readonly=on \
      -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22 \
      -device virtio-rng-pci \
      -device qemu-xhci,id=xhci \
      -device usb-host,bus=xhci.0,vendorid=0x0955,productid=0x7019 \
      -display none \
      -serial "file:$LOG/vm-serial.log" \
      -monitor "unix:$VM/monitor.sock,server,nowait" \
      -pidfile "$VM/vm.pid" </dev/null >"$LOG/qemu.log" 2>&1 &
    sleep 3
    if ! running; then echo "가상 머신이 바로 종료됨:"; tail -5 "$LOG/qemu.log"; exit 1; fi
    echo "가상 머신을 켰음. 에뮬레이션이라 부팅에 몇 분 걸림. 'vm.sh wait'로 대기."
    ;;
  wait)
    # 접속될 때까지 대기 (기본 최대 900초)
    LIMIT="${2:-900}"; T=0
    until ssh "${SSH_OPTS[@]}" flash@127.0.0.1 true 2>/dev/null; do
      running || { echo "가상 머신이 꺼져 있음"; exit 1; }
      T=$((T + 10)); [ "$T" -ge "$LIMIT" ] && { echo "대기 시간 초과(${LIMIT}초)"; exit 1; }
      sleep 10
    done
    echo "접속 가능 (${T}초 대기)"
    ;;
  ssh)
    shift
    exec ssh "${SSH_OPTS[@]}" flash@127.0.0.1 "$@"
    ;;
  scp)
    # vm.sh scp <맥북 파일> <가상 머신 경로>
    exec scp -i "$VM/vm_key" -P 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR "$2" "flash@127.0.0.1:$3"
    ;;
  stop)
    if ! running; then echo "꺼져 있음"; exit 0; fi
    ssh "${SSH_OPTS[@]}" flash@127.0.0.1 sudo poweroff 2>/dev/null
    for _ in $(seq 1 24); do running || break; sleep 5; done
    if running; then kill "$(cat "$VM/vm.pid")"; echo "응답이 없어 강제로 끔"; else echo "껐음"; fi
    ;;
  status)
    if running; then echo "켜져 있음 (pid $(cat "$VM/vm.pid"))"; else echo "꺼져 있음"; fi
    ;;
  *)
    echo "사용법: vm.sh start | wait | ssh [명령] | scp <파일> <경로> | stop | status"; exit 2
    ;;
esac
