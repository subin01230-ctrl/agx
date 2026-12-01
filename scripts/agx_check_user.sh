#!/bin/bash
# 이미지 안에 계정·호스트 이름이 들어갔는지 확인(비밀번호 해시는 출력하지 않음)
R=/root/agx/Linux_for_Tegra/rootfs
echo "--- uid 1000 계정"
awk -F: '$3==1000 {print "name=" $1 " home=" $6 " shell=" $7}' "$R/etc/passwd"
echo "--- 비밀번호 설정 여부"
awk -F: 'NR==FNR { if ($3==1000) u=$1; next } $1==u { print (length($2) > 5 ? "설정됨" : "미설정") }' "$R/etc/passwd" "$R/etc/shadow"
echo "--- sudo 그룹"
grep -E '^sudo:' "$R/etc/group"
echo "--- 호스트 이름"
cat "$R/etc/hostname"
echo "--- 초기 설정 화면 건너뜀 여부"
ls "$R/etc/nv/nvfirstboot" 2>/dev/null && echo "nvfirstboot 있음" || echo "nvfirstboot 없음"
