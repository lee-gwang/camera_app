import 'package:flutter/foundation.dart';

/// 빌드 환경 (테스트 / 정식 출시).
/// `--dart-define-from-file=../local.env` (`APP_ENV=dev`) 또는
/// `--dart-define-from-file=../prod.env` (`APP_ENV=prod`)로 주입한다.
enum AppEnv { dev, prod }

/// VLM(행동·공간 분석) 호출 경로.
/// - [geminiDirect]: 테스트(dev) 빌드에서 `GEMINI_API_KEY`로 직접 호출
/// - [openRouterProxy]: 정식(prod) 빌드에서 OpenRouter 서버 프록시(`AI_PROXY_URL`)로 호출
enum AiProvider { geminiDirect, openRouterProxy }

/// 냥캠 앱 전역 환경·메타데이터·외부 링크 설정 (단일 진실 공급원).
/// 웹(Firebase Hosting) 쪽 동일 설정: `hosting/site-config.js`
abstract final class AppConfig {
  static const _rawEnv = String.fromEnvironment('APP_ENV');
  static const _rawGeminiApiKey = String.fromEnvironment('GEMINI_API_KEY');
  static const _rawAiProxyUrl = String.fromEnvironment('AI_PROXY_URL');

  /// 현재 빌드 환경. `APP_ENV`가 비어 있으면 릴리스 빌드는 `prod`, 디버그/프로파일은 `dev`.
  static AppEnv get env => switch (_rawEnv.toLowerCase()) {
        'prod' || 'production' => AppEnv.prod,
        'dev' || 'test' || 'staging' => AppEnv.dev,
        _ => kReleaseMode ? AppEnv.prod : AppEnv.dev,
      };

  static bool get isProd => env == AppEnv.prod;
  static bool get isDev => env == AppEnv.dev;

  /// 개발자 전용 옵션(`개발자 AI 모드` 등) 노출 여부 — 정식(prod) 빌드에서는 항상 숨긴다.
  static bool get showDevTools => isDev;

  /// Crashlytics 수집 여부 — 디버그 모드에서는 끄고, TestFlight/정식 릴리스에서 수집한다.
  static bool get crashlyticsEnabled => !kDebugMode;

  /// VLM 제공자 — 테스트 빌드: Gemini 직접 호출 / 정식 빌드: OpenRouter 프록시.
  static AiProvider get aiProvider => isProd ? AiProvider.openRouterProxy : AiProvider.geminiDirect;

  /// 테스트용 Gemini API 키. 정식(prod) 빌드에서는 실수로 주입돼도 빈 값으로 차단한다.
  static String get geminiApiKey => isProd ? '' : _rawGeminiApiKey;

  /// 정식(prod) 빌드용 OpenRouter 서버 프록시 URL (Firebase Cloud Functions 등).
  static String get aiProxyUrl => _rawAiProxyUrl;

  static const appName = '냥캠';
  static const hostingHost = 'catcam-f6d62.web.app';
  static const supportEmail = 'support@nyangcam.app';

  static Uri hostingUri(String path, [Map<String, dynamic>? queryParameters]) =>
      Uri.https(hostingHost, path, queryParameters);

  static Uri get privacyPolicyUri => hostingUri('/privacy');
  static Uri get termsUri => hostingUri('/terms');
  static Uri get supportUri => hostingUri('/support');
}
