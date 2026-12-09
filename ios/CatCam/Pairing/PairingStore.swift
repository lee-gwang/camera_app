import Foundation
import Security

/// 이 기기가 맡은 역할 (안드로이드 DeviceRole과 동일).
enum DeviceRole: String {
    case unset, camera, viewer
}

/// 역할·연동 정보 저장소. 화면들이 같이 구독한다. (안드로이드 PairingStore.kt와 같은 규칙)
@MainActor
final class AppStore: ObservableObject {
    static let shared = AppStore()

    /// 뷰어 1명이 연동할 수 있는 카메라 수.
    static let maxCameras = 3
    /// 카메라 1대를 볼 수 있는 사람 수.
    static let maxViewers = 3
    static let defaultCameraName = "냥캠 카메라"
    static let defaultViewerName = "보는 사람"
    static let nameMax = 20

    private let defaults = UserDefaults.standard
    private enum Key {
        static let role = "role"
        static let cameraId = "camera_id"
        static let cameraSecret = "camera_secret"
        static let cameraName = "camera_name"
        static let members = "camera_members"
        static let blocked = "camera_blocked"
        static let paired = "paired_uri" // 예전(카메라 1대) 저장값 → cameras로 옮긴다
        static let cameras = "cameras"
        static let selected = "selected_camera"
        static let viewerId = "viewer_id"
        static let viewerName = "viewer_name"
    }

    @Published var role: DeviceRole {
        didSet { defaults.set(role.rawValue, forKey: Key.role) }
    }

    // 뷰어 쪽
    @Published private(set) var cameras: [SavedCamera] = []
    @Published private(set) var selectedId: String? = nil
    @Published private(set) var myName: String

    // 카메라 쪽
    @Published private(set) var cameraName: String
    @Published private(set) var members: [ViewerMember] = []

    private init() {
        role = DeviceRole(rawValue: defaults.string(forKey: Key.role) ?? "") ?? .unset
        myName = defaults.string(forKey: Key.viewerName) ?? Self.defaultViewerName
        cameraName = defaults.string(forKey: Key.cameraName) ?? Self.defaultCameraName

        var list = (defaults.data(forKey: Key.cameras)).flatMap { try? JSONDecoder().decode([SavedCamera].self, from: $0) } ?? []
        if let old = PairInfo.parse(defaults.string(forKey: Key.paired)) {
            if !list.contains(where: { $0.id == old.id }) { list.insert(SavedCamera(info: old), at: 0) }
            defaults.removeObject(forKey: Key.paired)
        }
        cameras = list
        saveCameras()
        let sel = defaults.string(forKey: Key.selected)
        selectedId = list.contains(where: { $0.id == sel }) ? sel : list.first?.id
        members = (defaults.data(forKey: Key.members)).flatMap { try? JSONDecoder().decode([ViewerMember].self, from: $0) } ?? []
    }

    /// 지금 고른 카메라.
    var selectedCamera: SavedCamera? {
        cameras.first { $0.id == selectedId } ?? cameras.first
    }

    // MARK: 카메라 쪽

    /// 이 카메라의 연동 정보. 처음 호출 시 ID·비밀키를 만든다.
    func cameraInfo(host: String) -> PairInfo {
        let id = defaults.string(forKey: Key.cameraId) ?? {
            let v = UUID().uuidString.lowercased()
            defaults.set(v, forKey: Key.cameraId)
            return v
        }()
        let secret = defaults.string(forKey: Key.cameraSecret) ?? {
            let v = Self.newSecret()
            defaults.set(v, forKey: Key.cameraSecret)
            return v
        }()
        return PairInfo(id: id, key: secret, host: host, name: cameraName)
    }

    func setCameraName(_ name: String) {
        let v = Self.clean(name)
        cameraName = v.isEmpty ? Self.defaultCameraName : v
        defaults.set(cameraName, forKey: Key.cameraName)
    }

    /// 비밀키를 새로 만든다 → 기존 뷰어는 QR을 다시 찍어야 한다. 보는 사람 목록도 비운다.
    func resetCameraKey() {
        defaults.set(Self.newSecret(), forKey: Key.cameraSecret)
        defaults.removeObject(forKey: Key.blocked)
        members = []
        saveMembers()
    }

    /// 뷰어가 보낸 키 확인 (상수 시간 비교). 서버 스레드에서도 부르므로 nonisolated.
    nonisolated static func isValidKey(_ key: String?) -> Bool {
        guard let key, let secret = UserDefaults.standard.string(forKey: Key.cameraSecret) else { return false }
        let a = Array(secret.utf8), b = Array(key.utf8)
        guard a.count == b.count else { return false }
        var diff: UInt8 = 0
        for i in 0..<a.count { diff |= a[i] ^ b[i] }
        return diff == 0
    }

    /// 뷰어가 보려고 할 때: 이미 등록된 사람이면 별명만 갱신하고 OK,
    /// 새 사람이면 3명이 안 찼을 때만 등록. 내보낸 사람은 "새 QR" 전까지 거절.
    func admit(viewerId: String, name: String, device: String = "") -> Admission {
        if blocked.contains(viewerId) { return .removed }
        let v = Self.clean(name)
        let cleanName = v.isEmpty ? Self.defaultViewerName : v
        let dev = String(device.prefix(40))
        if let i = members.firstIndex(where: { $0.id == viewerId }) {
            var m = members[i]
            m.name = cleanName
            if !dev.isEmpty { m.device = dev }
            if m != members[i] { members[i] = m; saveMembers() }
            return .ok
        }
        guard members.count < Self.maxViewers else { return .full }
        members.append(ViewerMember(id: viewerId, name: cleanName, device: dev.isEmpty ? nil : dev))
        saveMembers()
        return .ok
    }

    /// 보는 사람 내보내기 ("새 QR"을 누르기 전까진 다시 못 들어온다).
    func removeMember(_ viewerId: String) {
        members.removeAll { $0.id == viewerId }
        saveMembers()
        defaults.set(Array(blocked.union([viewerId])), forKey: Key.blocked)
    }

    private var blocked: Set<String> {
        Set(defaults.stringArray(forKey: Key.blocked) ?? [])
    }

    private func saveMembers() {
        defaults.set(try? JSONEncoder().encode(members), forKey: Key.members)
    }

    // MARK: 뷰어 쪽

    /// 이 뷰어 기기의 고유 ID (카메라가 보는 사람을 구분하는 데 쓴다).
    var viewerId: String {
        if let v = defaults.string(forKey: Key.viewerId) { return v }
        let v = UUID().uuidString.lowercased()
        defaults.set(v, forKey: Key.viewerId)
        return v
    }

    func setMyName(_ name: String) {
        let v = Self.clean(name)
        myName = v.isEmpty ? Self.defaultViewerName : v
        defaults.set(myName, forKey: Key.viewerName)
    }

    enum AddResult { case added, updated, full }

    /// QR로 카메라 추가. 이미 있는 카메라면 키·이름만 갱신 (별명 유지). 최대 3대.
    @discardableResult
    func addCamera(_ info: PairInfo) -> AddResult {
        let result: AddResult
        if let i = cameras.firstIndex(where: { $0.id == info.id }) {
            cameras[i].info = info
            result = .updated
        } else {
            guard cameras.count < Self.maxCameras else { return .full }
            cameras.append(SavedCamera(info: info))
            result = .added
        }
        saveCameras()
        select(info.id)
        return result
    }

    func removeCamera(_ id: String) {
        cameras.removeAll { $0.id == id }
        saveCameras()
        if selectedId == id { select(cameras.first?.id) }
    }

    func renameCamera(_ id: String, alias: String) {
        guard let i = cameras.firstIndex(where: { $0.id == id }) else { return }
        let v = Self.clean(alias)
        cameras[i].alias = v.isEmpty ? nil : v
        saveCameras()
    }

    /// 카메라가 연결 때 알려준 최신 카메라 이름으로 갱신 (가족 초대 QR에도 이 이름이 들어간다).
    func updateCameraName(_ id: String, name: String) {
        let v = Self.clean(name)
        guard !v.isEmpty, let i = cameras.firstIndex(where: { $0.id == id }), cameras[i].info.name != v else { return }
        cameras[i].info.name = v
        saveCameras()
    }

    func select(_ id: String?) {
        selectedId = id
        defaults.set(id, forKey: Key.selected)
    }

    private func saveCameras() {
        defaults.set(try? JSONEncoder().encode(cameras), forKey: Key.cameras)
    }

    /// QR 링크(catcam://pair?...)로 앱이 열렸을 때: 뷰어로 정하고 연동.
    @discardableResult
    func handlePairingLink(_ url: URL) -> Bool {
        guard let info = PairInfo.parse(url.absoluteString) else { return false }
        addCamera(info)
        role = .viewer
        return true
    }

    /// 별명·이름 다듬기: 공백 정리, 20자까지.
    static func clean(_ name: String) -> String {
        let parts = name.split(whereSeparator: { $0.isWhitespace })
        return String(parts.joined(separator: " ").prefix(nameMax))
    }

    private static func newSecret() -> String {
        var bytes = [UInt8](repeating: 0, count: 24)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return bytes.map { String(format: "%02x", $0) }.joined()
    }
}
