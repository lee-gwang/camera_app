# 냥캠(CatCam) 보안 정리 및 장기 체크리스트

작성일: 2026-12-10  
관련 파일: [firestore.rules](../firestore.rules), [home_store.dart](../flutter_app/lib/home/home_store.dart), [cloud_signaling.dart](../flutter_app/lib/rtc/cloud_signaling.dart), [FirebaseHomeClient.cs](../desktop_win/src/FirebaseHomeClient.cs), [LiveCameraHost.cs](../desktop_win/src/LiveCameraHost.cs)

---

## 1. 이미 해결 완료한 보안 이슈 (2026-12-10 적용)

1. **PC 뷰어 읽기 전용 분리 (`pcViewers`)**
   - PC 연결 시 가족 정원(최대 3명)을 차지하지 않고 `homes/{home}.pcViewers`(최대 5대)로 분리.
   - PC는 집 상태·카메라 목록만 읽기(`allow get`) 가능하며, 상태·누적 기록·달성·날짜별 기록·가족 목록 수정 불가.
   - 폰 설정(`PC 바탕화면 연결하기`)에서 언제든 원격 해제 가능, PC 자체에서도 `pcLeaving()` 규칙으로 자기 UID만 안전하게 제거 가능.

2. **PC QR 로그인 세션 하이재킹 및 도청 방어 (`pc_pairings`)**
   - QR 세션은 3분 만료 + 1회용으로 생성 (`allow list: if false`).
   - 세션 문서는 QR을 생성한 PC 본인(`pcUid == request.auth.uid`)만 조회 가능.
   - 폰은 QR 내부 24자리 비밀값(`sec`)이 일치할 때만 `ok`/`no`로 1회 승인 가능하며, 스캔 직후 바로 연결하지 않고 사용자 확인 팝업(`연결 허용`)을 필수로 거침.
   - PC가 `homeId`를 받아간 즉시 `pc_pairings/{sid}` 문서를 서버에서 바로 삭제.

3. **PC 연결 끊기 시 토큰·UID 회전**
   - PC에서 `집 연결 끊기` 실행 시 서버 `pcViewers`에서 제거할 뿐만 아니라 로컬 `config.json`의 `Uid`, `RefreshToken`, `HomeId`를 비우고 새 익명 계정으로 재발급.

4. **WebRTC 시그널링(`rooms` / `viewers`) 익명 인증 필수화**
   - `firestore.rules`의 `rooms/{room}` 및 `rooms/{room}/viewers/{viewer}`에 `request.auth != null` 조건을 추가해 미인증 외부 요청 차단.

5. **PC 로컬 라이브 뷰어 브리지(`LiveCameraHost`) CSRF / 타 탭 접근 차단**
   - `127.0.0.1` 로컬 HTTP 브리지에서 `Host` 헤더와 `Origin` 헤더를 검증하고, 실행 시마다 무작위 `X-CatCam-Token`을 요구해 외부 웹사이트/다른 브라우저 탭의 무단 호출(`403`) 차단.

---

## 2. 장기적으로 / 서비스 확대 시 챙겨야 할 보안·운영 과제

### [높음] 1. 가족·PC 해제 시 카메라 비밀키(`key`) 자동 회전 미연동
- **현황**: `homes/{home}.cameras` 안에 카메라 QR 전체 문자열(`catcam://pair?id=...&key=...`)이 평문 저장됨. 가족 내보내기(`removeMember`)나 PC 연결 해제(`removePcViewer`)를 해도 촬영 폰의 `key`가 자동으로 바뀌지는 않으며, 촬영 폰 화면에서 직접 `새 QR (모두 연동 해제)`를 눌러야 키가 재발급됨.
- **위험**: 이전에 연결돼 있던 기기가 과거 `catcam://pair` 문자열(또는 `roomId`)을 따로 저장해 두었다면, 집에서 내보낸 뒤에도 촬영 폰이 키를 바꾸기 전까지 해당 방에 `offer`를 보낼 수 있음.
- **개선안**:
  - 촬영 폰이 뷰어 `offer`를 받을 때 해당 `uid`가 현재 `homes/{home}.members` 또는 `pcViewers`에 남아 있는지 검증하거나,
  - 멤버/PC 제거 시 촬영 폰에 키 회전 트리거 전달 / 카메라 화면에서 1클릭 키 회전 안내 강화.

### [높음] 2. Firebase App Check 미적용 및 무료 쿼터 고갈 방어
- **현황**: 앱과 PC 클라이언트가 Firebase 익명 로그인(`signInAnonymously`)을 사용 중이며 App Check가 켜져 있지 않음.
- **위험**: 악성 스크립트가 공개 API 키를 추출해 익명 계정을 대량 생성하거나 `homes` / `pc_pairings` 문서를 반복 생성해 Firestore 무료 일일 할당량(읽기 5만 / 쓰기 2만)을 소진시킬 수 있음.
- **개선안**: 정식 배포 전 Firebase App Check (Android Play Integrity / iOS App Attest) 적용 및 대량 생성 모니터링.

### [중간] 3. `rooms/{room}/viewers/{viewer}` 문서 ID와 `auth.uid` 일치 강제
- **현황**: 현재 모바일 뷰어 클라이언트(`viewer_client.dart`)가 `viewerId`로 랜덤 UUID를 쓰고 있어서 `firestore.rules`가 `viewer == request.auth.uid`까지는 강제하지 못함(`request.auth != null && isViewerId()`만 검사).
- **위험**: 같은 방 키를 공유하는 다른 뷰어 슬롯 ID를 추측할 수 있는 경우(매우 희박하지만) 슬롯 덮어쓰기 가능성 존재.
- **개선안**: 뷰어 `viewerId`를 `FirebaseAuth.instance.currentUser.uid`로 통일한 뒤, 규칙을 `viewer == request.auth.uid`로 조이기.

### [중간] 4. 익명 계정 기반 한계 및 로컬 토큰 보호
- **현황**:
  - 폰 앱은 익명 로그인 기반이라 앱을 삭제하거나 기기를 바꾸면 `uid`가 초기화되어 기존 집 `owner` 권한과 기록을 잃음.
  - PC는 `%LocalAppData%\CatCamDesktop\config.json`에 `RefreshToken`을 평문 JSON으로 저장함.
- **위험**: 공용 PC나 악성 파일 접근 시 `config.json`을 통째로 복사당하면 연결 해제 전까지 집 상태 조회 가능.
- **개선안**:
  - 추후 계정 로그인(Apple/Google/카카오) 도입으로 계정 단위 권한 관리.
  - PC 쪽 `RefreshToken`은 Windows DPAPI (`ProtectedData.Protect`, `DataProtectionScope.CurrentUser`)로 암호화해 저장.

### [낮음] 5. `pc_pairings` 만료 문서 자동 정리(TTL)
- **현황**: PC 앱이 정상 완료/만료 시 `pc_pairings/{sid}` 문서를 즉시 삭제하도록 구현돼 있으나, QR을 띄운 상태에서 PC 앱을 강제 종료하거나 네트워크가 끊기면 3분 만료 이후에도 빈 문서가 Firestore에 남음.
- **개선안**: Firebase 콘솔 Firestore → TTL 정책에서 `pc_pairings` 컬렉션의 `expiresAt` 필드를 자동 삭제 대상으로 등록.

### [낮음] 6. WebRTC P2P IP 노출 및 방화벽(TURN) 한계
- **현황**: 현재 WebRTC 연결은 Google STUN(`stun.l.google.com:19302`)만 사용하며 별도 TURN 릴레이 서버가 없음.
- **위험/한계**:
  - P2P 특성상 연결 시 양쪽 기기의 IP 주소가 ICE 후보(SDP)에 포함돼 교환됨 (가족/내 기기 간 사용은 무방하나 불특정 타인 공유 시 주의).
  - Symmetric NAT / 엄격한 사내망·학교 와이파이 환경에서는 STUN만으로 영상 연결이 안 될 수 있음.
- **개선안**: 필요 시 소규모 TURN 서버(coturn 등) 추가.

### [운영] 7. 배포 파이프라인 & 윈도우 바이너리 서명
- **Firebase 규칙 CI**: GitHub 저장소 Secrets에 `FIREBASE_TOKEN`(또는 서비스 계정)이 없어 현재 GitHub Actions `firebase-deploy.yml` 자동 배포가 실패함. 규칙 수정 시 로컬 `firebase-tools` 로그인 PC에서 직접 배포해야 함.
- **Windows SmartScreen**: `CatCamDesktop.exe`가 코드 서명 인증서 없이 빌드되므로, 본인 PC 외 타인에게 `.exe`를 배포할 경우 Windows SmartScreen 경고가 뜰 수 있음 (배포 시 인증서 서명 또는 인스톨러 패키징 필요).
