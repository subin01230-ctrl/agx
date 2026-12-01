#!/bin/bash
# 맥북에서 한 번 실행: 굽기 폴더 묶음을 가상 머신에 넘겨 풀게 한다.
# 묶음은 맥북 자신(127.0.0.1:8099)에게만 잠시 내주고, 끝나면 내린다.
set -u
export PATH=/opt/homebrew/bin:$PATH
B="$HOME/agx-flash"
cd "$B" || exit 1
./vm.sh start
./vm.sh wait || exit 1

cd "$B/transfer" || exit 1
nohup python3 -m http.server 8099 --bind 127.0.0.1 </dev/null >"$B/logs/http.log" 2>&1 &
HTTP_PID=$!
cd "$B"
sleep 2

./vm.sh scp vm-provision.sh /tmp/vm-provision.sh
./vm.sh scp vm-flash.sh /tmp/vm-flash.sh
./vm.sh ssh "sudo mkdir -p /root/agx && sudo cp /tmp/vm-flash.sh /root/agx/vm-flash.sh && sudo bash /tmp/vm-provision.sh"
RC=$?

kill "$HTTP_PID" 2>/dev/null
echo "provision exit code = $RC"
exit "$RC"
