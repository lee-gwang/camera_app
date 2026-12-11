import Flutter
import Foundation
import Photos

/// Flutter 화면 ↔ Flutter로 못 만드는 iOS 기능(Live Activity, PIP)을 잇는 통로.
/// Dart 쪽은 lib/native/native_bridge.dart.
@MainActor
enum NativeBridge {
    static func register(with registry: FlutterPluginRegistry) {
        guard let registrar = registry.registrar(forPlugin: "CatCamNative") else { return }
        registrar.register(PipPreviewFactory(), withId: "catcam/pip-preview")
        let channel = FlutterMethodChannel(name: "catcam/native", binaryMessenger: registrar.messenger())
        channel.setMethodCallHandler { call, result in
            Task { @MainActor in handle(call, result) }
        }
    }

    private static func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
        switch call.method {
        case "setRtcAudioInUse":
            RtcAudio.set(call.arguments as? Bool ?? false)
            result(nil)
        case "setPetStatus":
            let m = call.arguments as? [String: Any]
            let ms = (m?["since"] as? NSNumber)?.doubleValue ?? 0
            if #available(iOS 16.2, *) {
                if let kind = m?["kind"] as? String, !kind.isEmpty {
                    CatLiveActivityDemo.shared.setMode(kind)
                }
                CatLiveActivityDemo.shared.setPet(
                    text: m?["text"] as? String,
                    since: Date(timeIntervalSince1970: ms / 1000),
                    by: m?["by"] as? String ?? ""
                )
            }
            result(nil)
        case "setAnimMode":
            if #available(iOS 16.2, *) {
                CatLiveActivityDemo.shared.setMode(call.arguments as? String ?? "play")
            }
            result(nil)
        case "setCatSkin":
            if #available(iOS 16.2, *) {
                CatLiveActivityDemo.shared.setSkin(call.arguments as? String ?? "nanobanana")
            }
            result(nil)
        case "setCatBreed":
            if #available(iOS 16.2, *) {
                CatLiveActivityDemo.shared.setBreed(call.arguments as? String ?? "cheese_tabby")
            }
            result(nil)
        case "setViewerMode":
            let viewerOn = call.arguments as? Bool ?? false
            Task { @MainActor in
                if #available(iOS 16.2, *) {
                    await CatLiveActivityDemo.shared.setViewerMode(viewerOn)
                }
                FloatingCat.shared.setViewerMode(viewerOn)
                result(nil)
            }
        case "setAiDeveloperMode":
            let devOn = call.arguments as? Bool ?? false
            Task { @MainActor in
                if #available(iOS 16.2, *) {
                    CatLiveActivityDemo.shared.setAiDeveloperMode(devOn)
                }
                FloatingCat.shared.setAiDeveloperMode(devOn)
                result(nil)
            }
        case "updateAiDetection":
            let m = call.arguments as? [String: Any]
            let detected = m?["detected"] as? Bool ?? false
            let mode = m?["mode"] as? String ?? "walk"
            Task { @MainActor in
                if #available(iOS 16.2, *) {
                    CatLiveActivityDemo.shared.updateAiDetection(detected: detected, mode: mode)
                }
                FloatingCat.shared.updateAiDetection(detected: detected, mode: mode)
                result(nil)
            }
        case "supportsLiveActivity":
            if #available(iOS 16.2, *) {
                result(true)
            } else {
                result(false)
            }
        case "liveActivityRunning":
            if #available(iOS 16.2, *) {
                result(CatLiveActivityDemo.shared.running)
            } else {
                result(false)
            }
        case "startLiveActivity":
            if #available(iOS 16.2, *) {
                Task { @MainActor in result(await CatLiveActivityDemo.shared.start()) }
            } else {
                result("iOS 16.2 이상에서만 지원해요")
            }
        case "toggleLiveActivityNap":
            if #available(iOS 16.2, *) {
                CatLiveActivityDemo.shared.toggleNap()
            }
            result(nil)
        case "stopLiveActivity":
            if #available(iOS 16.2, *) {
                Task { @MainActor in
                    await CatLiveActivityDemo.shared.stop()
                    result(nil)
                }
            } else {
                result(nil)
            }
        case "getAppFilesDir":
            let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            if let dir {
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                result(dir.path)
            } else {
                result(nil)
            }
        case "saveVideoToGallery":
            guard let path = call.arguments as? String, !path.isEmpty else {
                result("저장할 영상 파일 경로가 없어요")
                return
            }
            let fileUrl = URL(fileURLWithPath: path)
            guard FileManager.default.fileExists(atPath: path) else {
                result("영상 파일을 찾을 수 없어요")
                return
            }
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                guard status == .authorized || status == .limited else {
                    DispatchQueue.main.async {
                        result("사진 앱 저장 권한이 필요해요 (설정 > 냥캠 > 사진)")
                    }
                    return
                }
                PHPhotoLibrary.shared().performChanges({
                    PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: fileUrl)
                }) { success, error in
                    DispatchQueue.main.async {
                        if success {
                            result(nil)
                        } else {
                            result(error?.localizedDescription ?? "갤러리 저장에 실패했어요")
                        }
                    }
                }
            }
        case "togglePip":
            result(FloatingCat.shared.toggle())
        case "pipActive":
            result(FloatingCat.shared.active)
        default:
            result(FlutterMethodNotImplemented)
        }
    }
}

/// 예전 네이티브 앱(SwiftUI)에서 업데이트한 경우: 역할·카메라 ID·비밀키·연동 목록을
/// Flutter shared_preferences 형식("flutter." 접두사, 목록은 JSON 문자열)으로 한 번 옮긴다.
/// 키 이름·형식은 lib/pairing/pairing_store.dart와 같다.
enum NativePrefsMigration {
    private static let done = "flutter.native_migrated_v1"

    static func run() {
        let d = UserDefaults.standard
        guard !d.bool(forKey: done) else { return }
        for key in ["role", "camera_id", "camera_secret", "camera_name", "selected_camera", "viewer_id", "viewer_name"] {
            if let v = d.string(forKey: key) { d.set(v, forKey: "flutter.\(key)") }
        }
        if let blocked = d.stringArray(forKey: "camera_blocked") {
            d.set(blocked, forKey: "flutter.camera_blocked")
        }
        // 예전 iOS: [{"info":{"id","key","host","name"},"alias"}] (JSON Data) → [{"uri","alias"}] (JSON 문자열)
        if let data = d.data(forKey: "cameras"),
           let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            let converted: [[String: String]] = list.compactMap { item in
                guard let info = item["info"] as? [String: Any],
                      let id = info["id"] as? String, let key = info["key"] as? String else { return nil }
                return [
                    "uri": pairUri(id: id, key: key, host: info["host"] as? String ?? "", name: info["name"] as? String ?? ""),
                    "alias": item["alias"] as? String ?? "",
                ]
            }
            if let json = try? JSONSerialization.data(withJSONObject: converted) {
                d.set(String(decoding: json, as: UTF8.self), forKey: "flutter.cameras")
            }
        }
        // 예전 iOS: [{"id","name","device"?}] (JSON Data) → 같은 모양의 JSON 문자열
        if let data = d.data(forKey: "camera_members"),
           let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            let converted: [[String: String]] = list.compactMap { m in
                guard let id = m["id"] as? String else { return nil }
                return ["id": id, "name": m["name"] as? String ?? "", "device": m["device"] as? String ?? ""]
            }
            if let json = try? JSONSerialization.data(withJSONObject: converted) {
                d.set(String(decoding: json, as: UTF8.self), forKey: "flutter.camera_members")
            }
        }
        d.set(true, forKey: done)
    }

    /// PairInfo.toUri()와 같은 형식 (공백은 %20).
    private static func pairUri(id: String, key: String, host: String, name: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-_.!~*'()")
        func q(_ k: String, _ v: String) -> String {
            "\(k)=\(v.addingPercentEncoding(withAllowedCharacters: allowed) ?? v)"
        }
        return "catcam://pair?\(q("id", id))&\(q("key", key))&\(q("ip", host))&\(q("name", name))"
    }
}
