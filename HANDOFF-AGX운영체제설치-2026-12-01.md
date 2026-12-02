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

---

## 10. 추가 — 맥북 프로 굽기 준비 (2026-12-01 저녁, 랩탑 ClaudeCode)

> §0·§7 보완. 사용자 지시 "집에 가서 맥북으로 연동할 예정이야. 준비 시켜놔." 이후의 내용이다.
> 위 본문과 충돌하면 이 절(하단, 최신)이 우선한다. 랩탑 쪽 준비(§5)는 그대로 남아 있다.
> **비밀정보 없음.** 가상 머신 접속 키와 굽기 폴더 묶음(계정 정보 포함)은 맥북에만 있고 저장소에는 없다.

### 10.0 다음에 할 일 (한 줄)

집에서 agx를 복구 모드로 맥북 프로에 연결한 뒤, 맥북 터미널에서 `~/agx-flash/agx-flash.sh`를 실행한다.
**agx를 가상 머신으로 USB로 넘기는 것과 실제 굽기는 아직 해 보지 못했다.**

### 10.1 사용자 결정

| 결정 | 내용 |
|---|---|
| 굽는 장소 변경 | 집에서 맥북으로 굽는다 |
| 준비 방법 | 맥북 프로에 QEMU 설치, 우분투 20.04 이미지 내려받기, 랩탑에서 준비한 굽기 폴더(계정 정보 포함)를 맥북으로 복사 |
| 문서 | 맥북 준비 내용과 스크립트를 이 문서에 추가해 저장소에 올린다 |

### 10.2 맥북에서 가상 머신이 필요한 이유 (확인한 사실)

| 사실 | 확인 방법 |
|---|---|
| NVIDIA 굽기 도구(`tegrarcm_v2`, `tegradevflash_v2`, `tegrabct_v2`, `mksparse` 등)는 32비트 인텔(x86) 리눅스용 정적 실행 파일이다 | 랩탑 WSL에서 `file` 명령 |
| `flash.sh`에는 호스트 CPU 종류를 가리는 코드가 없다 | `flash.sh`에서 `uname -m`·`x86_64`·`aarch64` 검색 결과 없음 |
| 맥북 프로는 Apple M5(arm64), macOS 27.2.1, 메모리 24GB | 맥북에서 `sysctl`·`sw_vers` |

맥북은 인텔 CPU가 아니므로, 인텔 PC를 에뮬레이션하는 가상 머신 안에 리눅스를 올려 그 안에서 굽는 방식으로 준비했다.
NVIDIA가 지원하는 방식이 아니다(빠른 시작 문서의 전제는 우분투 18.04·20.04 호스트 PC).

### 10.3 맥북 프로에 갖춰진 것 (`~/agx-flash/`)

| 항목 | 내용 |
|---|---|
| QEMU | 11.1.4 (Homebrew). 가속기는 에뮬레이션(tcg)뿐, `usb-host`·`qemu-xhci` 장치 있음 |
| 우분투 이미지 | `images/focal-server-cloudimg-amd64.img` 647,992,832 B. 공식 SHA256SUMS와 일치 확인 |
| 가상 머신 | q35, CPU 2개, 메모리 6GB, 디스크 최대 80GB(`vm/disk.qcow2`, 현재 19GB 사용). 우분투 20.04.6, 커널 5.4.0-216 x86_64 |
| 가상 머신 접속 | 전용 키(`vm/vm_key`)로만 접속, 맥북 자신(127.0.0.1:2222)에서만 열림, 비밀번호 로그인 없음 |
| USB 넘기기 설정 | `0955:7019` 장치가 맥북에 꽂히면 가상 머신으로 넘기도록 설정(`usb-host`). **실제 장치로는 미검증** |
| 굽기 폴더 | 가상 머신 안 `/root/agx/Linux_for_Tegra` (6.4GB). R35 REVISION 6.5, 우분투 20.04.6, 계정 `subin`, 기기 이름 `agx`, 권한 보존 확인 |
| 굽기 폴더 묶음 | `transfer/Linux_for_Tegra_r35.6.5_prepared.tar.zst` 2,812,289,923 B, 본인만 읽기(600). 가상 머신을 다시 만들 때 쓴다 |

묶음의 SHA-256(랩탑에서 만든 값과 맥북에서 받은 값이 일치):

```
da8c3a2ae4e4d4da19757e2ceb9ab5df6e828b9fcabd8347dab5abb8bf3aeba2  Linux_for_Tegra_r35.6.5_prepared.tar.zst
```

저장소 `mac/` 폴더(맥북 `~/agx-flash/`에 같은 파일이 있다):

| 파일 | 실행 위치 | 하는 일 | 실행 여부 |
|---|---|---|---|
| `setup-vm.sh` | 맥북 | 접속 키, 초기 설정 디스크, 가상 디스크 만들기(한 번) | 실행함 |
| `vm.sh` | 맥북 | 가상 머신 `start`·`wait`·`ssh`·`scp`·`stop`·`status` | 실행함 |
| `provision-run.sh` | 맥북 | 굽기 폴더 묶음을 가상 머신에 넘겨 풀게 함(한 번) | 실행함 |
| `vm-provision.sh` | 가상 머신 | 패키지 설치, 묶음 풀기, `l4t_flash_prerequisites.sh` | 실행함 |
| `vm-dryrun.sh` | 가상 머신 | 장치 없이 이미지 생성만 시험(`--no-flash`) | 실행함 |
| `agx-flash.sh` | 맥북 | 맥북의 agx 인식 확인 → 가상 머신 켜기 → 가상 머신의 agx 인식 확인 → 굽기 | **아직 실행하지 않음** |
| `vm-flash.sh` | 가상 머신 | `flash.sh jetson-agx-xavier-devkit internal`, 로그 `/root/agx/flash.log` | **아직 실행하지 않음** |

### 10.4 확인한 동작

| 시험 | 결과 |
|---|---|
| 가상 머신에서 `tegrarcm_v2` 실행 | 사용법이 출력됨(32비트 실행 파일이 동작) |
| `l4t_flash_prerequisites.sh` | 종료 코드 0, 약 2분 30초 |
| 굽기 폴더 묶음 풀기 | 약 4분 |
| 장치 없이 이미지 생성(`flash.sh --no-flash`) | 종료 코드 0, **9분 20초**. `system.img` 5,839,033,516 B 생성 |
| 가상 머신 끄고 다시 켜기 | 정상, 접속까지 1분 안쪽 |

이미지 생성 시험의 보드 정보는 **시험용 가정값**이다(`BOARDID=2888 FAB=400 BOARDSKU=0001 BOARDREV=H.0`).
장치가 없어 실제 값을 읽을 수 없었다. 실제 굽기 때는 `flash.sh`가 agx에서 읽은 값으로 전부 다시 만든다.

### 10.5 집에서 하는 절차

1. agx 전원을 끄고, 데이터가 통하는 케이블로 agx 앞면 USB-C 포트와 맥북을 연결한다.
2. Force Recovery 버튼을 누른 채 전원 버튼을 눌렀다 떼고, Force Recovery 버튼을 뗀다.
3. 맥북 화면에 액세서리 연결을 허용할지 묻는 창이 뜨면 허용한다.
4. 맥북 터미널에서 실행한다.

   ```bash
   ~/agx-flash/agx-flash.sh
   ```

5. 끝나면 가상 머신을 끈다.

   ```bash
   ~/agx-flash/vm.sh stop
   ```

굽기를 하면 agx 내장 저장장치의 기존 내용은 전부 지워진다.

### 10.6 이 과정에서 겪은 것

- **QEMU의 `-daemonize` 옵션은 macOS에서 바로 종료된다**(fork 뒤 충돌 메시지). `nohup`으로 띄우고 `-pidfile`만 쓰도록 `vm.sh`를 고쳤다.
- **`ssh ... <<EOF` 안에서 `brew install`을 실행하면 뒤따르는 명령이 실행되지 않는다.** brew가 남은 입력을 가져가기 때문이다. 설치 확인은 따로 다시 실행했다.
- **랩탑에서 맥북으로의 복사는 약 1MB/s였다.** 두 기기가 직결되지 않고 Tailscale 중계 서버(도쿄)를 거쳤다. 2.8GB에 47분 걸렸다.
- Homebrew가 QEMU 설치 중 오래된 캐시를 자동으로 지웠다(설치된 프로그램에는 영향 없음).
- 랩탑의 전송용 임시 묶음(`agx-transfer` 폴더)은 복사 뒤 삭제했다. 랩탑 WSL의 원본 굽기 폴더(§5)는 그대로 있다.

### 10.7 확인하지 못한 것 (§9 보완)

| 항목 | 상태 |
|---|---|
| 맥북이 복구 모드의 agx를 인식하는지 | 미확인(집에서 연결해야 함) |
| QEMU가 관리자 권한 없이 agx를 가상 머신으로 넘길 수 있는지 | 미확인 |
| 굽는 도중 agx가 USB에 다시 잡힐 때 가상 머신에 자동으로 다시 넘어가는지 | 미확인 |
| 에뮬레이션 환경에서 실제 굽기가 끝까지 되는지, USB 기록에 걸리는 시간 | 미확인 |
| agx 모듈 종류, 기존 운영체제 유무 | 미확인(§9와 같음) |

---

## 11. 추가 — 맥북 프로 굽기 결과 (2026-12-01 밤, 맥북 프로 ClaudeCode)

> §10 이후의 실행 결과다. 사용자 지시 "연결 후 진행", "재시도 진행" 이후의 내용이다.
> 위 본문과 충돌하면 이 절(하단, 최신)이 우선한다.
> **비밀정보 없음.** 계정 비밀번호는 이 문서에도 저장소에도 없다.
> 시각은 한국 시간이다(가상 머신 로그는 UTC로 찍혀 있다).

### 11.0 현재 상태 (한 줄)

agx 내장 eMMC에 젯슨 리눅스 35.6.5를 구웠고, agx가 eMMC로 부팅해 맥북과 USB 네트워크로 연결되는 것까지 확인했다. 계정 `subin` 로그인은 사용자가 확인했다.

### 11.1 결과

| 항목 | 상태 |
|---|---|
| 맥북이 복구 모드 agx 인식 | 완료 (`0955:7019`, 장치 이름 `APX`) |
| agx를 가상 머신으로 넘기기 | 완료 |
| 1차 굽기 | 실패 — eMMC에 쓰기 전에 멈춤(§11.3) |
| 2차 굽기 | 성공 — `flash.sh` 종료 코드 0(§11.4) |
| eMMC 부팅 | 확인(§11.5) |
| 계정 `subin` 로그인 | 확인(사용자) |

### 11.2 agx에서 읽은 보드 정보 (1차 굽기 중)

| 항목 | 값 |
|---|---|
| 보드 | Board ID 2888, FAB 400, SKU 0004, revision K.0 |
| 칩 | Chip SKU 0xd0, minor revision 2, Bootrom revision 0xf |
| 램 코드 | 2 |

### 11.3 1차 굽기 — 멈춤 (18:47 시작)

`~/agx-flash/agx-flash.sh`의 1단계 검사가 복구 모드 agx를 찾지 못해(§11.6), 스크립트 대신 같은 2~4단계 명령을 직접 실행했다.

| 순서 | 일어난 일 |
|---|---|
| 1 | 가상 머신을 켤 때부터 agx가 가상 머신 안에 USB 장치 번호 2로 붙음 |
| 2 | `flash.sh`가 보드 정보를 읽음(§11.2). 이 단계의 통신은 정상 |
| 3 | 보드 정보를 읽은 뒤 `flash.sh`가 agx를 복구 모드로 재부팅(`reboot recovery`) |
| 4 | 가상 머신 커널 기록상 약 10분 뒤 장치가 빠졌다가 장치 번호 3으로 다시 붙음 |
| 5 | 굽기 단계의 첫 통신에서 `BootRom is not running`, 이어서 `tegrarcm_v2 --isapplet`·`--ismb2`가 응답 없이 대기(가상 머신 커널의 hung task 경고) |
| 6 | 30분 넘게 진행이 없어 가상 머신을 끄고 정리(`vm.sh stop`이 응답이 없어 강제 종료) |

- eMMC에 쓰는 단계(`Writing partition`)에는 들어가지 않았다.
- 4~5의 원인은 확인하지 못했다. 재부팅으로 다시 잡힌 장치를 가상 머신이 받기는 했지만 통신이 되지 않았다는 것까지가 확인한 사실이다.
- 이 실행에서 실제 보드 값으로 `system.img`(5,839,029,468 B)가 만들어졌다.

### 11.4 2차 굽기 — 성공 (19:30 시작, 19:38 종료)

`flash.sh`는 `FAB`가 비어 있을 때만 보드 정보 읽기(`get_board_version`)를 한다. 재부팅(`reboot recovery`)은 그 함수 안에 있어서, 보드 값을 환경 변수로 넘기면 재부팅도 일어나지 않는다. 1차에서 읽은 값을 넘겨 실행했다.

1. 사용자가 agx 전원을 끄고 다시 복구 모드로 넣음
2. agx가 연결된 상태에서 가상 머신을 새로 켬(장치 번호 2로 붙음)
3. 가상 머신 안에서 root로 실행(1차에서 만든 `system.img`를 `-r`로 재사용)

   ```bash
   cd /root/agx/Linux_for_Tegra
   BOARDID=2888 FAB=400 BOARDSKU=0004 BOARDREV=K.0 RAMCODE_ID=2 \
     ./flash.sh -r jetson-agx-xavier-devkit internal
   ```

| 단계 | 결과 |
|---|---|
| Boot Rom communication | completed (1차에서 실패한 지점) |
| 파티션 쓰기 | `Writing partition` 53회, 오류 없음 |
| APP 파티션(`system.img` 5,839,029,468 B) | 약 7분 10초 |
| 굽기 전체(`flash.sh` 시작~종료) | 8분 41초 |
| 마지막 메시지 | `*** The target t186ref has been flashed successfully. ***` |

- 굽는 동안 USB 재연결은 없었다(가상 머신 안 장치 번호 2 유지).
- 가상 머신 안에서 `systemd-run`으로 실행하면 `USER` 환경 변수가 비어 `flash.sh requires root privilege`로 바로 끝난다(`flash.sh` 2051행이 `USER`를 검사). `--setenv=USER=root`를 붙여 해결했다.
- 위 명령을 담은 스크립트는 저장소에 넣지 않았다.

### 11.5 굽기 뒤 확인한 것

| 항목 | 결과 |
|---|---|
| 맥북 USB | `Linux for Tegra`(`0955:7020`) 장치로 보임 |
| 맥북 네트워크 | `en9` 인터페이스 생성, `192.168.55.100` 받음 |
| agx 주소 | `192.168.55.1`, ping 응답 |
| 기기 이름 | `agx.local`이 `192.168.55.1`로 풀림 |
| SSH | 22번 포트 열림, 비밀번호·키 로그인을 받음 |
| 가상 머신 | 끔 |

사용자가 아래 명령으로 계정 `subin` 로그인을 확인했다.

```bash
ssh subin@agx.local
```

### 11.6 저장소 `mac/agx-flash.sh` 1단계 검사가 동작하지 않음

맥북 `ioreg -p IOUSB -l -w 0` 출력에서 복구 모드 agx의 `"idProduct" = 28697` 줄이 `"idVendor" = 2389` 줄보다 23줄 **앞**에 있다. 스크립트는 `idVendor` 줄의 앞 2줄·뒤 12줄만 보므로, 장치가 꽂혀 있어도 "맥북에 agx가 보이지 않음"으로 끝난다. agx가 꽂힌 상태에서 같은 검사를 돌려 실패를 확인했다. 스크립트는 고치지 않았다.

### 11.7 로그 (맥북에만 있음, 저장소에는 없음)

| 경로 | 내용 |
|---|---|
| `~/agx-flash/logs/flash-attempt1-20261201-192344.log` | 1차 굽기 |
| `~/agx-flash/logs/flash-retry-20261201-194000.log` | 2차 굽기 |

### 11.8 §10.7 확인하지 못한 것 — 갱신

| 항목 | 상태 |
|---|---|
| 맥북이 복구 모드의 agx를 인식하는지 | 확인됨 |
| QEMU가 관리자 권한 없이 agx를 가상 머신으로 넘길 수 있는지 | 확인됨. QEMU 로그에 `libusb_kernel_driver_active: -5 [NOT_FOUND]`가 반복되지만 동작함 |
| 굽는 도중 agx가 다시 잡힐 때 가상 머신에 자동으로 넘어가는지 | 1차: 넘어가긴 했으나 통신 실패. 2차: 굽는 동안 재연결이 없어 해당 없음 |
| 에뮬레이션 환경에서 실제 굽기가 끝까지 되는지 | 됨(2차). 시간은 §11.4 |
| agx 모듈 종류 | SKU 0004, revision K.0(§11.2) |
| 기존 운영체제 유무 | 없었음(사용자 확인) |
| 계정 `subin` 로그인 | 확인(사용자) |

---

## 12. 추가 — 설치 후 작업: 접속, CUDA, 전력·온도 측정, 연결 (2026-12-01 밤, 맥북 프로 ClaudeCode)

> §11 이후의 내용이다. 사용자 지시 "지금까지 내용을 깃허브에 공유해줘" 이후 작성했다.
> 위 본문과 충돌하면 이 절(하단, 최신)이 우선한다.
> **비밀정보 없음.** 계정 비밀번호는 이 문서에도 저장소에도 없다.
> 시각은 한국 시간이다. 전력은 모듈 전원 레일(GPU·CPU·SOC·CV·VDDRQ·SYS5V) 합계이며, 개발자 키트 전체의 콘센트 전력이 아니다.

### 12.0 현재 상태 (한 줄)

agx는 젯슨 리눅스 35.6.5 + CUDA 11.4로 동작 중이고, 썬더볼트 독을 거쳐 맥북과 USB로 연결돼 있다. 인터넷 연결은 없고, 전원 모드는 7번(MODE_15W_DESKTOP)이다.

### 12.1 agx 기본 정보 (측정)

| 항목 | 값 | 확인 방법 |
|---|---|---|
| 메모리 | 전체 30,990MB, 가용 30,039MB(설치 직후) | `free -m` (사용자 실행) |
| CUDA 기준 메모리 | 가용 28,027MiB / 전체 30,991MiB | `cudaMemGetInfo` |
| GPU | Xavier, Compute Capability 7.2, SM 8개, 최대 1377MHz | `cudaGetDeviceProperties` |
| CPU | 8코어, 최대 2265.6MHz | `cpuinfo_max_freq` |
| 전원 모드 설정 파일 | `/etc/nvpmodel/nvpmodel_t194.conf`, 기본값 7번 | `readlink /etc/nvpmodel.conf` |
| 온도 한계 | GPU: 클럭 낮춤 92°C, 종료 98°C / CPU: 90°C, 95°C / AUX: 89°C, 94°C | `thermal_zone*/trip_point_*` |
| 팬 제어 | `nvfancontrol`, 기본 프로필 `quiet` | `/etc/nvfancontrol.conf` |
| 전원 어댑터 | 19V, 3.42A, 65W | 사용자 확인 |

전원 모드(설정 파일 기준):

| ID | 모드 | CPU 코어 | CPU 최대 | GPU 최대 |
|---|---|---|---|---|
| 0 | MAXN | 8 | 상한 없음 | 상한 없음 |
| 1 | MODE_10W | 2 | 1200MHz | 520MHz |
| 2 | MODE_15W | 4 | 1200MHz | 670MHz |
| 3 | MODE_30W_ALL | 8 | 1200MHz | 900MHz |
| 4 | MODE_30W_6CORE | 6 | 1450MHz | 900MHz |
| 5 | MODE_30W_4CORE | 4 | 1780MHz | 900MHz |
| 6 | MODE_30W_2CORE | 2 | 2100MHz | 900MHz |
| 7 | MODE_15W_DESKTOP (기본) | 4 | 2188.8MHz | 670MHz |

### 12.2 접속

- 사용자가 맥북 SSH 공개키를 agx 계정 `subin`에 등록했다(`ssh-copy-id`, 비밀번호는 사용자가 입력). 이후 맥북에서 비밀번호 없이 접속된다.
- 맥북 Claude 앱의 셸에서는 `agx.local` 이름 연결이 실패해(`Undefined error: 0`) IP `192.168.55.1`로 접속했다. macOS 터미널 앱에서는 `agx.local`로 접속됐다.

### 12.3 CUDA 설치

| 항목 | 내용 |
|---|---|
| 패키지 | `nvidia-cuda`, `nvidia-cuda-dev` (JetPack 5.1.6 구성 요소) |
| 버전 | CUDA 11.4, `nvcc` V11.4.315, `/usr/local/cuda` → `/usr/local/cuda-11.4` |
| 규모 | 새 패키지 57개, 다운로드 1,374MB. 기존 패키지 업그레이드·삭제 0개 |
| 확인 | 벡터 덧셈 1,677만 개 PASS, `dpkg --audit` 문제 없음 |

- agx에 인터넷이 없어서, 맥북을 거치는 임시 SSH 터널(`ssh -N -R 127.0.0.1:1080`)을 열고 apt 명령에만 `-o Acquire::http(s)::Proxy=socks5h://127.0.0.1:1080`를 붙였다. 설치 뒤 터널을 닫았고, agx에 프록시 설정 파일은 남기지 않았다.
- agx 시계가 2000-01-01이라 맥북 시각으로 맞췄다(`date -u -s`). 시스템 시계만 바꿨으므로(RTC에 쓰지 않음) 재부팅하면 다시 2000년이 될 수 있다.
- 시계를 맞추자 우분투 정기 업데이트(`apt-daily`)가 바로 실행됐다(인터넷이 없어 실패로 끝남).
- `/usr/local/cuda/bin`은 PATH에 넣지 않았다.

### 12.4 전력·온도 측정

측정 후에는 매번 원래 모드(7번)로 되돌렸다. GPU 부하는 cuBLAS FP16 텐서 코어 행렬 곱(4096), CPU 부하는 8코어 `yes`. 실내, 사방이 트인 상태.

| 조건 | 시간 | 평균 | 최대 | 최고 온도 (GPU / CPU) | 팬 PWM | 비고 |
|---|---|---|---|---|---|---|
| 모드 7, 대기 | — | 약 2.9W | — | 35.5°C / 35.5°C | 0 | |
| MAXN, 대기 | 10초 | 2.9~3.3W | 3.7W | 35.5°C / 35.5°C | 0 | |
| MAXN, CPU 8코어 | 60초 | 13.9W | 14.2W | 43.0°C / 43.0°C | 0 | CPU 2265.6MHz |
| MAXN, GPU | 60초 | 39.1W | 41.5W | 58.0°C / 48.5°C | 77 | 9.89 TFLOPS |
| MAXN, GPU + CPU 8코어 | 60초 | 49.5W | 51.3W | 64.5°C / 58.5°C | 77 | |
| MAXN, GPU + CPU 8코어 | 15분 | 52.7W (평형 약 53.2W) | 53.9W | 72.0°C / 65.5°C | 120 (약 1,860rpm) | 10.09 TFLOPS |

15분 시험:
- 온도는 부하 시작 4~6분 뒤 평형에 이르렀다(GPU 71~72°C, CPU 64~65°C, Tdiode 67°C, 보드 57~58°C).
- GPU 1377MHz, CPU 2251MHz 이상이 끝까지 유지됐다(클럭 낮춤 없음).
- 85°C 넘으면 부하를 멈추는 안전장치는 작동하지 않았다.
- 부하를 멈추고 47초 뒤 3.5W, GPU 45.5°C.

모드 7에서 같은 GPU 부하는 5.00 TFLOPS(3초 시험)였다.

로그는 맥북 `~/agx-flash/logs/maxn-soak-20261201/`와 저장소 `measure/logs/maxn-soak-20261201/`에 있다. 시험 프로그램(`cuda_check.cu`, `gpu_burn.cu`, `maxn-soak.sh`)은 저장소 `measure/`에 있다.

### 12.5 연결 관련 확인

| 항목 | 결과 |
|---|---|
| USB-A 케이블 | 모두 충전 전용이었다(사용자 확인) |
| 지금 연결 | USB-C ↔ USB-C 케이블로 독 뒤 USB-C 포트 ↔ agx 앞면 포트. USB 3(5Gbps)로 동작 |
| 독 | Belkin Thunderbolt 3 Dock Plus (Belkin 표기 모델 F4U109), 맥북과 썬더볼트 3 · 40Gb/s |
| 독의 랜 | Realtek RTL8153(`0bda:8153`). 맥북에서 `en7`로 보이며, 독의 USB 컨트롤러 밑에 있다 |
| agx USB-C 포트 | port0 = device(지금 맥북 쪽 연결), port1 = host(비어 있음) |
| agx 커널 | RTL8152/8153 드라이버(`r8152`) 내장. 썬더볼트 기능 없음 |
| agx 자체 랜 `eth0` | 랜선 없음(`NO-CARRIER`) |

- 맥북이 독에 연결돼 있으면 독의 랜 칩과 agx가 같은 허브 밑의 맥북 장치가 된다. agx가 주인인 USB 장치는 없고(`lsusb`에 루트 허브만), agx에는 독 랜용 네트워크 장치가 생기지 않는다. 그래서 독을 거쳐 연결해도 agx는 맥북과만 통신한다.
- Belkin FAQ는 이 독이 썬더볼트가 아닌 USB-C 컴퓨터에서도 동작한다고 답한다. 테스트 운영체제로는 Windows·macOS만 들고, 리눅스 언급은 없다.

### 12.6 확인하지 못한 것

| 항목 | 상태 |
|---|---|
| agx 자체 랜(`eth0`)으로 인터넷 연결 | 미확인(랜선 없음) |
| agx port1을 독의 컴퓨터 쪽 포트에 연결해 agx가 독 랜을 쓰는 구성 | 미시험 |
| MAXN 설정이 재부팅 뒤 유지되는지 | 미확인 |
| DLA·PVA(CV)까지 쓰는 최대 전력 | 미측정(CV 레일 0W) |
| 개발자 키트 전체가 콘센트에서 쓰는 전력 | 미측정(모듈 레일만 측정) |

---

## 13. 추가 — 로컬 추론용 기본 환경 (2026-12-01 밤, 맥북 프로 ClaudeCode)

> §12 이후의 내용이다. 사용자 지시 "지워줘"(apt 캐시), "일단 환경만 구성해줘" 이후의 내용이다.
> 위 본문과 충돌하면 이 절(하단, 최신)이 우선한다.
> **비밀정보 없음.**
> 사용자 발언: "난 agx를 로컬 추론 기기로 사용할거야." 어떤 모델을 쓸지는 아직 정하지 않았다.

### 13.0 현재 상태 (한 줄)

모델 없이 기본 환경만 갖췄다. `/data` 폴더 구조, Docker와 NVIDIA 컨테이너 런타임, pip·venv가 들어 있다. cuDNN·TensorRT는 설치하지 않았고, agx 자체 인터넷은 없다.

### 13.1 저장 공간

eMMC 사용 내역(apt 캐시 정리 전, 사용 약 11.4GB):

| 종류 | 용량 | 주로 무엇인지 |
|---|---|---|
| 공유 라이브러리 (.so) | 4.26GB | CUDA 1.71GB, 우분투 시스템 1.78GB, 데스크톱 앱 0.47GB, NVIDIA 드라이버 0.30GB |
| 정적 라이브러리 (.a) | 1.94GB | CUDA 1.81GB |
| 기타 | 1.50GB | NVIDIA 업데이트 패키지 `/opt/ota_package` 535MB(이 중 Orin용 `t23x` 416MB) 등 |
| 설치 패키지 캐시 (.deb) | 1.34GB | CUDA 설치 때 받은 57개 |
| 펌웨어 | 0.69GB | |
| 그 밖의 종류 | 각 0.03~0.34GB | 실행 파일, 헤더, 파이썬, 아이콘, 문서, 커널, 글꼴 등 |

- 폴더 기준으로는 CUDA(`/usr/local/cuda-11.4`)가 3.9GB로 가장 크다. 데스크톱 앱 LibreOffice·Firefox·Thunderbird가 함께 설치돼 있고, 그래픽 데스크톱(`gdm`)이 켜져 있다.
- `/opt/ota_package`는 `nvidia-l4t-bootloader`, `nvidia-l4t-kernel`, `nvidia-l4t-xusb-firmware` 패키지 소속이다.
- 파일시스템은 5%(약 1.4GB)를 root 전용으로 예약해 두었다(`tune2fs`). 시스템 로그(journald) 크기 제한은 기본값이고, 현재 사용량은 32MB다.
- 사용자 지시로 apt 캐시를 지웠다(`sudo apt-get clean`). `/var/cache/apt/archives`가 1.4GB에서 8KB가 됐고, 지운 뒤에도 CUDA 시험 프로그램은 PASS였다.

### 13.2 `/data` 폴더 구조

| 경로 | 소유자 | 용도 |
|---|---|---|
| `/data/models` | subin | 모델 파일 |
| `/data/venv` | subin | 파이썬 가상환경 |
| `/data/cache` | subin | 캐시 |
| `/data/docker` | root (710) | Docker 데이터 경로 |

지금은 eMMC 위의 일반 폴더다.

### 13.3 설치한 패키지

| 패키지 | 버전 |
|---|---|
| `docker.io` | 26.1.3-0ubuntu1~20.04.1 |
| `nvidia-container` | 5.1.6-b5 (JetPack 구성 요소) |
| ├ `nvidia-container-toolkit` | 1.11.0~rc.1-1 |
| ├ `nvidia-docker2` | 2.11.0-1 |
| ├ `nvidia-container-runtime` | 3.9.0-1 |
| └ `libnvidia-container1` / `-tools` | 1.10.0-1 |
| `python3-pip` | 20.0.2 |
| `python3-venv` | 3.8.2 |

새 패키지 23개, 다운로드 62MB, 설치 후 약 282MB 증가. 기존 패키지 업그레이드·삭제는 0개였다. 설치 뒤 apt 캐시를 다시 지웠다.

### 13.4 Docker 설정

`/etc/docker/daemon.json` (원본은 `/etc/docker/daemon.json.orig`):

```json
{
    "data-root": "/data/docker",
    "default-runtime": "nvidia",
    "runtimes": {
        "nvidia": {
            "path": "nvidia-container-runtime",
            "runtimeArgs": []
        }
    }
}
```

- `docker info`: Docker Root Dir `/data/docker`, Default Runtime `nvidia`, Runtimes `nvidia runc io.containerd.runc.v2`, Storage Driver `overlay2`.
- 설치 직후 Docker가 처음 켜질 때 만든 `/var/lib/docker`(268KB, 이미지·컨테이너 0개)가 남아 있다. 지금은 쓰이지 않는다.
- NVIDIA 런타임 설정(`/etc/nvidia-container-runtime/config.toml`)은 `mode = "auto"`이고, 컨테이너에 넣는 파일 목록은 `l4t.csv` 하나뿐이다.

### 13.5 동작 확인

| 시험 | 결과 |
|---|---|
| `ubuntu:20.04` 컨테이너에서 `cuda_check` 실행 (옵션 없음) | 실패: `CUDA driver version is insufficient for CUDA runtime version` |
| 같은 시험에 `-e NVIDIA_VISIBLE_DEVICES=all` 추가 | **PASS** (Xavier 인식, 가용 27,666MiB, 벡터 덧셈 불일치 0) |
| `python3 -m pip --version` | pip 20.0.2 (python 3.8) |
| `python3 -m venv /data/venv/_check` | 동작함 (시험 후 삭제) |

시험에 쓴 `ubuntu:20.04` 이미지는 삭제했다(남은 이미지 0개).

### 13.6 이번 작업의 인터넷 경로

agx에 인터넷이 없어서 §12.3과 같은 방식을 썼다.

- apt: 맥북 역방향 SSH 터널(`ssh -N -R 127.0.0.1:1080`) + apt 명령에만 `-o Acquire::http(s)::Proxy=socks5h://127.0.0.1:1080`
- Docker 이미지 받기: 임시로 `/etc/systemd/system/docker.service.d/zz-temp-proxy.conf`에 `HTTP(S)_PROXY=socks5://127.0.0.1:1080`를 넣고 Docker를 재시작했다.
- 작업 뒤 터널을 닫고, Docker 임시 프록시 파일을 지우고, Docker를 재시작했다. apt·Docker에 남은 프록시 설정은 없다.

### 13.7 작업 후 저장 공간

사용 9.95GB, 남음 16.03GB(38% 사용). `/data/docker` 316KB.

### 13.8 하지 않은 것 · 확인하지 못한 것

| 항목 | 상태 |
|---|---|
| cuDNN · TensorRT | 설치 안 함(모델 종류 미정) |
| 모델 | 받지 않음 |
| Jetson용 컨테이너(`dustynv/...`, `l4t-...`) 실행 | 시험 안 함 |
| agx 자체 인터넷(`eth0`) | 없음(랜선 없음) |

---

## 14. 추가 — 팀 Xavier NX 기록으로 본 JetPack 5 라이브러리 한계 (2026-12-01 밤, 맥북 프로 ClaudeCode)

> §13 이후의 내용이다. 사용자 지시 "젯슨 자비에 nx와 관련된 내용을 확인 … 젯슨 자비에의 라이브러리 한계를 확인해", "초안을 만들어줘" 이후 작성했다.
> 위 본문과 충돌하면 이 절(하단, 최신)이 우선한다.
> **비밀정보 없음.**
> 출처는 두 곳이다.
> - **저장소**: GitHub `Lumiela/helpai`(공개)의 기능 브랜치. `main`에는 빈 README만 있다.
> - **일지**: 랩탑에 있는 작업일지 `2026_09_16 엣지 서버 작업 일지.md`(2026-12-01 기준 3,549행). 아래 "일지 N행"은 이 파일의 줄 번호이며, 인용한 줄은 모두 원문과 대조했다.

### 14.1 팀 Xavier NX 기기 (기록된 값)

| 항목 | 값 | 출처 |
|---|---|---|
| 보드 | Jetson Xavier NX 8GB 개발자 키트(중고, 모듈 P3668-0000, microSD 부팅) | 일지 15행 |
| 메모리 | 6,833MB 보임 | 저장소 `decision_model` `reports/2026-11-30_r3/jetson/run4_…/env.txt` |
| 운영체제 | JetPack 5.1.x, Jetson Linux R35.6.5, Ubuntu 20.04.6, 커널 5.10.216-tegra (JP 5.1.4 SD 이미지를 apt로 올림) | 일지 16행 |
| 전원 모드 | 2번 MODE_15W_6CORE (최고는 8번 20W_6CORE) | 저장소 `reports/2026-11-30_r3/jetson/RESOURCE_1201.md` |
| 호스트 파이썬 패키지 | torch 2.1.0a0+41361538.nv23.6 · torchvision 0.16.2 · ultralytics 8.4.198 · opencv 5.0.0.93 · numpy 1.24.4 | 일지 2688행 |
| 추론 컨테이너 | `dustynv/onnxruntime:r35.4.1`(10.4GB): Python 3.8.10, onnxruntime 1.16.1(TensorRT·CUDA·CPU 제공자), cuDNN 8.6, TensorRT 8.5.2 | 일지 3029행 |
| Docker | 26.1.3 / Compose 2.27.1 | 일지 111행 |

### 14.2 저장소 `helpai`에서 Xavier NX 관련 위치

| 브랜치 | 내용 |
|---|---|
| `decision_model` | 젯슨 런타임 호환성 `docs/08_젯슨_런타임_호환성.md`, 젯슨 GPU 실측 `manual/05`, 젯슨 최적화 `manual/09`, 측정 보고서 `reports/2026-11-30_r3/jetson/`(최적화 기록 `OPTIMIZATION_LOG.md`, 리소스 `RESOURCE_1201.md`), 결정 기록 `docs/06` §8 |
| `plug_agent` | 젯슨 배포 매뉴얼 `docs/02_젯슨_배포_매뉴얼.md` |
| `langgraph` | YOLO 계산을 젯슨 `crop-infer`로 넘기는 대역 `crop_monitor/src/crop_monitor/jetson_yolo.py` |
| `Height` | 젯슨용 스테레오 노트북 `stereo_jetson.ipynb` |
| `backend` | 젯슨 GPU 서버용 nginx 설정 `nginx/jetson-gpu-*.conf` |

### 14.3 라이브러리 한계 (팀 Xavier NX에서 기록된 것)

| 분야 | 한계 | 팀이 한 대응 | 출처 |
|---|---|---|---|
| 플랫폼 | JetPack 5.1.x가 마지막(CUDA 11.4 · TensorRT 8.5 · Ubuntu 20.04) | — | 저장소 `docs/01` 36행 |
| Python | JetPack 5용 NVIDIA 휠(PyTorch·onnxruntime-gpu)은 Python 3.8. 3.10 이상이 필요한 `laya` 패키지를 못 써서 ONNX로만 실행 | 코드 사본에 `from __future__ import annotations` | 저장소 `docs/01` 37행, `docs/06` §8, 일지 2712행 |
| PyTorch | NVIDIA 빌드 torch 2.1.0a0(nv23.6). torchvision은 소스 빌드(0.16.2) | ultralytics 8.4.198 | 일지 2688행 |
| onnxruntime-gpu 설치 | 휠을 못 넣음: Jetson Zoo는 봇 확인 화면, `pypi.jetson-ai-lab.io/jp5/cu114`는 404 | `dustynv/onnxruntime:r35.4.1` 컨테이너(받기 1,064초). 이 이미지의 JetPack 5 태그는 r35.2.1·r35.3.1·r35.4.1 세 개뿐(모두 2023년) | 일지 3027·3029·3045행 |
| onnxruntime 1.16.1 — 형식 | IR 9까지만 읽음(opset은 19까지). torch 2.11이 만든 IR 10·opset 18 모델을 못 엶. opset 18 LayerNormalization에서 `ReduceMean axes` 오류 | opset 17 · IR 9로 다시 내보냄(`2026-11-30_r3-op17`) | 일지 3044행, 저장소 `docs/08` §0~§2 |
| onnxruntime 1.16.1 — 최적화 | CUDA 그래프 최적화 extended·all에서 세그폴트. `AttentionFusion` 하나만 끄면 정상. 1.19.0에서 조건 추가로 수정 | 최적화 끄고 운영. basic은 되지만 전체 모델에서 빠르지 않음 | 일지 3305·3307·3312·3364행, 저장소 `OPTIMIZATION_LOG.md` #9 |
| TensorRT 8.5.2 | 8.5·8.6의 ONNX 파서가 `Shape`의 `start`·`end`를 읽지 않음(10.0부터 읽음). 엔진 만들기 전 `fillLayer.cpp` 오류로 세그폴트 | 적용 안 함. 그래프를 `Shape`+`Gather`/`Slice`로 바꾸거나 TensorRT 10(JetPack 6) 필요 | 일지 3416·3417·3422행, 저장소 `OPTIMIZATION_LOG.md` #9d |
| TensorRT 8.5 — 정밀도 | Xavier NX · TRT 8.5에서 FP16 LayerNorm 넘침 보고 | 일치율로 확인하기로 함 | 저장소 `docs/08` §6-7·§7-5 |
| 컨테이너 | 컨테이너 uid 1000에 GPU 장치 그룹이 없어 `NvRmMemInitNvmap … Permission denied` → `CUDA failure 801`. 이미지 안 `python`은 2.7, `/etc/nv_tegra_release` 없음 | `--group-add 44`(video) 또는 `--runtime nvidia`, `python`→`python3` 연결, 릴리스 파일 읽기 전용 연결 | 일지 3224·3252행, 저장소 `docs/08` §6-6 |
| 메모리 (8GB 공유) | GPU 할당 실패(870MiB, NvMap 오류 12)가 사용 가능 메모리가 아니라 빈 메모리(MemFree)에 따라 달라짐. MemFree 3.2~3.3GB에서 실패, 3.8GB 이상에서 성공 | 사진 축소, 작업 전 페이지 캐시 비우기 | 일지 2726·2727·2929행 |
| 메모리 — 모델 함께 올리기 | 결정 모델을 올린 상태에서 잎·생장 추론이 `503 memory low` | 결정 모델만 GPU, 나머지는 CPU(잎 약 4배, 생장 약 3배 느림) | 일지 3087·3088·3193행 |
| 메모리 — 시험 | 운영 모델 옆에서 TensorRT 전체 모델 시험 컨테이너가 `--memory 2400m` 한도로 정리됨(137) | — | 일지 3391행 |
| 저장장치 | 운영체제를 NVMe로 옮기려면 리눅스 호스트 PC에서 플래시 필요(WSL2는 외부 저장장치 플래시 미지원). SD 사용률 90%(남은 6.0GB)까지 참 | SD 스왑 파일 16GB → 4GB로 줄임 | 일지 427·3280·3542행 |

### 14.4 팀 Xavier NX와 agx 비교 (값만)

| 항목 | 팀 Xavier NX | agx (이 문서 §11~§13) |
|---|---|---|
| Jetson Linux | R35.6.5 | R35.6.5 |
| Python | 3.8.10 | 3.8.10 |
| CUDA | 11.4 | 11.4 (`nvcc` V11.4.315) |
| cuDNN · TensorRT | 8.6 · 8.5.2 | 설치 안 함 |
| onnxruntime | 1.16.1 (컨테이너) | 설치 안 함 |
| Docker | 26.1.3 | 26.1.3 |
| 메모리 | 6,833MB | 30,990MB |
| 저장장치 | microSD 58GB (일지 3208행) | eMMC 28GB |
| 전원 모드 | 15W_6CORE | 15W_DESKTOP (MAXN 시험함) |

### 14.5 agx에 주는 의미 (작성자 해석, 사용자 승인으로 기록)

> 아래는 14.3·14.4를 보고 작성자가 해석한 것이다. agx에서 직접 재현해 확인한 것은 아니다.

- **14.3의 메모리·저장장치를 뺀 나머지 한계는 agx에도 그대로 해당한다.** 플랫폼, Python, PyTorch, onnxruntime-gpu 설치, onnxruntime 1.16.1의 형식·최적화, TensorRT 8.5.2, 컨테이너가 이에 속한다. agx가 팀 Xavier NX와 같은 Jetson Linux R35.6.5, CUDA 11.4, Python 3.8이기 때문이다. agx에 cuDNN·TensorRT를 넣으면 같은 판(8.6, 8.5.2)이 들어온다.
- **메모리 문제는 agx에서 크게 줄어든다.** 메모리가 32GB라 여러 모델을 함께 GPU에 올릴 여유가 있다. 다만 빈 메모리(MemFree) 기준으로 GPU 할당이 실패하는 동작은 플랫폼 동작이라, agx에서 완전히 사라진다고 단정할 수는 없다.
- **추론 소프트웨어는 처음부터 JetPack 5에서 돌아가는 판으로 고른다.** 예를 들어 ONNX 모델은 opset 17 · IR 9로 내보내고, Jetson용 컨테이너는 r35 태그를 쓴다.

---

## 15. 추가 — stable-diffusion.cpp로 Anima 이미지 생성 시험 (2026-12-02 새벽, 맥북 프로 ClaudeCode)

> §14 이후의 내용이다. 사용자 지시 "스테이블 디퓨전을 시도해봐", "오류 생기면 수정하고 완료되면 아무 이미지나 생성해서 테스트해봐. 결과는 저장소에 기록해. 나한테 초안 검사받을 필요 없어." 에 따라 초안 확인 없이 기록했다.
> 위 본문과 충돌하면 이 절(하단, 최신)이 우선한다.
> **비밀정보 없음.**
> 시각은 한국 시간이다. agx의 로그·`meta.txt`는 UTC로 찍혀 있다(9시간 차이).
> §15.0~§15.8의 측정은 전원 모드를 바꾸지 않고 7번(MODE_15W_DESKTOP, GPU 최대 675MHz)에서 했다. MAXN에서의 측정은 §15.9에 있다.

### 15.0 결과 (한 줄)

agx(JetPack 5 · CUDA 11.4)에서 `stable-diffusion.cpp`를 CUDA로 빌드해 Anima로 이미지를 생성했다. 빌드 오류 1건은 호환 헤더로 고쳤다. `--type f16` 옵션을 주면 512×512 · 20스텝 한 장이 약 100초, 1024×1024 · 30스텝 한 장이 약 13분 18초 걸린다.

### 15.1 배경 (조사한 것)

| 항목 | 내용 | 출처 |
|---|---|---|
| Anima | CircleStone Labs의 애니메이션·일러스트용 이미지 생성 모델. NVIDIA Cosmos-Predict2-2B 구조, 텍스트 인코더 Qwen3-0.6B, VAE는 Qwen-Image VAE | [모델 카드](https://huggingface.co/circlestone-labs/Anima/blob/main/README.md), [Diffusers 문서](https://huggingface.co/docs/diffusers/main/api/pipelines/anima) |
| ComfyUI 요구 사항 | `requires-python = ">=3.10"`(0.47.0의 `pyproject.toml`), README에 "torch 2.7 is minimally supported" | ComfyUI 저장소 |
| agx | Python 3.8.10. JetPack 5용 NVIDIA PyTorch는 2.1(§14.3) | 이 문서 §13·§14 |
| stable-diffusion.cpp | C/C++ 구현(ggml 사용). Anima 문서 `docs/models/anima.md`가 있고, 첫 문서 커밋은 2026-03-01 | [저장소](https://github.com/leejet/stable-diffusion.cpp) |

ComfyUI는 agx에 설치를 시도하지 않았다.

### 15.2 받은 것 · 설치한 것

인터넷은 §12.3과 같은 방식(맥북 역방향 SSH 터널 `-R 127.0.0.1:1080`, 명령마다 SOCKS 프록시 지정)을 썼고, 작업 뒤 닫았다.

| 항목 | 내용 | 위치 (agx) |
|---|---|---|
| `curl` | 7.68.0, apt로 설치 | 시스템 |
| CMake | 4.5.1, Kitware GitHub 배포판 `cmake-4.5.1-linux-aarch64.tar.gz`. 배포 SHA-256과 일치 확인. (apt의 CMake는 3.16.3인데 ggml의 CUDA 빌드는 3.18 이상을 요구) | `/data/tools/cmake` |
| 소스 | `leejet/stable-diffusion.cpp` 커밋 `2d043b1`(2026-12-01), 하위 모듈은 `ggml` `e9e6fe2`만 받음 | `/data/src/stable-diffusion.cpp` |
| 모델 | `circlestone-labs/Anima`의 `split_files`에서 3개. 받는 데 10분 41초 | `/data/models/anima` |

모델 파일(Hugging Face에 기록된 SHA-256과 일치 확인):

```
bd43b7cffe1ed1153d9c41e7beb2f18cb1273eafbaa3af3edd6a173dc90a006e  anima-base-v1.0.safetensors   4,182,218,328 B
cd2a512003e2f9f3cd3c32a9c3573f820bb28c940f73c57b1ddaa983d9223eba  qwen_3_06b_base.safetensors   1,192,135,096 B
a70580f0213e67967ee9c95f05bb400e8fb08307e017a924bf3441223e023d1f  qwen_image_vae.safetensors      253,806,246 B
```

### 15.3 빌드

환경: gcc 9.4.0, `nvcc` 11.4 (V11.4.315), 4코어(`-j4`).

```bash
export PATH=/data/tools/cmake/bin:/usr/local/cuda/bin:$PATH
cd /data/src/stable-diffusion.cpp
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release -DSD_CUDA=ON -DSD_CUDA_CUTLASS_PATH:PATH= \
      -DCMAKE_CUDA_ARCHITECTURES=72 -DSD_WEBP=OFF -DSD_WEBM=OFF
cmake --build build --target sd-cli -j4
```

- `-DSD_CUDA_CUTLASS_PATH:PATH=`(비움)은 저장소 `docs/build.md`에 나온 "CUTLASS 없이 빌드" 구성이다.
- `pnpm`이 없어 서버 웹 화면 빌드는 꺼졌다(CMake 경고). `sd-cli` 대상만 빌드했다.

| 단계 | 시각 | 결과 |
|---|---|---|
| 1차 빌드 | 00:39 ~ 01:15 (36분 28초) | `ggml-cuda`(CUDA 소스 74개)까지 성공. `sd-cuda`에서 오류 1건으로 멈춤 |
| `sd-cuda` 다시 빌드(수정 뒤) | 1분 5초 | 오류 0 |
| 나머지 빌드 | 01:18 ~ 02:19 (61분 23초) | 성공. `build/bin/sd-cli` 229,849,144 B |

**오류와 수정**

- 오류: `src/core/cuda/bf16.cu(133): error: identifier "__float22bfloat162_rn" is undefined`
- 원인: CUDA 11.4의 `cuda_bf16.h`는 `__float22bfloat162_rn` 등을 `__CUDA_ARCH__ >= 800`일 때만 선언한다(헤더 316행의 `#if`). Xavier는 `sm_72`다.
- 수정(agx의 소스에만 적용, 상위 저장소에는 보내지 않음):
  1. 호환 헤더 [`anima/cuda114_sm72_compat.h`](anima/cuda114_sm72_compat.h)를 `src/core/cuda/`에 추가. 같은 헤더가 모든 아키텍처에 제공하는 `__floats2bfloat162_rn`, `__low2float`, `__high2float`로 `__float22bfloat162_rn`, `__bfloat1622float2`, `__low2bfloat16`, `__high2bfloat16`를 정의한다.
  2. `src/core/cuda/CMakeLists.txt`에 2줄 추가([`anima/sd-cuda-cmake.patch`](anima/sd-cuda-cmake.patch)): `sd-cuda` 대상에만 `--pre-include`로 위 헤더를 넣는다. `ggml` 쪽은 건드리지 않았다.

빌드 뒤 `sd-cli --list-devices` 출력: `CUDA0  Xavier` (compute capability 7.2, VRAM 30990 MiB), `CPU`.

### 15.4 생성 시험

공통: 모델 `anima-base-v1.0`, 샘플러 euler, 시드 42, 전원 모드 7. 실행 스크립트 [`anima/anima-run.sh`](anima/anima-run.sh).

| # | 크기 · 스텝 · CFG | 가중치 옵션 | 스텝당 | 샘플링 | VAE 디코드 | 전체 | 메모리 최대(tegrastats RAM) | 전력(부하 평균/최대) | 최고 온도 GPU/CPU |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 512×512 · 20 · 6.0 | 없음(파일 그대로) | 16.56초 | 334.4초 | 8.3초 | **350.0초** | 7,918MB | 14.5W / 15.6W | 51.5 / 49.5°C |
| 2 | 512×512 · 20 · 6.0 | `--type f16` | 4.05초 | 84.9초 | 8.1초 | **99.9초** | 8,559MB | 14.0W / 15.1W | 51.0 / 50.0°C |
| 3 | 1024×1024 · 30 · 4.5 | `--type f16` | 25.10초 | 757.4초 | 33.0초 | **797.7초** | 12,266MB | 14.0W / 16.2W | 52.0 / 51.0°C |

- 프롬프트 1·2: `a lovely cat holding a sign says 'anima.cpp'` (저장소 `docs/models/anima.md`의 예제와 같은 프롬프트·설정)
- 프롬프트 3: `masterpiece, best quality, scenery, no humans, mountain lake at sunrise, cherry blossoms, reflection on water, soft lighting, detailed background` / 부정 프롬프트 `worst quality, low quality, blurry, jpeg artifacts`
- 세 번 모두 샘플링 동안 GPU 사용률 평균 98~99%, GPU 클럭 675MHz(모드 7의 상한).
- 전력은 모듈 전원 레일 합계다(§12와 같은 기준).

| 1 (옵션 없음) | 2 (`--type f16`) |
|---|---|
| ![run1](anima/outputs/run1_512_20step.png) | ![run2](anima/outputs/run2_512_20step_f16.png) |

3 (1024×1024):

![run3](anima/outputs/run3_1024_30step_f16.png)

### 15.5 `--type f16`으로 빨라진 이유 (코드에서 확인한 것)

- 모델 파일 3개의 가중치는 모두 BF16이다(safetensors 헤더의 `dtype`으로 확인: 본체 685개, 텍스트 인코더 310개, VAE 194개 텐서가 전부 `BF16`).
- `ggml/src/ggml-cuda/ggml-cuda.cu`의 `ggml_cuda_mul_mat_cublas`에, 가중치가 BF16이고 `fast_bf16_hardware_available(cc)`가 아니면 NVIDIA GPU에서 계산 형식을 `GGML_TYPE_F32`로 바꾸는 분기가 있다. 가중치가 F16이면 `fast_fp16_hardware_available(cc)`일 때 F16으로 계산한다.
- `--type f16`은 가중치를 읽을 때 F16으로 바꾼다. 이 옵션으로 스텝당 16.56초가 4.05초가 됐다(시험 1 → 2). 두 그림은 눈으로 보기에 거의 같다.

### 15.6 작업 뒤 상태

| 항목 | 상태 |
|---|---|
| 터널 | 닫음. apt · Docker · git에 남은 프록시 설정 없음 |
| 전원 모드 | 7 (바꾸지 않음) |
| 저장 공간 | 사용 16.87GB, 남음 9.11GB(65% 사용). 모델 5.3GB, 소스+빌드 1.7GB, CMake 133MB |
| 메모리 | 실행 뒤 `sd-cli`가 없는 상태에서 `free`의 used 4,556MB(실행 전 958MB), available 25,994MB(실행 전 29,592MB). 원인은 확인하지 않았다 |
| apt 캐시 | 지움 |

### 15.7 저장소에 넣은 파일 (`anima/`)

| 파일 | 내용 |
|---|---|
| `cuda114_sm72_compat.h` | 호환 헤더(agx의 `src/core/cuda/`에 넣은 것과 같음) |
| `sd-cuda-cmake.patch` | `src/core/cuda/CMakeLists.txt` 변경(`git diff`) |
| `anima-run.sh` | 생성 + tegrastats 기록 스크립트. 추가 옵션은 `EXTRA` 환경변수 |
| `outputs/run*.png` | 생성한 이미지 3장(agx 원본과 SHA-256 일치) |
| `logs/run*.log` · `.meta.txt` · `.tegrastats.log` | `sd-cli -v` 로그, 시작·끝 시각, 초 단위 tegrastats |

모델 카드에 따르면 Anima 모델은 비상업 라이선스이고, 그 제한은 생성한 이미지에는 적용되지 않는다.

### 15.8 하지 않은 것 · 확인하지 못한 것

| 항목 | 상태 |
|---|---|
| MAXN(전원 모드 0)에서의 속도 | 2026-12-02 아침에 측정함 → §15.9 |
| 서버(`sd-server`)·웹 화면 | 빌드 안 함 |
| CUTLASS 확장, `--sage-attn` | 끄고 빌드함 / 시험 안 함 |
| GGUF 양자화판, Anima Turbo 등 다른 파일 | 시험 안 함 |
| 다른 샘플러·해상도, LoRA | 시험 안 함 |
| 호환 헤더가 다른 모델·연산에서도 맞게 동작하는지 | 미확인(Anima 3회 생성으로만 확인) |
| 긴 시간 연속 생성 | 미확인 |

### 15.9 추가 — MAXN 전원 모드에서의 속도 (2026-12-02 아침)

> 사용자 지시 "측정해", "추가해서 푸시" 에 따라 기록했다.

방법: agx에서 root 서비스로 [`anima/anima-maxn.sh`](anima/anima-maxn.sh)를 실행했다. 원래 전원 모드를 기록하고 → `nvpmodel -m 0`(MAXN) → §15.4의 시험 2·3과 같은 설정으로 2회 생성 → 원래 모드로 복구한다. 어느 온도 센서든 85°C를 넘으면 `sd-cli`를 멈추는 안전장치를 넣었고, 작동하지 않았다.

| 설정 (`--type f16`) | 전원 모드 | 스텝당 | 샘플링 | VAE 디코드 | 전체 | 메모리 최대 | 전력(부하 평균/최대) | GPU 레일 평균 | 최고 온도 GPU/CPU |
|---|---|---|---|---|---|---|---|---|---|
| 512×512 · 20스텝 · CFG 6.0 | 7 (시험 2) | 4.05초 | 84.9초 | 8.1초 | 99.9초 | 8,559MB | 14.0W / 15.1W | 6.2W | 51.0 / 50.0°C |
| 512×512 · 20스텝 · CFG 6.0 | **0 MAXN** (시험 4) | **2.17초** | 45.8초 | 4.3초 | **57.3초** | 8,960MB | 34.6W / 37.0W | 21.8W | 49.5 / 45.0°C |
| 1024×1024 · 30스텝 · CFG 4.5 | 7 (시험 3) | 25.10초 | 757.4초 | 33.0초 | 797.7초 | 12,266MB | 14.0W / 16.2W | 6.8W | 52.0 / 51.0°C |
| 1024×1024 · 30스텝 · CFG 4.5 | **0 MAXN** (시험 5) | **13.12초** | 396.3초 | 17.2초 | **420.9초** | 12,708MB | 36.8W / 39.0W | 25.0W | 62.0 / 54.0°C |

- 시험 4는 09:38:11 ~ 09:39:09, 시험 5는 09:39:13 ~ 09:46:14에 했다.
- MAXN에서 GPU 클럭은 1377MHz였고, 샘플링 동안 GPU 사용률은 평균 98~99%였다.
- 전체 시간 기준으로 MAXN이 512×512에서 1.74배, 1024×1024에서 1.90배 빠르다(계산값).
- 한 장당 에너지를 부하 구간 평균 전력 × 전체 시간으로 어림하면, 512×512는 모드 7 약 1.40kJ · MAXN 약 1.98kJ, 1024×1024는 모드 7 약 11.2kJ · MAXN 약 15.5kJ다(계산값).
- 생성된 PNG는 모드 7의 것과 SHA-256이 같다(시험 4 = 시험 2 `a49adbff…`, 시험 5 = 시험 3 `62b3bd6a…`). 그래서 이미지는 저장소에 다시 넣지 않았다.
- 측정 뒤 전원 모드 7, 코어 0-3, GPU 최대 675.75MHz로 돌아온 것을 확인했다.

저장소에 추가한 파일: `anima/anima-maxn.sh`, `anima/logs/run4_512_20step_f16_maxn.*`, `anima/logs/run5_1024_30step_f16_maxn.*`, `anima/logs/maxn.status`(agx의 `/data/outputs/anima/`에 있는 것과 같음).
