# 냥캠 기기 간 통신 규칙 (Android ↔ iOS 공통)

안드로이드와 iOS 앱은 이 문서대로 구현해서, 카메라·뷰어를 어느 플랫폼으로 써도 서로 연결된다.
(예: 안드로이드 공기계 = 카메라, 아이폰 = 뷰어)

## 1. 연동 QR (3단계)

카메라 폰이 화면에 띄우는 QR의 내용은 아래 URI 하나다.

```
catcam://pair?id=<카메라ID>&key=<비밀키>&ip=<와이파이 IP>&name=<카메라 이름>
```

| 파라미터 | 설명 |
|---|---|
| `id` | 카메라 고유 ID (UUID). 설치마다 한 번 만들고 유지 |
| `key` | 비밀키 (랜덤 24바이트 → 소문자 hex 48자). "새 QR"을 누르면 새로 만들어서 기존 뷰어 연동 해제 |
| `ip` | 같은 와이파이 모드일 때만 카메라 폰 IPv4. 외부망(Firestore) 모드면 빈 값 |
| `name` | 화면 표시용 이름 (URL 인코딩) |

- 두 앱 모두 `catcam://pair` 링크를 열 수 있게 등록되어 있어서, 폰 기본 카메라 앱으로 QR을 찍어도 연동된다.
- 뷰어는 이 URI를 그대로 저장해 두고 다음부터 자동 연결한다.

## 2. 같은 와이파이 시그널링 (2단계)

카메라 폰이 TCP **8787** 포트에서 아주 작은 HTTP 서버를 연다.

```
POST /offer HTTP/1.1
Content-Type: text/plain; charset=utf-8
X-CatCam-Key: <QR의 key>
X-CatCam-Viewer: <viewerId>
X-CatCam-Name: <뷰어 별명, URL 인코딩(공백은 +)>
X-CatCam-Device: <뷰어 기기 이름, URL 인코딩 (예: Samsung SM-S921N, iPhone15,2)>
Content-Length: <n>

<뷰어의 SDP offer 원문>
```

응답:

| 코드 | 본문 |
|---|---|
| `200 OK` | 카메라의 SDP answer 원문 |
| `200 OK` 헤더 | `X-CatCam-Camera-Name: <카메라 이름, URL 인코딩>` |
| `401 Unauthorized` | 사람이 읽을 안내 문구 (키 불일치 → 뷰어는 "QR 다시 스캔" 안내) |
| `403 Forbidden` | 거절 안내 문구 + 헤더 `X-CatCam-Error: full` 또는 `removed` (4-1 참고) |
| `404` / `500` | 오류 문구 |

- **ICE 후보는 SDP 안에 전부 넣어서 한 번에 주고받는다 (non-trickle).**
  양쪽 다 ICE gathering이 COMPLETE가 될 때까지(최대 3초) 기다린 뒤 `localDescription`을 보낸다.
- Firebase 설정이 없는 빌드에서만 쓴다 (설정이 있으면 4번 외부망 시그널링을 쓰고 이 서버는 안 연다).

## 4. 외부망 시그널링 (4단계, Firebase Firestore)

앱에 Firebase 설정(안드로이드 `app/google-services.json`, iOS `ios/CatCam/GoogleService-Info.plist`)이
들어 있으면 같은 와이파이 대신 Firestore로 offer/answer를 주고받는다.

**방**: `rooms/{roomId}` — 문서 자체는 쓰지 않고, 아래 viewers 컬렉션의 경로로만 쓴다.

```
roomId = 소문자 hex( SHA-256( UTF-8("<카메라ID>:<비밀키>") ) )   // 64자
```

비밀키를 모르면 방 ID를 알 수 없다. "새 QR"로 키를 바꾸면 방도 바뀌어서 기존 뷰어는 못 들어온다.

**보는 사람 자리**: `rooms/{roomId}/viewers/{viewerId}` — 뷰어 기기마다 하나. 여러 명이 동시에 연결해도 안 섞인다.
`viewerId`는 뷰어 앱 설치마다 한 번 만드는 UUID(소문자).

| 필드 | 쓰는 쪽 | 설명 |
|---|---|---|
| `name` | 뷰어 | 뷰어 별명 (최대 20자). 카메라 폰의 "보는 사람" 목록에 보인다 |
| `device` | 뷰어 | 뷰어 기기 이름 (최대 40자). 카메라 폰 목록에 보인다. 규칙이 이 필드를 거절하면(게시 전) 빼고 다시 쓴다 |
| `offer` | 뷰어 | SDP offer 원문 (ICE 후보 포함, non-trickle) |
| `offerId` | 뷰어 | 이번 시도의 랜덤 ID (UUID) |
| `at` | 뷰어 | offer를 쓴 시각 (Unix ms, 정수) |
| `answer` | 카메라 | SDP answer 원문 (ICE 후보 포함) |
| `answerFor` | 카메라 | 어떤 `offerId`에 대한 answer(또는 error)인지 |
| `cameraName` | 카메라 | 지금 카메라 이름 (뷰어가 저장된 이름을 갱신) |
| `error` | 카메라 | 거절 사유 코드 (아래 "보는 사람 제한") — 있으면 `answer` 대신 |

순서:

1. 카메라: 앱이 켜져 있는 동안 `rooms/{roomId}/viewers` 컬렉션 전체를 실시간 구독한다.
2. 뷰어: offer를 만들고 ICE 수집 완료(최대 3초)까지 기다린 뒤 내 자리 문서를 **통째로 덮어쓴다(set)**:
   `{name, device, offer, offerId, at}` → 예전 answer/error가 지워진다. 그리고 같은 문서를 구독한다.
3. 카메라: 문서마다 새 `offerId`가 보이면(이미 처리했거나, `answerFor == offerId`이거나, `at`이 60초보다 오래됐으면 무시)
   보는 사람 제한을 확인하고 `{answer, answerFor, cameraName}` 또는 `{error, answerFor}`만 update한다.
4. 뷰어: `answerFor == 내 offerId`가 되면 그 answer를 적용한다(`error`면 거절 안내). 20초 안에 안 오면 "카메라 응답 없음".

**ICE 서버**: 공개 STUN 두 개를 이 순서로 넣는다 — 기본 `stun:stun.cloudflare.com:3478`,
예비 `stun:stun.l.google.com:19302` (한쪽이 안 돼도 다른 쪽으로 공인 IP 후보를 얻는다).
TURN은 아직 없다 (코드에 자리만 있음).
그래서 양쪽 중 한쪽이라도 대칭형 NAT(일부 LTE·회사망)면 연결이 실패할 수 있다.

**보안 규칙**: 저장소 루트 `firestore.rules`. 방 ID 형식(64자 hex)만 접근 가능, 정해진 필드만 허용하고
SDP는 20,000자까지, 삭제 금지. viewers는 방 안에서만 목록 조회(카메라 구독용)가 된다. 그 외 경로는 전부 금지.

## 4-1. 보는 사람 제한 · 별명 (카메라 여러 대 / 가족 여러 명)

- **카메라 1대 ↔ 보는 사람 최대 3명.** 카메라는 처음 연결한 순서대로 `viewerId`·별명을 저장해 둔다.
  - 이미 등록된 사람: 별명만 갱신하고 연결.
  - 새 사람인데 3명이 다 찼으면: `error = "full"`.
  - 카메라에서 "내보내기"한 사람: `error = "removed"` ("새 QR"을 만들면 목록·내보낸 기록이 다 지워진다).
- **뷰어 1명 ↔ 카메라 최대 3대.** 뷰어는 QR 내용을 카메라별로 저장하고, 카메라마다 **나만 보는 별명**을 붙일 수 있다.
  같은 카메라 QR을 다시 찍으면 키·이름만 갱신(별명 유지).
- **카메라 이름**: 카메라 폰에서 바꾼다. QR의 `name`과 answer의 `cameraName`에 들어간다.
- **가족 초대**: 같은 QR을 가족 3명까지 찍으면 된다. 카메라 폰의 "연동 QR"을 다시 띄우거나,
  이미 연동한 뷰어가 "가족 초대 QR"로 같은 내용의 QR을 보여줄 수 있다.

## 5. WebRTC 미디어

- Unified Plan.
- 뷰어: 트랜시버 2개로 offer를 만든다. 순서 고정: ① 영상 **수신 전용**(`recvonly`) ② 오디오 **송신 전용**(`sendonly`, 마이크 track id `cat_cam_mic`, stream id `cat_cam`).
- 카메라: 후면 카메라 영상 트랙 1개 (track id `cat_cam_video`, stream id `cat_cam`), 목표 1280x720 @30fps.
- 코덱은 WebRTC 기본 협상에 맡긴다 (안드로이드·iOS 공통으로 H.264/VP8 지원).
- 카메라는 보는 사람마다 PeerConnection을 따로 만들고 같은 영상 트랙을 붙인다 (최대 3명 동시). 같은 뷰어가 다시 붙으면 그 뷰어의 예전 연결만 끊는다.

### 5-1. 말하기 (뷰어 → 카메라 스피커)

- 마이크 권한 팝업은 **말하기 버튼을 처음 누를 때만** 뜬다. 안드로이드는 권한이 없어도 마이크 트랙을 붙여 두고(녹음은 꺼짐) 누를 때 권한을 묻는다. iOS는 권한이 있을 때만 마이크 트랙을 붙이고, 처음 누를 때 권한을 받으면 마이크를 붙여 다시 연결한다.
- iOS 카메라 폰은 보는 사람의 소리 패킷이 실제로 들어올 때만 오디오(스피커)를 켠다 → 권한 팝업도 처음 누가 말할 때 뜬다.
- 뷰어의 마이크 오디오는 연결할 때부터 협상해 두고, **"누르고 말하기" 버튼을 누르는 동안만** 실제로 녹음·전송한다.
  - 안드로이드: `PeerConnection.setAudioRecording(false/true)` + 트랙 `enabled`.
  - iOS: `RTCAudioSession.useManualAudio = true`, 누르는 동안만 `isAudioEnabled = true`.
  - 그래서 평소엔 마이크 사용 표시가 뜨지 않는다 (iOS 카메라 폰은 보는 사람이 붙어 있는 동안 표시될 수 있다: 스피커만 써도 음성 처리 장치가 마이크를 같이 연다).
- 카메라는 소리를 보내지 않는다 → answer의 오디오는 `recvonly`. 받은 소리는 WebRTC가 바로 스피커로 튼다 (여러 명이면 섞어서).
  - 안드로이드: `USAGE_MEDIA` 출력 → 미디어 볼륨, 아래 스피커.
  - iOS: `playAndRecord` + `voiceChat` + `defaultToSpeaker` + `mixWithOthers`.
- 잡음·에코 제거: WebRTC 기본 음성 처리(잡음 제거·에코 제거·자동 음량) + 폰 하드웨어 처리.
- "○○님이 말하는 중": 카메라가 보는 사람별 `inbound-rtp`(audio)의 `audioLevel`을 0.4초마다 보고 0.02를 넘으면 표시, 1.2초 유지.
- 예전 버전 카메라는 오디오를 거절(포트 0)하고 영상만 보낸다 → 섞여도 영상은 그대로 된다.
- 나중에 카메라 쪽 소리도 보내려면: 카메라가 마이크 트랙을 영상처럼 추가, 뷰어 오디오 트랜시버를 `sendrecv`로. 에코 제거가 중요해진다 (Rtc.kt / RTC.swift 주석).
