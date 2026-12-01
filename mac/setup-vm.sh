#!/bin/bash
# 맥북에서 한 번만 실행: 가상 머신 접속 키, 초기 설정 디스크, 가상 디스크를 만든다.
# 전제: Homebrew로 qemu 설치됨, ~/agx-flash/images/focal-server-cloudimg-amd64.img 있음
set -eu
export PATH=/opt/homebrew/bin:$PATH
B="$HOME/agx-flash"
VM="$B/vm"
mkdir -p "$VM" "$B/logs"
cd "$VM"

# 가상 머신 전용 접속 키(비밀번호 로그인은 쓰지 않음)
[ -f vm_key ] || ssh-keygen -q -t ed25519 -N '' -f vm_key -C agx-flash-vm

# 첫 부팅 때 읽는 초기 설정(cloud-init)
rm -rf seed seed.iso
mkdir seed
cat > seed/meta-data <<EOF
instance-id: agx-flash-1
local-hostname: agx-flash
EOF
cat > seed/user-data <<EOF
#cloud-config
users:
  - name: flash
    sudo: ALL=(ALL) NOPASSWD:ALL
    shell: /bin/bash
    lock_passwd: true
    ssh_authorized_keys:
      - $(cat vm_key.pub)
ssh_pwauth: false
EOF
hdiutil makehybrid -quiet -iso -joliet -default-volume-name cidata -o seed.iso seed

# 가상 디스크(우분투 이미지는 그대로 두고 그 위에 덧쓰는 방식, 최대 80GB)
[ -f disk.qcow2 ] || qemu-img create -q -f qcow2 -F qcow2 -b "$B/images/focal-server-cloudimg-amd64.img" disk.qcow2 80G

ls -l "$VM" | awk '{print $5, $9}'
echo SETUP_VM_END
