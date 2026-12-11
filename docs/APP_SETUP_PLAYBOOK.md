# 새 앱 만들 때 공통 연동 · 출시 플레이북

새로운 모바일/크로스플랫폼 앱(Flutter + Firebase 기준)을 만들 때마다 처음부터 참고하는 재사용 체크리스트입니다.

---

## 1. 환경 분리 & 중앙 설정 (가장 먼저 잡기)
- [ ] **전역 설정 파일 1곳으로 통일**
  - 앱 코드: `lib/app_config.dart` (`APP_ENV=dev|prod`, `showDevTools`, `hostingHost`, `supportEmail`, `aiProvider`)
  - 웹(Hosting): `hosting/site-config.js` (이메일, 도메인, 패키지명, 약관 시행일 등 한 곳에서 관리)
- [ ] **환경별 `.env` 분리 + Git 차단**
  - `.gitignore`에 `*.env`, `*.jks`, `*.keystore`, `*.p8`, `google-services.json`, `GoogleService-Info.plist` 등록
  - 저장소에는 빈 템플릿 `local.env.example`만 커밋
  - 테스트 빌드: `--dart-define-from-file=../local.env` (`APP_ENV=dev`)
  - 정식 빌드: `--dart-define-from-file=../prod.env` (`APP_ENV=prod`, 개발자 UI/테스트 키 자동 차단)

---

## 2. 시크릿 & 키 동기화 (다른 PC 작업 대비)
- [x] **Doppler 연동 (Developer Plan 무료 — 최대 3명, 카드 불필요, `dev`/`stg`/`prd` 분리)**
  - 웹 대시보드에서 프로젝트 생성 (`cat-cam`, `dev` · `prd` 환경 구성)
  - PC에 `doppler` CLI 설치(`winget install Doppler.doppler`) → `doppler login` → `doppler.yaml`로 프로젝트 자동 인식
  - 새 PC에서 환경 파일 받기/올리기 (`tools/sync_env.ps1`):
    ```powershell
    powershell -ExecutionPolicy Bypass -File .\tools\sync_env.ps1            # Doppler dev -> local.env 내려받기
    powershell -ExecutionPolicy Bypass -File .\tools\sync_env.ps1 -Env prod  # Doppler prd -> prod.env 내려받기
    powershell -ExecutionPolicy Bypass -File .\tools\sync_env.ps1 -Push      # local.env -> Doppler dev 올리기
    ```
  - 필요 시 Doppler → GitHub Actions Secrets 자동 동기화 연결
- [ ] **서명 키 백업**
  - **Android 릴리스 키(`.jks`) + 비밀번호:** 비밀번호 관리자(Bitwarden 등) + 외장 저장장치에 2중 백업 (Play App Signing 활성화 필수)
  - **Apple 업로드 키(`.p8`):** 분실 시 App Store Connect에서 폐기 후 재발급 가능하지만 편의상 같이 백업
  - **절대 분실 금지:** Google Play 개발자 계정 · Apple Developer 계정 자체

---

## 3. Firebase 기본 세팅
- [ ] **인증 (선 사용, 후 계정 연동 — Deferred Login)**
  - 첫 진입은 **Firebase 익명 로그인**으로 진입 장벽 0 유지
  - 기록 누적·기기 변경 백업·결제 직후 등 설득력 있는 시점에 소셜 계정 연결(`linkWithCredential`) 유도
  - iOS에 서드파티 소셜 로그인(구글·카카오 등)을 넣으면 **Apple 로그인 필수 포함**
- [ ] **Firebase Crashlytics 연동 (무료)**
  - 릴리스 빌드(`!kDebugMode`)에서 `FlutterError.onError` / `PlatformDispatcher.instance.onError` 자동 수집
- [ ] **Firebase Hosting**
  - `privacy`, `terms`, `support` 페이지 + 딥링크용 `.well-known/apple-app-site-association`, `assetlinks.json` 배포
- [ ] **요금제 & 비용 안전장치**
  - 초기 무료(Spark) → 유저 증가 시 Blaze 전환 + Google Cloud **예산 알림(Budget Alert, 예: \$10 / \$30)** 설정

---

## 4. AI / 외부 API 연동 원칙
- [ ] **테스트(`dev`)**: Google AI Studio 무료 API 키(`GEMINI_API_KEY`)로 빠른 프로토타이핑 (카드 불필요, 일일 무료 한도 활용)
- [ ] **정식 출시(`prod`)**: **OpenRouter 선불 크레딧(자동충전 OFF + 키별 한도)** + **서버 프록시(Firebase Cloud Functions 등)** 경유
  - 정식 앱 바이너리에 외부 유료 API 키를 직접 넣지 않기 (`AppConfig`에서 `prod`일 때 테스트 키 자동 차단)

---

## 5. 스토어 출시 필수 체크리스트
- [ ] **Android (Google Play Console)**
  - 정식 패키지명(`com.example.*` 금지) + 릴리스 서명 키(`.jks`) 적용
  - 개인 개발자 계정: **테스터 12명 × 14일 비공개 테스트** 미리 시작
  - 데이터 보안(Data Safety) 설문 작성
- [ ] **iOS (App Store Connect)**
  - 권한 요청 문구(`Info.plist`) 구체적으로 작성
  - 특수 하드웨어/다기기 앱은 **심사 메모(Review Notes)에 시연 영상 링크** 첨부
  - 앱 개인정보 보호 라벨 작성
- [ ] **공통 필수 페이지 & 앱 내 메뉴**
  - 공개 URL: 개인정보처리방침 · 이용약관 · 고객 지원
  - 앱 설정 화면 하단에 위 3개 링크 연결

---

## 6. 정액 · 구독 결제 도입 시
- [ ] **결제 전 로그인 강제 금지** (애플 심사 규정 준수 + 전환율 확보)
- [ ] 익명 `uid` 상태로 인앱결제 + 구매 복원(Restore Purchases) 지원 → **결제 직후** 계정 연결 권유
- [ ] **RevenueCat** 등 구독 SDK 연동 검토 (iOS/Android 영수증 검증 + Webhook으로 서버 구독 상태 동기화)
- [ ] 유료 수익 발생 시 **개인사업자 등록 + 통신판매업 신고 + 스토어 정산 계좌** 등록

---

## 7. 스케일아웃 기준 (초기부터 과잉 설계하지 말기)
- [ ] 사용량/통계 로그는 매 이벤트가 아니라 **로컬 누적 후 하루 1회 일괄 전송**
- [ ] 잦은 재연결 방지를 위해 백그라운드 짧은 유예(30초) + 버튼 쿨다운 적용
- [ ] 유저가 수천 명 이상으로 늘어나고 Blaze 전환 후:
  - 잦은 시그널링/실시간 상태는 Firestore → **Firebase Realtime Database(용량 과금)** 분리 검토
  - 과거 기록 읽기는 최근 7일 우선 조회 + 로컬 캐시 활용
