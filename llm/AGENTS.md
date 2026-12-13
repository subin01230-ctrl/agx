# AGX LLM 릴리스

AGX LLM의 새 앱 버전을 만들 때는 같은 작업에서 GitHub 게시까지 완료한다. 사용자는 버전마다 별도 요청 없이 게시하도록 지정했다.

1. 해당 버전의 앱을 빌드하고 테스트한다. Apple Silicon용 앱을 `AGX-LLM-macOS-arm64.zip`으로 묶고 압축을 푼 앱의 버전과 서명을 확인한다.
2. 해당 버전의 소스와 `llm/README.md`의 다운로드 링크를 `subin01230-ctrl/agx`의 `main`에 올린다.
3. 게시한 커밋에 `agx-llm-v<버전>` 태그로 GitHub 릴리스를 만들고 ZIP을 첨부한다. 공개된 ZIP을 다시 내려받아 검증한 파일과 비교한 뒤 사용자에게 다운로드 링크를 전달한다.
