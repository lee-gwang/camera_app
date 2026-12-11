---
name: catcam-qa-checklist
description: >-
  CatCam(냥캠) 프로젝트 전용 QA·실수 방지 체크리스트 스킬.
  Flutter(Android/iOS), Windows PC(desktop_win), Firebase 기능을 추가·수정·배포하기 전에
  권한 팝업, dev/prod 빌드 분리, UI 터치/버튼 상태, 비동기 캡처, 플랫폼 파싱 함정, 작업 규칙을
  빠짐없이 점검할 때 사용한다.
---

# CatCam QA & 실수 방지 체크리스트

기능을 추가하거나 수정할 때 과거에 반복 발생했던 실수를 막기 위한 필수 점검표입니다.

## 1. 작업·배포 기본 규칙 (최우선)
- **질문만 할 때는 코드를 수정하지 않는다.** 원인 설명·조사만 하고 수정 여부를 확인한다.
- **사용자가 지시하기 전까지 APK 빌드·폰 설치·PC 설치·버전 번호(`pubspec.yaml`) 올리기·TestFlight 푸시를 하지 않는다.**
- 코드 수정 후에는 최소한 `flutter analyze`(Flutter) 또는 컴파일 확인 후 결과를 사실대로 보고한다.
- 확인하지 않은 내용을 추측해서 "이미 되어 있다"고 말하지 않는다.

## 2. 권한 팝업 & 시스템 설정 자동 연결
새 기능에 OS 권한이 필요하면 아래 3단계를 **모두** 구현한다 (Android + iOS 각각 확인):
1. **최초 요청**: 기능 실행/스위치 켤 때 OS 권한 팝업 요청 (`Permission.xxx.request()` 또는 네이티브 API)
2. **거절·영구 거절 대응**: iOS는 1회 거절 후 팝업이 다시 안 뜨고, Android는 2회 거절 시 영구 거절됨 → `isPermanentlyDenied` / 권한 오류 시 토스트 안내 + **`openAppSettings()`(또는 `openNotificationSettings()`) 자동 이동**
3. **매니페스트/Plist 선언 확인**:
   - Android: `flutter_app/android/app/src/main/AndroidManifest.xml`
   - iOS: `flutter_app/ios/Runner/Info.plist` (`NSCameraUsageDescription`, `NSMicrophoneUsageDescription`, `NSLocalNetworkUsageDescription`, `NSPhotoLibraryAddUsageDescription` 등)
4. **알림·오디오 특수 체크**:
   - Android 잠금화면 실시간 알림: `POST_NOTIFICATIONS` 확인 + `openNotificationSettings()` 바로가기 버튼 제공
   - Android 12+ WebRTC 말하기 스피커: `Helper.setSpeakerphoneOn(true)`만 쓰면 삼성 One UI에서 수화기(`earpiece`)로 빠질 수 있으므로 `AudioManager.setCommunicationDevice(TYPE_BUILTIN_SPEAKER)` 병행 (`onTrack` + `Connected` 양쪽에서 호출)

## 3. 테스트(`dev`) vs 정식(`prod`) 빌드 분리
테스트용 메뉴·버튼·설정이 정식(`prod`) 빌드에 절대 새지 않도록 전수 확인한다:
- **Flutter**: 모든 테스트/개발자 UI는 `if (AppConfig.showDevTools)`로 감싼다 (`개발자 AI 모드`, Android `감지 장면 테스트`, iOS `놀기/낮잠 전환` 등).
- **잔여 설정값 차단**: `dev`에서 켜둔 값이 `prod` 덮어쓰기 후 남아 있지 않도록 `PairingStore.load()`에서 `!AppConfig.showDevTools`일 때 `aiDeveloperMode = false` 강제.
- **Windows PC (`desktop_win`)**: `EnvConfig.ShowDevTools` (`APP_ENV=dev|test`)로 개발자 UI 숨김 + `prod` 시 `_cfg.AiDeveloperMode = false` 강제.
- **CI 시크릿 동기화**: `local.env`에 `APP_ENV=dev`나 새 키를 추가하면 GitHub Secret `LOCAL_ENV`도 함께 갱신됐는지 확인 (`flutter-testflight.yml`이 빈 `APP_ENV`를 `prod`로 처리함).

## 4. UI·버튼·토글 기본 UX
- **연결 / 끊기 상태 대칭**:
  - 연결됨·연결 중 → `연결` 버튼 비활성화(`onPressed: null`), `끊기` 버튼 활성화
  - 연결 끊김 → `연결` 버튼 활성화, `끊기` 버튼 비활성화
- **토글 카드 오작동 방지**:
  - 카드 전체를 `InkWell`로 감싸 토글시키지 않는다 → **오직 `Switch` 자체를 눌렀을 때만 토글**.
  - `(i)` 정보 아이콘은 스위치와 떨어진 위치(제목 옆 등)에 배치하고 충분한 터치 패딩을 확보한다.
- **목록/CRUD 대칭**:
  - `추억` 탭처럼 항목이 목록에 보이면 다운로드 전(P2P)·완료·만료 모든 상태에서 삭제 가능해야 한다 (`clip_delete`).

## 5. 비동기 상태 캡처 & 플랫폼 파싱 함정
- **비동기 지연 후 가변 상태 읽기 금지**: 10초 클립 녹화처럼 시간이 지난 뒤 메타데이터를 저장할 때 화면 상태 변수(`_behaviorText`)를 읽지 말고, 이벤트 발생 시점의 값(`summary`)을 함수 인자로 고정 전달한다.
- **C# `JavaScriptSerializer` 배열 함정**: .NET `JavaScriptSerializer`는 JSON 배열을 `object[]`가 아니라 `ArrayList`로 역직렬화한다 → `ReadFsArray`는 반드시 `object[]`와 `ArrayList`/`IEnumerable`을 모두 처리한다.
- **iOS/Android 파일 공유**: `SharePlus.instance.share`로 영상을 넘길 때 반드시 `XFile(path, mimeType: 'video/mp4')`를 명시하고, 갤러리 저장은 공유 시트에 의존하지 말고 네이티브 `PHPhotoLibrary`(iOS) / `MediaStore`(Android) 직접 저장을 제공한다.
- **Firebase 비용·정책**:
  - AI 행동 변화: `dev`는 쿨타임/일일 상한 없음, `prod`는 25초 쿨타임 + 하루 최대 30회.
  - 추억 클립: 방법 B (Firestore 클립 읽기/쓰기 0회, WebRTC DataChannel P2P 전용, 공기계 3일 + 300MB 오래된 순 자동 정리).
  - 등록 기기 상한: 가족 폰 + PC 합계 최대 3대.

## 6. 크로스 플랫폼(iOS ↔ Android ↔ Windows PC) 충돌·호환성 점검
기능을 추가하거나 데이터 구조·프로토콜·권한·상태 우선순위를 바꿀 때 반드시 **3개 플랫폼 간 충돌 여부**를 교차 검증한다:
- **Firestore 스키마 / 파싱 일치**: `homes/{homeId}` (`cameras`, `members`, `pcViewers`, `status`), `rooms/{room}/viewers/{id}` 필드명·타입이 Flutter(Android/iOS)와 C#(Windows PC) 양쪽에서 동일하게 읽히고 쓰이는지 확인.
- **WebRTC 시그널링 / DataChannel 프로토콜 일치**: `viewerId` 규칙(`-dc` 접미사 등), DataChannel 메시지 타입(`ai`, `clip_list`, `clip_get`, `clip_delete`) 및 JSON 키(`mode`, `summary`, `th` 등)가 카메라(Android)·뷰어(Android/iOS)·PC 사이에서 어긋나지 않는지 확인.
- **상태 우선순위·정책 일치**: 수동 상태(`집·산책·목욕·병원`) vs AI 감지 상태, `개발자 AI 모드`, 3분 유지 / 낮잠 유지, 등록 기기 최대 3대 제한이 Android·iOS·PC에서 서로 충돌하지 않는지 확인.
- **환경 변수(`APP_ENV`) 동기화**: 로컬 `local.env`(Android/PC)와 GitHub Secret `LOCAL_ENV`(iOS TestFlight) 간 `APP_ENV` 및 키 불일치 여부 확인.

