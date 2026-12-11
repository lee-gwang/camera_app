# 냥캠 해결해야 할 이슈 목록 (Open Issues)

대화 중 지적된 설계 허점·비효율·수정 필요 사항을 정리한 이슈 트래커입니다.

---

## [해결됨] 1. 낮잠(`sleep`) 판별 로직 현실화 + 정지 시 박스 유지
- **반영 완료**:
  - 화면 안에 박스가 잡힌 상태로 움직임이 멈추면 YOLO는 8초 뒤 쉬되 마지막 바운딩 박스는 화면에 그대로 유지.
  - 박스가 화면 밖으로 나가 사라지면 낮잠 타이머 즉시 취소.
  - 박스가 잡힌 채 **10분(`SLEEP_CHECK_DELAY_MS`)** 동안 움직임이 없으면 1회 깨어나 낮잠(`sleep`) 확인.
  - 낮잠(`sleep`)으로 확인되면 카메라·모바일·PC 모두 **3분 만료 예외 → 움직임으로 깨어날 때까지 유지**.

---

## [해결됨] 2. Gemini 2.5 Flash-Lite 헛호출 방지 (확실한 변화 트리거 + 호출 자체 상한)
- **반영 완료**:
  - 온디바이스 YOLO 박스 기준으로 **① 새 진입, ② 위치 이동(≥0.18) / 속도 급변(≥0.08) / 자세 비율 급변(≥35%), ③ 10분 정지 낮잠 확인** 시에만 Gemini 호출.
  - 정식(`prod`) 빌드에서는 행동 변화 30회와 별도로 **Gemini API 호출 자체도 일일 45회 상한** 적용 (테스트 `dev`는 무제한).

---

## [높음 · 신규] 7. 진행 중인 행동(예: 놀이)의 종료 시점 및 기본 상태 복귀 정책
- **현재 문제**
  - Gemini가 `"play"`(노는 중) 등으로 판별한 뒤, **실제로 놀이가 언제 끝났는지(계속 놀고 있는지 vs 방을 나갔는지 vs 멈춰서 쉬는지)**를 정확히 알 수 없어 현재는 일괄 **3분 타이머**로 기본 상태로 되돌리고 있음.
  - 고양이가 10분 내내 놀고 있어도 3분 뒤 갑자기 기본값으로 돌아가 버리거나, 10초 놀고 바로 나갔는데 3분 내내 노는 중으로 남는 괴리가 생김.
- **검토 및 해결 방향**
  - 낮잠(`sleep`)처럼 "깨어날 때까지 유지"하는 것과 별개로, 일반 행동(`play / eat / groom / home`)의 **종료 조건**을 어떻게 정의할지 결정 필요:
    - 예: 고양이가 화면에서 사라진 뒤 일정 시간(예: 3분) 지나면 복귀 vs 움직임이 계속 이어지면 상태 연장(추가 Firebase 쓰기 없이 연장할 방법 포함).
- **관련 파일**: `PetDetector.kt`, `camera_screen.dart`, `home_store.dart`, `desktop_win/src/Program.cs`

---

## [해결됨] 3. '추억' 탭 날짜별 클립 목록 조회 — 방법 B(WebRTC P2P 전용, Firestore 0회) 적용
- **반영 완료**:
  - Firestore 클립 목록 저장/조회(`publishDayClips`, `fetchDayClips`) 완전 제거 → **목록 쓰기·읽기 0회**.
  - 카메라 폰 로컬 `index.json`에만 3일치 클립 목록 저장, 3일 지난 폴더 자동 삭제.
  - '추억' 탭에서 WebRTC DataChannel `clip_list` 1회 요청으로 3일치 목록 전체를 한꺼번에 받아오고, 날짜 칩 전환 시 추가 네트워크 요청 없음.
  - 카메라가 꺼져 있어도 이미 앱에 다운받아 둔 영상은 로컬에서 그대로 표시·공유·삭제 가능.

---

## [중간] 4. PC(`desktop_win`) `homes` 10분 주기 타이머 완전 제거
- **현재 문제**
  - AI 폴링(`ai-state-v1`)은 제거했지만, 집 메타(`homes/{homeId}`)를 10분마다 읽는 `_syncTimer`가 아직 남아 있음.
- **해결 방향**
  - 10분 주기 타이머를 삭제하고, **PC 앱 처음 켤 때 1회 + 대시보드 열기/새로고침 버튼 누를 때만** `homes`를 읽도록 변경 (대기 중 Firestore 읽기 완전 0회).
- **관련 파일**: `desktop_win/src/Program.cs`

---

## [중간] 5. 현재 Firebase를 거치는 통신 중 WebRTC DataChannel로 전환해야 할 영역
- **현재 문제**
  - PC나 앱 켜둔 폰에서 라이브 영상을 껐다 켤 때마다 매번 Firestore 시그널링(쓰기 2 + 읽기 2)이 발생함.
  - 같은 집 Wi-Fi(LAN)에 있어도 `CloudSignaling.isAvailable`이 켜져 있으면 Firestore 시그널링을 먼저 거침.
  - 모바일(포그라운드)에서 라이브를 보고 있는 동안에도 AI 상태·클립 목록을 DataChannel이 아닌 Firestore로 받고 있음.
- **해결 방향 (실제 현재 기능 기준)**
  - 이미 열린 DataChannel을 통해 **라이브 영상 트랙 On/Off(SDP 재협상)** 처리 → 영상 껐다 켤 때 Firestore 시그널링 0회.
  - 같은 집 Wi-Fi(LAN)일 때는 이미 구현된 `LanSignalingServer` 우선 사용 → 최초 시그널링까지 Firebase 0회.
  - 연결된 DataChannel로 **실시간 AI 행동·말풍선** 및 **'추억' 클립 목록·MP4 전송**까지 일괄 처리.
- **관련 파일**: `camera_streamer.dart`, `viewer_client.dart`, `live_view_card.dart`, `desktop_win/src/LiveCameraHost.cs`

---

## [필수 배포] 6. 통합 3대 제한 `firestore.rules` 서버 배포
- **현재 문제**
  - 가족 + PC 합계 최대 3대 제한(`d.members.size() + d.pcViewers.size() <= 3`)을 로컬 `firestore.rules`에 반영했으나, 실제 Firebase 서버에는 아직 배포 전.
- **해결 방향**
  - `firebase deploy --only firestore:rules` 실행하여 서버 규칙 반영.
- **관련 파일**: `firestore.rules`
