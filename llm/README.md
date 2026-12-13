# 맥북에서 agx의 llama 서버 쓰기

agx에서 돌아가는 llama.cpp 서버(Qwen3-14B)를 맥북에서 SSH 터널로 불러 쓰는 방법이다. 서버는 agx 안쪽 주소(`127.0.0.1:8080`)에서만 접속을 받으므로, 맥북의 `localhost:8080`을 SSH로 agx에 이어 붙여서 쓴다.

## Mac 앱으로 쓰기

[Apple Silicon용 앱 ZIP 다운로드 (1.2.0)](https://github.com/subin01230-ctrl/agx/releases/download/agx-llm-v1.2.0/AGX-LLM-macOS-arm64.zip)

ZIP을 풀어 Finder에서 **AGX LLM.app**을 열고 **Tailscale → AGX 연결**을 누른다. USB 케이블로 연결했다면 **USB**를 고른다. Tailscale 연결은 기기 이름 `agx`를 사용한다. 이름이 다른 경우 맥의 `~/.ssh/config`에서 `Host agx`의 `HostName`을 해당 기기의 주소로 지정한다. 앱은 이 맥의 SSH 키와 `agx.local`로 등록된 호스트 키를 사용한다. SSH가 연결되고 서버가 꺼져 있으면 **서버 시작** 버튼이 나타난다.

- **채팅** 입력창에 웹페이지 URL을 그대로 보내면 맥에서 본문을 읽어 Qwen3에 전달한다. 주소만 보내면 한국어로 요약하고, 주소와 질문을 함께 보내면 해당 본문을 근거로 답한다. 새 대화와 대화 기록은 내장 llama.cpp 채팅 화면에서 관리한다.
- **검색·요약**에 일반 질문을 입력하면 웹에서 자료를 찾는다. **검색어 또는 URL**에 주소를 넣으면 해당 페이지를 직접 읽는다. 질문을 비워 두면 페이지를 요약한다. 결과 아래의 출처 제목을 누르면 원문이 열린다.
- 1.1.0의 URL 요약은 기본으로 **같은 사이트의 하위 문서도 읽기**를 켠다. 입력한 페이지의 목차와 본문 링크 중 질문과 관련 있는 문서를 우선해 한 단계 아래까지 최대 4개를 추가로 읽는다. 전체 발췌 한도는 9,000자이며, 출처에는 실제로 읽은 문서가 표시된다. 입력한 페이지만 보려면 이 옵션을 끈다.
- **연결 도구 → API 주소 복사**로 다른 앱에 넣을 주소를 얻는다. 맥에서 8080을 쓰고 있으면 앱은 18080~18082 중 빈 포트를 쓴다. 내장 채팅 기록은 로컬 포트별로 저장된다.
- **연결 해제** 또는 앱 종료 시 앱이 연 SSH 터널이 닫힌다. AGX의 모델 서버는 계속 실행된다.

앱을 다시 빌드하려면 이 폴더의 [build-gui.command](build-gui.command)를 더블클릭한다. macOS 14 이상과 Xcode Command Line Tools가 필요하다. 검색·요약은 맥의 `/usr/bin/python3`을 사용한다.

URL은 `https://` 또는 `http://`를 포함해 한 번에 3개까지 보낼 수 있다. 맥에서 로그인 없이 열리는 HTML·텍스트 페이지를 지원한다. HTML의 본문이 비어 있고 자바스크립트가 있는 페이지는 맥의 WebKit으로 열어 본문이 나타날 때까지 기다린다. 긴 페이지에서는 질문에 맞는 부분을 발췌한다. PDF나 접속 확인이 필요한 페이지를 보내면 읽을 수 없는 이유가 표시된다.

### 사용 기록 (Mac 앱 1.2.0)

사이드바의 **사용 기록**에서 내장 채팅 요청, 검색·요약, URL 요약의 시작 시각과 소요 시간, 완료·중단·실패 상태를 확인할 수 있다. 채팅은 요청 시작부터 답변 스트림 종료까지, 검색·요약은 웹 자료 수집부터 모델 답변 수신까지 잰다.

작업 중에는 SSH로 AGX의 센서를 약 1초마다 읽는다. CPU·GPU 온도는 각각 최고값을 표시한다. 최대 RAM은 리눅스의 `MemTotal − MemAvailable` 기준으로 AGX 전체에서 사용한 양이다. 전력은 Xavier의 GPU·CPU·SOC·CV·VDDRQ·SYS5V 여섯 레일에서 읽은 전압과 전류를 곱해 합산한다. 함께 실행 중인 다른 작업의 사용량도 포함된다. [NVIDIA의 AGX Xavier 전력 레일 설명](https://docs.nvidia.com/jetson/archives/r35.6.0/DeveloperGuide/SD/PlatformPowerAndPerformance/JetsonXavierNxSeriesAndJetsonAgxXavierSeries.html)

평균 전력(W)과 전력량(Wh)은 연속된 전력 표본 사이의 시간을 사용해 계산한다. 화면에는 실제로 전력을 관측한 시간도 표시한다. 너무 짧은 작업이나 전력 센서 읽기 권한이 없는 환경에서는 일부 값이 `—`로 표시된다. 센서 파일이 관리자 전용이면 비대화식 `sudo -n /bin/cat`으로 해당 파일만 읽는다.

**기록 파일 보기**를 누르면 맥의 `~/Library/Application Support/AGX LLM/Usage/`에서 해당 작업의 JSON 요약과 CSV 시계열을 찾을 수 있다. 파일에는 작업 종류·연결 방식·시각·측정값을 저장한다. 앱이 예기치 않게 종료되면 마지막으로 저장한 표본까지 남으며, 다음 실행에서 해당 작업은 ‘종료 미확인’으로 표시된다.

## agx 쪽 구성

| 항목 | 값 |
|---|---|
| llama.cpp | `/data/src/llama.cpp` (커밋 e3473aa, CUDA 11.4·sm_72 빌드) |
| 모델 | `/data/models/qwen3/Qwen3-14B-Q4_K_M.gguf` (Qwen 공식 저장소, SHA-256 `500a8806…6b81f0`) |
| 서버 주소 | `127.0.0.1:8080` (agx 안에서만 접속 가능) |
| 서버 기록 | `/data/outputs/llm/server.log` |

서버가 꺼져 있으면 agx에서 다음 명령으로 켠다. 모델을 GPU에 모두 올리는 데 약 11초 걸린다.

```bash
cd /data/outputs/llm && nohup /data/src/llama.cpp/build/bin/llama-server -m /data/models/qwen3/Qwen3-14B-Q4_K_M.gguf -ngl 99 -c 16384 --jinja --host 127.0.0.1 --port 8080 > server.log 2>&1 &
```

켜졌는지는 agx에서 `curl -s 127.0.0.1:8080/health`로 확인한다. `{"status":"ok"}`가 나오면 정상이다.

## 1. 맥북에서 터널 열기

맥북 터미널에서 다음 명령을 실행하고, 쓰는 동안 그 창을 열어 둔다. 끝낼 때는 Ctrl+C를 누른다.

```bash
ssh -N -o HostKeyAlias=agx.local -L 8080:127.0.0.1:8080 subin@agx
```

Tailscale로 접속이 안 되면 주소를 USB 쪽 `subin@192.168.55.1`로 바꿔서 같은 명령을 쓴다.

## 2. 쓰는 방법

### 웹 채팅 화면

브라우저에서 `http://localhost:8080`을 연다. llama.cpp에 들어 있는 채팅 화면이 나온다.

### API

OpenAI와 같은 형식이다. OpenAI 형식을 받는 앱이나 코드에는 주소를 `http://localhost:8080/v1`로 넣는다. 서버에 API 키를 걸지 않았으므로 키 칸에는 아무 값이나 넣으면 된다.

```bash
curl -s localhost:8080/v1/chat/completions -H 'Content-Type: application/json' -d '{"messages":[{"role":"user","content":"한 문장으로 자기소개 해줘. /no_think"}],"max_tokens":80}'
```

질문 끝의 `/no_think`는 Qwen3가 생각 과정을 건너뛰고 바로 답하게 한다.

### 검색·요약 스크립트

이 폴더의 `agx-search.py`는 기본 서버 주소로 `http://127.0.0.1:8080`을 쓴다. 터널이 열려 있으면 맥북에서도 주소를 고치지 않고 돌릴 수 있다.

```bash
python3 agx-search.py "도메인 네임 시스템은 어떻게 동작하나?" "도메인 네임 시스템"
```

#### 입출력 제한

| 항목 | 값 |
|---|---|
| 검색 결과 자료 | 최대 3개, 자료 하나에 3,000자까지 (긴 글은 질문에 맞는 부분을 발췌) |
| URL 직접 읽기 | 최대 3개, 전체 9,000자를 URL 수로 나눠 씀 (URL 하나면 9,000자) |
| 답의 최대 길이 | 2,000토큰 |
| 서버 문맥 | 16,384토큰 (서버 실행 옵션 `-c 16384`) |

Mac 앱 1.0.1에서는 **검색·요약 → 최대 답변 길이**에 원하는 토큰 수를 입력한다. 기본값은 2,000이며, 앱을 시작할 때 환경 변수 `AGX_MAX_TOKENS`가 설정되어 있으면 그 값이 표시된다. 명령줄에서는 같은 환경 변수로 답의 최대 길이를 바꾼다. MAXN에서 생성 속도가 초당 약 7토큰이므로 2,000토큰을 다 쓰면 4분 반쯤 걸린다.

```bash
AGX_MAX_TOKENS=1000 python3 agx-search.py "도메인 네임 시스템은 어떻게 동작하나?" "도메인 네임 시스템"
```

## 3. 확인 결과 (2026-12-13)

터널을 거쳐 다음을 확인했다. agx 전원 모드는 15W였다.

| 확인 | 결과 |
|---|---|
| `/health` | `{"status":"ok"}` |
| `/v1/models` | `/data/models/qwen3/Qwen3-14B-Q4_K_M.gguf` |
| `/v1/chat/completions` | 짧은 답 35토큰, 초당 5.01토큰 |
| 웹 화면 `/` | 200, `text/html` |

웹 화면은 curl로 헤더 없이 요청했을 때 415였고, `Accept: text/html`과 `Accept-Encoding: gzip`을 함께 붙이자 200이었다. 브라우저는 이 두 값을 보내므로 브라우저로 열 때는 문제가 없다. 어느 헤더가 필요한지는 따로 시험하지 않았다.

Mac 앱의 연결 코드로 Tailscale과 USB 터널을 각각 확인했다. 8080을 이미 쓰는 상태에서 USB 터널이 18080으로 열렸고, 내장 채팅 화면에서 보낸 질문에 답이 표시됐다. 검색·요약은 맥의 Python 3.9.6에서 위키백과 자료 3개로 출처가 붙은 답을 생성했다. 서버 시작은 로컬 모의 환경에서 확인했다.
