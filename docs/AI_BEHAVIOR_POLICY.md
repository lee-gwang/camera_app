# 냥캠 AI 감지·행동 분석 정책 (Single Source of Truth)

이 문서는 카메라(공기계) → AI 행동 판별 → Firebase(Firestore) → 뷰어(모바일·PC)로 이어지는 **모든 AI 감지·전송·표시 정책**을 정리한 기준 문서입니다.  
관련 코드를 수정할 때는 반드시 이 문서의 규칙과 수치를 함께 확인·갱신합니다.

---

## 1. 3단계 온디바이스 + VLM 파이프라인

1. **1단계: 빛 변화에 둔감한 경량 움직임 필터 (`IlluminationInvariantMotionFilter`)**
   - 대상: WebRTC I420 프레임의 **Y 평면(밝기)** 만 사용 (`64×48` 그리드, 2×2 블록 평균).
   - 검사 주기: **`250ms`** (RGB 변환·Bitmap 생성·ONNX 추론 없이 초경량 실행).
   - 빛 변화 오감지 방지 규칙:
     - 프레임 전역 평균/표준편차 정규화(`(Y - mean) / std`)로 전체 밝기·자동노출(AE) 변화 제거.
     - `3×3` 로컬 평균 차분(고주파 구조 잔차) + 적응형 EMA 배경 모델로 완만한 햇빛 이동·그림자 변화 제거.
     - `3×3` 8-이웃 공간 응집 필터로 점 단위 센서 노이즈 제거.
     - 전등 On/Off 등 급격한 전역 밝기 충격(`meanDelta >= 18`, `coverage >= 35%`) 시 움직임으로 오인하지 않고 배경만 빠르게 재적응.
2. **2단계: 온디바이스 YOLO (`YOLOv10s ONNX`, 640×640)**
   - **움직임이 감지된 경우에만 동작**한다 (상시 추론 금지).
   - 움직임 감지 시 **`8초`(`MOTION_HOLD_MS`)** 동안 활성화되며, 활성 구간에서는 **`550ms`(`YOLO_INTERVAL_MS`)** 간격으로 고양이/강아지 감지.
   - 카메라 시작 직후에는 **`3초`(`INITIAL_SCAN_MS`)** 동안 초기 스캔을 1회 수행.
   - 움직임이 없고 8초 유지 시간이 지나면 YOLO 추론을 중단하고 1단계 대기 상태로 복귀하되, **화면에 잡혀 있던 마지막 바운딩 박스는 그대로 유지**한다.
   - 박스가 잡힌 채 **10분(`SLEEP_CHECK_DELAY_MS`)** 동안 움직임이 없으면 1회(6초간) 깨어나 낮잠(`sleep`) 여부를 확인한다. (박스가 화면 밖으로 나가 사라지면 낮잠 타이머 취소)
3. **3단계: Gemini 2.5 Flash-Lite 스토리보드 행동 분석 (`GeminiBehaviorAnalyzer`)**
   - YOLO가 반려동물을 감지하면 **스토리보드 JPEG 1장**을 합성해 `gemini-2.5-flash-lite`에 전송(각 칸 좌상단에 `#1~#N` 시간 순서 표기).
   - 테스트용 프리셋 3종 지원 (`setPetVlmGridPreset`):
     - **`3x2` (기본값)**: 6프레임 (`960×480`, `700ms` 간격, 약 4초) — 셀 해상도·토큰 효율 균형 최상.
     - **`2x3`**: 6프레임 (`480×960`, `700ms` 간격, 약 4초) — 세로 거치 카메라용.
     - **`3x3`**: 9프레임 (`864×648`, `650ms` 간격, 약 5.5~6초) — 긴 동작 흐름 테스트용.
   - 분류 행동 키: `play`, `sleep`, `eat`, `groom`, `home`, `bath` + 구체적 한국어 `summary`(예: `"캣타워 올라가는 중!"`, `"캣휠 달리는 중!"`, `"고개 갸웃거리는 중"` — PC 말풍선에 그대로 표시).
   - 호출 제한: **정식(`prod`) 25초 쿨타임 + 하루 30회** / **테스트(`dev`) 쿨타임 없음 + 무제한**.
   - API 키(`GEMINI_API_KEY`) 및 프록시(`AI_PROXY_URL`)가 모두 비어 있으면 로컬 움직임 기반 `play / sleep` 판별로 폴백.

---

## 2. 행동 유지·전송 정책 (이벤트 기반 + 3분 유지 + 하루 30회 제한)

| 항목 | 정책 값 | 설명 |
|---|---|---|
| 전송 조건 | **행동 변화 시 1회** | 같은 행동이 유지되는 동안 반복 전송(하트비트) 금지 |
| 행동 유지 시간 (TTL) | **일반 3분 / 낮잠(`sleep`) 깨어날 때까지 유지** | 짧은 행동은 3분간 유지 후 복귀, 낮잠은 다시 움직임이 생겨 깨어날 때까지 계속 유지 |
| 만료 후 복귀 | **로컬 자동 복귀** | 3분 뒤 추가 Firestore 쓰기 없이 기본 상태로 복귀 |
| 다른 행동 감지 시 | **즉시 1회 재전송** | 3분 이내라도 다른 행동이 감지되면 새 행동으로 갱신·재전송 |
| 일일 최대 횟수 | **정식(`prod`) 하루 30회 / 테스트(`dev`) 무제한** | 정식 빌드에서만 일일 30회(`yyyy-MM-dd`, 자정 초기화) 제한 적용. 테스트 빌드는 자유로운 테스트를 위해 제한 없음 |
| 30회 도달 이후 (`prod`) | **VLM 호출 및 전송 중단** | 추가 Gemini 호출·Firestore 쓰기 없이 기본 상태 유지 |

- **향후 확장 규칙**: 행동 변화 푸시 알림 및 클립 영상 저장 기능도 동일한 **"행동 변화 이벤트(하루 최대 30회)"** 기준으로 트리거한다.

---

## 3. Firebase (Firestore) · WebRTC DataChannel 시나리오별 동작 표

| 시나리오 | 카메라 폰(공기계) | 핸드폰(뷰어) | PC(`desktop_win`) | Firestore 쓰기 | Firestore 읽기 |
|---|---|---|---|---|---|
| **평소 대기 (움직임 없음)** | 1단계 빛 둔감 필터(250ms)만 동작 · YOLO/Gemini 정지 | 실시간 구독 대기 | WebRTC DataChannel(영상 OFF) 대기 | **0회** | **0회** *(PC는 10분마다 `homes` 메타만 1회)* |
| **PC 앱 처음 켤 때** | `-dc` offer 응답(영상 트랙 없이 DataChannel만 열기) | 변화 없음 | `homes` 1회 읽기 + DataChannel 시그널링 1회 | **2회** *(PC offer + 카메라 answer)* | **2~3회** *(연결 후 폴링 중단)* |
| **고양이 행동 변화 감지** | 움직임→YOLO→Gemini `3x2` 판별 → DataChannel 즉시 푸시 + Firestore 1회 기록 | `snapshots()`로 즉시 수신 → **3분 유지** | DataChannel로 **즉시 수신 (<0.1초)** → **3분 유지** | **1회** *(공유 문서 1개)* | **모바일 1회 / PC 0회** |
| **같은 행동 유지 중 (3분 이내)** | 중복 전송 안 함 (변화 없음) | 기존 행동 유지 | 기존 행동 유지 | **0회** | **0회** |
| **3분 경과 (새 행동 없음)** | 로컬 타이머로 대기 상태 복귀 | 로컬 타이머로 기본 상태 복귀 | 로컬 타이머로 기본 상태 복귀 | **0회** | **0회** |
| **정식(`prod`) 하루 30회 도달** | Gemini 호출 및 Firestore 전송 중단 *(테스트 `dev`는 무제한)* | 30번째 행동 3분 후 기본값 유지 | 30번째 행동 3분 후 기본값 유지 | **0회** | **0회** |
| **라이브 영상 켤 때** | 영상 트랙 붙여서 WebRTC P2P 송출 | 시그널링 1회 후 P2P 직접 시청 | 시그널링 1회 후 P2P 직접 시청 | **2회** *(연결 시 1회)* | **2회** *(시청 중엔 0회)* |
| **PC DataChannel 끊김 (카메라 꺼짐 등)** | - | 변화 없음 | **폴링 폴백 없음** · 기본 상태 유지 (백그라운드 재연결 대기) | **0회** | **0회** *(AI 폴링 완전 제거)* |

- **공유 경로**: `rooms/{room}/viewers/ai-state-v1` (문서 1개 — 모바일·PC가 함께 써도 쓰기는 1회만 카운트).
- **PC DataChannel 특징**: 영상·오디오 트랙 없이 텍스트 JSON(약 100바이트)만 주고받으므로 공기계 발열·배터리 부담이 거의 없으며, 같은 PC의 라이브 영상과 별도 키(`<uid>-dc` vs `<uid>`)로 관리하되 등록 정원은 **1자리**만 차지한다.

---

## 4. 등록 기기 수 및 카메라 화면 UI 정책

- **등록 기기 수 통합 제한**: 가족(모바일) + PC 모두 합쳐 **총 3대(`HomeStore.maxRegisteredDevices = PairingStore.maxViewers = 3`)**까지만 등록·접속 허용 (`firestore.rules`의 `members.size() + pcViewers.size() <= 3` 포함).
- 카메라 화면 상단에 `YOLO 동작 중`, `YOLO 고양이·강아지 찾는 중`, `YOLO 감지기 준비 중` 같은 **YOLO 상태 표시 박스(Pill)는 표시하지 않는다**.
- AI 감지 ON/OFF 토글은 설정 화면(`AI 행동 자동 인식`)에서만 제어한다.

---

## 5. 관련 코드 위치

- 움직임 필터 + YOLO + 일일 30회 가드: `flutter_app/android/app/src/main/kotlin/com/example/cat_cam/detect/PetDetector.kt`
- Gemini 2.5 Flash-Lite 스토리보드 분석기: `flutter_app/android/app/src/main/kotlin/com/example/cat_cam/detect/GeminiBehaviorAnalyzer.kt`
- 네이티브 브리지: `flutter_app/android/app/src/main/kotlin/com/example/cat_cam/MainActivity.kt`, `flutter_app/lib/native/native_bridge.dart`
- 카메라 전송·3분 유지·30회 제한: `flutter_app/lib/ui/camera_screen.dart`, `flutter_app/lib/pairing/pairing_store.dart`
- 모바일 뷰어 3분 TTL 구독: `flutter_app/lib/home/home_store.dart`, `flutter_app/lib/rtc/cloud_signaling.dart`
- PC 뷰어 3분 TTL 및 30초 폴링: `desktop_win/src/FirebaseHomeClient.cs`, `desktop_win/src/Program.cs`
