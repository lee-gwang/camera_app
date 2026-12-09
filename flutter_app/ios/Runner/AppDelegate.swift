import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Dart가 저장소를 읽기 전에 예전 네이티브 앱의 연동 정보를 옮긴다.
    NativePrefsMigration.run()
    Self.dropOldSwiftUIScenes(application)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// 예전 SwiftUI 앱(같은 번들 ID) 위에 업데이트 설치하면 iOS가 그 앱의 화면 세션을 복원한다.
  /// 그 세션의 delegate는 SwiftUI.AppSceneDelegate라서, SwiftUI App이 없는 이 앱에서는
  /// 백그라운드로 갈 때 stateRestorationActivity에서 죽는다 → Flutter SceneDelegate가 아닌 세션은 지운다.
  /// 지우면 iOS가 Info.plist의 "flutter" 설정으로 새 세션을 만든다.
  private static func dropOldSwiftUIScenes(_ application: UIApplication) {
    for session in application.openSessions {
      guard let cls = session.configuration.delegateClass,
            NSStringFromClass(cls).contains("SwiftUI") else { continue }
      NSLog("dropping old SwiftUI scene session: \(NSStringFromClass(cls))")
      application.requestSceneSessionDestruction(session, options: nil) { error in
        NSLog("drop old scene session failed: \(error)")
      }
    }
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    MainActor.assumeIsolated {
      NativeBridge.register(with: engineBridge.pluginRegistry)
    }
  }
}
