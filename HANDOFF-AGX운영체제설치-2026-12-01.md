# HANDOFF — AGX 운영체제 설치 (2026-12-01)

> 작성: 랩탑 ClaudeCode (Fable 5.2), 2026-12-01. 사용자 지시 "지금까지 내용을 정리해서 여기에 올려줘 — 인수인계 파일이야".
> 대상: 이 작업을 이어받는 다음 세션. 이 파일과 `scripts/`만 보고 이어서 할 수 있게 썼다.
> 호칭: 사용자가 구매한 Jetson AGX Xavier를 **agx**라고 부른다(사용자 지정).
> **비밀정보 없음.** 계정 비밀번호는 이 문서에도 저장소에도 없다(사용자가 직접 입력했고 작성자는 받지 않았다).

---

## 0. 다음 세션이 할 일 (한 줄)

데이터가 통하는 USB-C 케이블로 agx를 랩탑에 연결해 복구 모드 장치(`0955:7019`)가 잡히는지 확인한 뒤,
랩탑 WSL에 준비해 둔 이미지를 agx 내장 저장장치(eMMC)에 굽는다. **굽기는 아직 시작하지 않았다.**

---

## 1. 현재 상태

| 항목 | 상태 |
|---|---|
| 랩탑 굽기 환경(usbipd, WSL 우분투 22.04) | 완료 |
| 설치 이미지(젯슨 리눅스 35.6.5) 준비 | 완료 |
| 첫 사용자 계정·기기 이름을 이미지에 넣기 | 완료(사용자가 직접 실행) |
| agx를 랩탑 USB로 인식 | **안 됨 — 여기서 멈춤** |
| eMMC에 굽기 | 미시작 |
| 첫 부팅 확인 | 미시작 |

---

## 2. 사용자 결정

| 결정 | 내용 |
|---|---|
| 호칭 | Jetson AGX Xavier = agx |
| 굽는 장소 | 랩탑 WSL에 우분투 22.04를 새로 설치해서 굽는다(기존 우분투 26.04는 건드리지 않음) |
| 첫 계정 만들기 | 굽기 전에 사용자가 계정 생성 명령을 직접 실행한다(모니터 없이 첫 부팅부터 접속 가능하게) |
| 문서 | 지금까지 내용을 인수인계 파일로 이 저장소에 올린다 |

---

## 3. 확인한 사실과 출처

| 사실 | 출처 |
|---|---|
| 젯슨 리눅스 35.6.5는 JetPack 5.1.7에 해당하며, 지원 목록에 Jetson AGX Xavier 개발자 키트·모듈이 있다 | https://developer.nvidia.com/embedded/jetson-linux-r3565 |
| AGX Xavier 개발자 키트는 호스트 PC에 USB로 연결해 `sudo ./flash.sh jetson-agx-xavier-devkit internal`로 내장 eMMC에 굽는다 | 빠른 시작 문서 https://docs.nvidia.com/jetson/archives/r35.6.5/DeveloperGuide/IN/QuickStart.html |
| 굽기에 쓰는 포트는 "전원 버튼 옆 USB-C 포트" | 같은 문서 |
| 굽기에 쓰는 포트는 앞면 USB-C(J512)이고, 뒷면 USB-C로는 굽지 못한다 | 개발자 키트 사용 설명서 https://developer.download.nvidia.com/embedded/L4T/r32-3-1_Release_v1.0/jetson_agx_xavier_developer_kit_user_guide.pdf |
| 복구 모드 진입: 전원을 끈 상태에서 Force Recovery 버튼을 누른 채 → 전원 버튼을 눌렀다 떼고 → Force Recovery 버튼을 뗀다 | 빠른 시작 문서(버튼이 있는 개발자 키트 공통 절차) |
| 복구 모드의 agx는 호스트에서 USB 장치 `0955:7019`로 보인다 | 빠른 시작 문서 |
| 빠른 시작 문서가 전제하는 호스트는 우분투 18.04 또는 20.04 | 빠른 시작 문서 |
| agx의 마이크로 USB(Micro-B) 포트는 시리얼 콘솔용이라 굽기에 쓸 수 없다 | 개발자 키트 사용 설명서 |

호스트 버전 관련: 랩탑 WSL에서 받을 수 있는 배포판 목록에 우분투 20.04가 없어 22.04로 진행했다.
22.04 호스트에서 굽기가 되는지는 **아직 확인하지 못했다**(굽기 미시작).

---

## 4. 이 세션에서 한 일

| 순서 | 한 일 | 결과 |
|---|---|---|
| 1 | 랩탑 환경 확인 | Windows 11(빌드 26200), WSL 2.7.11.0(커널 6.18.33.2), 기존 배포판 우분투 26.04·docker-desktop, usbipd 없음, C: 여유 약 540GB |
| 2 | usbipd-win 설치(`winget install dorssel.usbipd-win`) | 5.3.0 설치, 서비스 실행 중 |
| 3 | WSL 우분투 22.04 설치(`wsl --install -d Ubuntu-22.04 --no-launch`) | 22.04.5, systemd 켜짐, 커널에 USB/IP 모듈 있음(`CONFIG_USBIP_VHCI_HCD=m`) |
| 4 | 굽기에 필요한 패키지 설치 | `qemu-user-static` 등 설치, `qemu-aarch64` 등록 확인 |
| 5 | NVIDIA 파일 2개 내려받기(`scripts/agx_download.sh`) | 크기 일치, bzip2 무결성 통과(아래 §5) |
| 6 | 압축 풀기 → `l4t_flash_prerequisites.sh` → `apply_binaries.sh`(`scripts/agx_prepare.sh`) | 성공. 루트 파일시스템 = 우분투 20.04.6, R35 REVISION 6.5 |
| 7 | 첫 계정·기기 이름 넣기(사용자가 `l4t_create_default_user.sh` 직접 실행) | 계정 `subin`(uid 1000, sudo 그룹), 기기 이름 `agx` 확인(`scripts/agx_check_user.sh`) |
| 8 | agx를 복구 모드로 연결 시도 | 랩탑이 인식하지 못함(§6) |

---

## 5. 랩탑에 갖춰진 것

- **윈도우**: usbipd-win 5.3.0 (`C:\Program Files\usbipd-win\usbipd.exe`)
- **WSL 배포판**: `Ubuntu-22.04` — 기본 사용자는 `subin`이고, 굽기 작업은 전부 `root`로 한다(`wsl -d Ubuntu-22.04 -u root`)
- **작업 폴더**: WSL 안 `/root/agx/` (윈도우 쪽 `/mnt/c`가 아니라 WSL 자체 디스크. 권한 보존 때문에 여기서 풀었다)

| 경로 | 내용 |
|---|---|
| `/root/agx/jetson_linux_r35.6.5_aarch64.tbz2` | 드라이버 패키지(BSP), 800,885,881 B |
| `/root/agx/rootfs_r35.6.5_aarch64.tbz2` | 예제 루트 파일시스템, 1,487,724,624 B |
| `/root/agx/Linux_for_Tegra/` | 굽기 준비가 끝난 폴더(6.4GB), 계정·기기 이름 반영됨 |

내려받은 파일의 SHA-256 (이 세션에서 계산한 값. NVIDIA가 공개한 값과 대조한 것은 아니다):

```
0341d43c72d4b71f5d56a1bd90cf7631f6d6a00736137e40aa066258afd2fe59  jetson_linux_r35.6.5_aarch64.tbz2
f9b10e679d32b6e4747da49d1fc72775fc84aa7d7eeebc05b8ae8a2787fbaf38  rootfs_r35.6.5_aarch64.tbz2
```

내려받은 주소(로그인 없이 받아짐):

```
https://developer.nvidia.com/downloads/embedded/l4t/r35_release_v6.5/release/jetson_linux_r35.6.5_aarch64.tbz2
https://developer.nvidia.com/downloads/embedded/l4t/r35_release_v6.5/release/tegra_linux_sample-root-filesystem_r35.6.5_aarch64.tbz2
```

`scripts/` 폴더:

| 파일 | 하는 일 | 실행 여부 |
|---|---|---|
| `agx_download.sh` | 파일 2개 내려받기, 크기·무결성·SHA-256 출력 | 실행함 |
| `agx_prepare.sh` | 압축 풀기, 의존 패키지 설치, `apply_binaries.sh` | 실행함 |
| `agx_check_user.sh` | 이미지 안의 계정·기기 이름 확인(비밀번호 해시는 출력하지 않음) | 실행함 |
| `agx_flash.sh` | `0955:7019`가 보이면 `flash.sh jetson-agx-xavier-devkit internal` 실행, 로그는 `/root/agx/flash.log` | **아직 실행하지 않음** |

---

## 6. 멈춘 지점 — USB 연결

랩탑 기종은 Dell Inspiron 7501이다.

| 확인한 것 | 결과 |
|---|---|
| `usbipd list` | 기존 장치 6개뿐, NVIDIA 장치 없음 |
| 윈도우 장치 기록에서 `VID_0955` | 현재도 과거에도 0건 |
| 이날 새 USB 장치 연결·인식 실패 기록 | 없음 |
| 사용자 관찰 | agx 전원은 켜짐, 본체가 따뜻해짐, 팬은 돌지 않음 |
| 케이블 | USB-C ↔ USB-A 하나뿐, 랩탑 본체에 직접 연결(사용자 확인) |
| 같은 케이블로 휴대폰을 랩탑에 연결 | 랩탑이 휴대폰을 인식하지 못함(새 장치 0건) |

**판단**: 지금 케이블은 데이터가 통하지 않는 충전 전용 케이블로 본다(휴대폰도 인식되지 않았기 때문). agx 자체가 고장이라는 근거는 없다.

참고:
- 팬이 돌지 않는 것에 대해 작성자는 "복구 모드에서는 운영체제가 올라오지 않아 팬을 제어하는 주체가 없다"고 설명했다. 이 설명은 문서로 확인한 내용이 아니다.
- 랩탑의 USB-C 포트에는 영상 출력·유선 랜 어댑터가 꽂혀 있고, 랩탑 인터넷은 그 유선 랜으로 연결돼 있었다(와이파이는 끊긴 상태). 양쪽이 USB-C인 케이블을 쓰려면 그 어댑터를 빼야 하므로 와이파이를 먼저 연결해야 한다.

---

## 7. 남은 절차 (아직 실행하지 않음)

아래 명령은 이 세션에서 **실행해 보지 않았다**. 옵션 이름은 `usbipd bind --help`·`usbipd attach --help`(5.3.0)에서 확인했다.

1. 데이터가 통하는 케이블로 agx 앞면 USB-C 포트와 랩탑을 연결하고, §3의 순서로 복구 모드에 넣는다.
2. 윈도우에서 장치가 보이는지 확인한다.

   ```powershell
   usbipd list
   ```

   `0955:7019`가 목록에 있어야 한다.
3. 장치를 공유 대상으로 등록한다(관리자 권한 PowerShell).

   ```powershell
   usbipd bind --hardware-id 0955:7019
   ```

4. 장치를 WSL로 넘긴다. 이 창은 굽기가 끝날 때까지 열어 둔다.

   ```powershell
   usbipd attach --wsl Ubuntu-22.04 --hardware-id 0955:7019 --auto-attach
   ```

5. WSL에서 root로 굽는다(`<저장소 경로>`는 이 저장소를 복제한 위치의 WSL 경로).

   ```powershell
   wsl -d Ubuntu-22.04 -u root -- bash <저장소 경로>/scripts/agx_flash.sh
   ```

6. 굽기가 끝나면 agx가 다시 시작된다. 첫 부팅과 접속을 확인한다.

굽기를 하면 agx 내장 저장장치의 기존 내용은 전부 지워진다.

---

## 8. 주의할 점 (이 세션에서 겪은 것)

- **`wsl.exe`에 명령을 한 줄로 넘기면 `$변수`가 사라진다.** 중간 셸이 먼저 풀어 버려 빈 값이 된다. 첫 내려받기가 0바이트로 끝난 원인이다. 변수가 들어가는 작업은 스크립트 파일로 만들어 `bash <파일>`로 실행한다.
- **우분투 22.04를 그냥 열면 `subin`으로 들어간다.** `/root/agx`는 `Permission denied`가 난다. 반드시 `-u root`를 붙인다.
- **`l4t_create_default_user.sh`는 비밀번호를 `-p` 인자로만 받고, 실행하면 화면에 그대로 출력한다.** 그래서 사용자가 별도 창에서 직접 실행했다. 다시 실행해야 할 때도 같은 방식으로 한다.
- **usbipd 설치와 `bind`는 관리자 승인 창이 뜬다.** 승인은 사용자가 한다.
- 윈도우 PowerShell에서 `wsl -l -v` 같은 출력은 글자 사이에 널 문자가 끼어 깨져 보인다. 널 문자를 지우면 읽힌다.

---

## 9. 확인하지 못한 것

| 항목 | 상태 |
|---|---|
| 데이터용 케이블로 바꾸면 agx가 인식되는지 | 미확인(케이블 없음) |
| agx의 USB-C 두 포트 중 어느 쪽에 꽂았는지 | 사용자 답 없음 |
| agx 모듈 종류(메모리·eMMC 용량) | 미확인(기기가 인식돼야 확인 가능) |
| agx에 기존 운영체제가 들어 있는지 | 미확인 |
| WSL 우분투 22.04 + usbipd로 굽기가 끝까지 되는지 | 미확인(굽기 미시작) |
