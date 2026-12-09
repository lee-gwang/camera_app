import Foundation
import Network

/// 카메라 폰 안에서 도는 아주 작은 HTTP 서버 (같은 와이파이 전용).
/// `POST /offer` + `X-CatCam-Key` 헤더 → SDP answer. 규칙은 docs/PROTOCOL.md (안드로이드와 동일).
final class LanSignalingServer {
    private let authorize: (String?) -> Bool
    private let onOffer: (ViewerOffer) async throws -> CameraReply
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "catcam.signaling")

    init(authorize: @escaping (String?) -> Bool, onOffer: @escaping (ViewerOffer) async throws -> CameraReply) {
        self.authorize = authorize
        self.onOffer = onOffer
    }

    func start() {
        guard let port = NWEndpoint.Port(rawValue: RTC.signalingPort),
              let l = try? NWListener(using: .tcp, on: port) else { return }
        l.newConnectionHandler = { [weak self] conn in self?.accept(conn) }
        l.start(queue: queue)
        listener = l
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func accept(_ conn: NWConnection) {
        conn.start(queue: queue)
        receive(conn, buffer: Data())
    }

    /// 헤더 끝(\r\n\r\n)과 Content-Length만큼 본문이 다 올 때까지 모은다.
    private func receive(_ conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { conn.cancel(); return }
            var buf = buffer
            if let data { buf.append(data) }

            if let request = Self.parse(buf) {
                self.respond(conn, to: request)
            } else if isComplete || error != nil || buf.count > 1_000_000 {
                conn.cancel()
            } else {
                self.receive(conn, buffer: buf)
            }
        }
    }

    private struct Request {
        let line: String
        let key: String?
        let viewerId: String
        let viewerName: String
        let device: String
        let body: String
    }

    private static func parse(_ buf: Data) -> Request? {
        guard let sep = buf.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        let head = String(decoding: buf[..<sep.lowerBound], as: UTF8.self)
        var lines = head.components(separatedBy: "\r\n")
        let line = lines.isEmpty ? "" : lines.removeFirst()
        var length = 0
        var key: String?
        var viewerId = ""
        var viewerName = ""
        var device = ""
        for h in lines {
            let parts = h.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2 else { continue }
            switch parts[0].lowercased() {
            case "content-length": length = Int(parts[1]) ?? 0
            case "x-catcam-key": key = parts[1]
            case "x-catcam-viewer": viewerId = parts[1]
            case "x-catcam-name": viewerName = Self.formDecode(parts[1])
            case "x-catcam-device": device = Self.formDecode(parts[1])
            default: break
            }
        }
        let bodyStart = sep.upperBound
        guard buf.count - bodyStart >= length else { return nil }
        let body = String(decoding: buf[bodyStart..<(bodyStart + length)], as: UTF8.self)
        return Request(line: line, key: key, viewerId: viewerId, viewerName: viewerName, device: device, body: body)
    }

    /// 안드로이드 URLEncoder 형식(공백 = +)과 맞춘 URL 인코딩/디코딩.
    static func formDecode(_ s: String) -> String {
        s.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? ""
    }

    static func formEncode(_ s: String) -> String {
        // CharacterSet.alphanumerics는 한글도 포함해서 쓰면 안 된다 (헤더는 ASCII만).
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._*")
        return (s.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")
            .replacingOccurrences(of: "%20", with: "+")
    }

    private func respond(_ conn: NWConnection, to req: Request) {
        guard req.line.hasPrefix("POST /offer") else {
            send(conn, status: "404 Not Found", body: "not found"); return
        }
        guard authorize(req.key) else {
            send(conn, status: "401 Unauthorized", body: "연동되지 않은 기기예요. QR을 다시 스캔해 주세요."); return
        }
        guard !req.viewerId.isEmpty else {
            send(conn, status: "400 Bad Request", body: "앱을 최신 버전으로 업데이트해 주세요."); return
        }
        Task {
            do {
                let offer = ViewerOffer(viewerId: req.viewerId, viewerName: req.viewerName, sdp: req.body, device: req.device)
                switch try await onOffer(offer) {
                case let .answer(sdp, cameraName):
                    send(conn, status: "200 OK", body: sdp,
                         headers: "X-CatCam-Camera-Name: \(Self.formEncode(cameraName))\r\n")
                case let .rejected(code):
                    send(conn, status: "403 Forbidden", body: RejectCode.message(code),
                         headers: "X-CatCam-Error: \(code)\r\n")
                }
            } catch {
                send(conn, status: "500 Internal Server Error", body: error.localizedDescription)
            }
        }
    }

    private func send(_ conn: NWConnection, status: String, body: String, headers: String = "") {
        let bodyData = Data(body.utf8)
        var out = Data((
            "HTTP/1.1 \(status)\r\nContent-Type: text/plain; charset=utf-8\r\n" + headers +
            "Content-Length: \(bodyData.count)\r\nConnection: close\r\n\r\n"
        ).utf8)
        out.append(bodyData)
        conn.send(content: out, completion: .contentProcessed { _ in conn.cancel() })
    }
}
