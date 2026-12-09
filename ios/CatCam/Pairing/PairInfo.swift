import Foundation

/// 카메라 폰 QR에 담기는 연동 정보. 형식은 docs/PROTOCOL.md 참고 (안드로이드와 동일).
struct PairInfo: Equatable, Codable {
    var id: String
    var key: String
    var host: String
    var name: String

    static let scheme = "catcam"
    static let host = "pair"

    var uri: String {
        var c = URLComponents()
        c.scheme = Self.scheme
        c.host = Self.host
        c.queryItems = [
            URLQueryItem(name: "id", value: id),
            URLQueryItem(name: "key", value: key),
            URLQueryItem(name: "ip", value: host),
            URLQueryItem(name: "name", value: name),
        ]
        return c.url?.absoluteString ?? ""
    }

    static func parse(_ text: String?) -> PairInfo? {
        guard let text, let c = URLComponents(string: text),
              c.scheme == scheme, c.host == host else { return nil }
        func q(_ name: String) -> String? {
            c.queryItems?.first { $0.name == name }?.value
        }
        guard let id = q("id"), !id.isEmpty, let key = q("key"), !key.isEmpty else { return nil }
        let name = q("name").flatMap { $0.isEmpty ? nil : $0 } ?? "냥캠 카메라"
        return PairInfo(id: id, key: key, host: q("ip") ?? "", name: name)
    }
}

/// 뷰어가 연동해 둔 카메라 1대. `alias`는 이 뷰어만 쓰는 별명 (없으면 카메라 이름).
struct SavedCamera: Equatable, Codable, Identifiable {
    var info: PairInfo
    var alias: String?

    var id: String { info.id }
    var displayName: String {
        if let alias, !alias.isEmpty { return alias }
        return info.name
    }
}

/// 카메라를 보는 사람 1명 (카메라 폰 쪽 목록).
struct ViewerMember: Equatable, Codable, Identifiable {
    var id: String
    var name: String
    /// 기기 이름 (예: "iPhone (iPhone15,2)"). 예전에 저장된 값엔 없다.
    var device: String? = nil
}

/// 카메라가 뷰어 연결 요청을 받았을 때의 판정.
enum Admission { case ok, full, removed }
