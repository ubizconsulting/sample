# Garmin × Meta Muse

```
워치 앱 / 워치페이스 ──(폰의 Garmin Connect)──▶ relay ◀──(커스텀 커넥터)── Meta Muse
```

Muse 에이전트를 밖에서 직접 호출하는 공개 API가 알려져 있지 않아, 시계가 `relay`에 질문을 남기고
Muse가 커넥터로 읽어 답변을 적는 구조입니다. **Muse가 relay를 확인해야 답변이 옵니다.**

- `watch-app/` 준비된 질문 3개 중 하나를 보내고 답변을 표시 (화면이 떠 있는 동안 10초마다 확인)
- `watch-face/` 시각, 날짜, Muse가 정한 한 줄 (약 5분마다 갱신)
- `relay/` 중계 서버 (Node 20 이상, 외부 패키지 없음)

## 1. 중계 서버

토큰은 두 개를 서로 다르게 만듭니다 (`openssl rand -hex 32`).

| 환경 변수 | 내용 |
|---|---|
| `WATCH_TOKEN` | 시계용 토큰 |
| `MUSE_TOKEN` | Muse용 토큰 |
| `PUBLIC_URL` | 외부 HTTPS 주소 |
| `DATA_FILE` | 저장 파일 (기본 `./data.json`) |
| `PORT` | 기본 `8787` |

`cd relay && npm start`로 실행하고, 유효한 HTTPS 인증서가 있는 주소로 공개합니다.
파일에 저장하므로 디스크가 유지되는 서버에서 인스턴스 하나로 실행하세요. 서버리스에는 맞지 않습니다.
한 사람용이라 사용자 구분이 없습니다. 여러 사람에게 배포하려면 사용자별 토큰과 저장소가 필요합니다.

## 2. Muse 연결

Muse 채팅에서 요청합니다.

> `https://<PUBLIC_URL>/llms.txt`를 읽고 커스텀 커넥터를 만들어 줘. 인증은 Bearer 토큰이야.

`MUSE_TOKEN`은 채팅에 쓰지 말고 Muse의 보안 자격 증명 입력란에 넣으세요.
이어서 "시계 요청을 확인해서 답해 줘"라고 시험합니다. 자동으로 주기 확인이 되는지는 확인되지 않았습니다.

## 3. 시계

1. VS Code에 Monkey C 확장과 Connect IQ SDK를 설치하고, SDK Manager에서 대상 기종을 받습니다.
2. `watch-app`과 `watch-face`를 각각 프로젝트로 엽니다.
3. `manifest.xml`의 제품 목록에 내 기종이 있는지 확인합니다.
4. `RelayUrl`과 `WatchToken`을 넣습니다. 시뮬레이터에서는 앱 설정 편집기를 쓰고,
   실제 시계에서는 스토어에 베타로 올려 폰의 Connect IQ 앱에서 입력합니다.
   `properties.xml`에 실제 토큰을 적어 커밋하지 마세요.

한글은 한글 글꼴이 있는 펌웨어에서만 표시됩니다. 없으면 문구를 영어로 바꾸세요.
