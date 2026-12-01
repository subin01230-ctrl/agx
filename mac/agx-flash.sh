#!/bin/bash
# 맥북에서 실행: agx가 복구 모드로 꽂혀 있는지 확인 -> 가상 머신 켜기 -> 가상 머신 안에서 굽기
# 사용법: ~/agx-flash/agx-flash.sh
export PATH=/opt/homebrew/bin:$PATH
B="$HOME/agx-flash"

echo "[1/4] 맥북에서 agx(복구 모드, 0955:7019) 찾기"
if ioreg -p IOUSB -l -w 0 | grep -B2 -A12 '"idVendor" = 2389' | grep -q '"idProduct" = 28697'; then
  echo "  맥북이 agx를 인식함"
else
  echo "  맥북에 agx가 보이지 않음."
  echo "  - 데이터가 통하는 케이블로 agx 앞면 USB-C 포트에 연결했는지"
  echo "  - 전원을 끈 뒤 Force Recovery 버튼을 누른 채 전원 버튼을 눌렀다 뗐는지"
  echo "  - 맥북 화면에 '액세서리 연결 허용' 창이 떠 있으면 허용했는지"
  echo "  확인하고 다시 실행."
  exit 1
fi

echo "[2/4] 가상 머신 켜기"
"$B/vm.sh" start || exit 1
"$B/vm.sh" wait || exit 1

echo "[3/4] 가상 머신으로 agx가 넘어왔는지 확인"
OK=0
for _ in 1 2 3 4 5 6; do
  if "$B/vm.sh" ssh "lsusb | grep -qi 0955:7019"; then OK=1; break; fi
  sleep 5
done
if [ "$OK" != 1 ]; then
  echo "  가상 머신 안에 agx가 보이지 않음. 가상 머신의 USB 목록:"
  "$B/vm.sh" ssh lsusb
  exit 1
fi
echo "  가상 머신이 agx를 인식함"

echo "[4/4] 굽기 (에뮬레이션이라 오래 걸림. 끝날 때까지 케이블을 건드리지 않음)"
"$B/vm.sh" ssh -t "sudo bash /root/agx/vm-flash.sh" 2>&1 | tee "$B/logs/flash-$(date +%Y%m%d-%H%M%S).log"
RC=${PIPESTATUS[0]}
echo "굽기 명령 종료 코드 = $RC (0이면 성공)"
exit "$RC"
