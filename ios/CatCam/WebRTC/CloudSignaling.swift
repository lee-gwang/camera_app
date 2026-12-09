import CryptoKit
import FirebaseCore
import FirebaseFirestore
import Foundation

/// 외부망 시그널링 (4단계): Firestore로 offer/answer를 주고받는다.
/// 보는 사람마다 `rooms/{방}/viewers/{뷰어ID}` 문서를 하나씩 쓴다 (최대 3명이 동시에 볼 수 있다).
/// 규칙은 docs/PROTOCOL.md "4. 외부망 시그널링" (안드로이드 CloudSignaling.kt와 동일).
enum CloudSignaling {
    private static let collection = "rooms"
    private static let viewers = "viewers"
    private static let answerTimeout: TimeInterval = 20
    private static let offerMaxAgeMs: Int64 = 60_000

    /// 앱 시작 시 한 번. GoogleService-Info.plist가 번들에 있을 때만 Firebase를 켠다.
    static func configureIfPossible() {
        guard FirebaseApp.app() == nil,
              Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else { return }
        FirebaseApp.configure()
    }

    /// Firebase 설정이 들어 있는지 (없으면 같은 와이파이만).
    static var isAvailable: Bool { FirebaseApp.app() != nil }

    /// `sha256("<카메라ID>:<비밀키>")` 소문자 hex. 비밀키를 아는 뷰어만 방을 찾을 수 있다.
    static func roomId(_ info: PairInfo) -> String {
        SHA256.hash(data: Data("\(info.id):\(info.key)".utf8))
            .map { String(format: "%02x", $0) }.joined()
    }

    private static func room(_ info: PairInfo) -> DocumentReference {
        Firestore.firestore().collection(collection).document(roomId(info))
    }

    /// 뷰어마다 따로 쓰는 자리: `rooms/{방}/viewers/{뷰어ID}` (여러 명이 동시에 봐도 안 섞인다).
    private static func viewerDoc(_ info: PairInfo, viewerId: String) -> DocumentReference {
        room(info).collection(viewers).document(viewerId)
    }

    private static var nowMs: Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    // MARK: 카메라 쪽

    /// 방의 뷰어 자리들을 구독하다가 새 offer가 오면 answer(또는 거절 사유)를 써 준다.
    /// 돌려준 값을 remove()하면 멈춘다.
    static func listenAsCamera(
        _ info: PairInfo,
        onOffer: @escaping (ViewerOffer) async throws -> CameraReply
    ) -> ListenerRegistration {
        var handled: [String: String] = [:] // 뷰어ID → 마지막으로 처리한 offerId
        // Firestore 구독은 오류(예: 규칙 게시 전 권한 거부)가 한 번 나면 그대로 멈춘다.
        // 카메라는 계속 켜 두는 기기라서 10초 뒤 다시 구독한다 (앱을 껐다 켜지 않아도 되게).
        let holder = RetryingListener()
        holder.subscribe = { [weak holder] in
            guard let holder else { return }
            holder.current = room(info).collection(viewers).addSnapshotListener { [weak holder] snap, error in
            if let error {
                print("CloudSignaling listen failed, retry in 10s: \(error)")
                holder?.retryLater()
                return
            }
            guard let snap else { return }
            for doc in snap.documents where !doc.metadata.hasPendingWrites {
                let data = doc.data()
                guard let offerId = data["offerId"] as? String,
                      let offer = data["offer"] as? String else { continue }
                let at = (data["at"] as? NSNumber)?.int64Value ?? 0
                let viewerId = doc.documentID
                guard handled[viewerId] != offerId, data["answerFor"] as? String != offerId,
                      nowMs - at <= offerMaxAgeMs else { continue }
                handled[viewerId] = offerId
                let request = ViewerOffer(viewerId: viewerId, viewerName: data["name"] as? String ?? "", sdp: offer,
                                          device: data["device"] as? String ?? "")
                let ref = doc.reference
                Task {
                    do {
                        switch try await onOffer(request) {
                        case let .answer(sdp, cameraName):
                            try await ref.updateData(["answer": sdp, "answerFor": offerId, "cameraName": cameraName])
                        case let .rejected(code):
                            try await ref.updateData(["error": code, "answerFor": offerId])
                        }
                    } catch {
                        print("CloudSignaling answer failed: \(error)")
                    }
                }
            }
            }
        }
        holder.subscribe?()
        return holder
    }

    // MARK: 뷰어 쪽

    /// 내 자리에 offer를 쓰고 카메라의 answer를 기다린다.
    /// 카메라가 꺼져 있으면 `cameraOffline`, 거절하면 `ViewerRejectedError`.
    static func exchange(_ info: PairInfo, viewerId: String, viewerName: String, offer: String, device: String = "") async throws -> ExchangeResult {
        let doc = viewerDoc(info, viewerId: viewerId)
        let offerId = UUID().uuidString.lowercased()
        let box = AnswerBox()
        let reg = doc.addSnapshotListener { snap, error in
            if let error { box.fail(error); return }
            guard let data = snap?.data(), data["answerFor"] as? String == offerId else { return }
            if let code = data["error"] as? String {
                box.fail(ViewerRejectedError(code: code))
            } else if let answer = data["answer"] as? String {
                box.succeed(ExchangeResult(answer: answer, cameraName: data["cameraName"] as? String))
            }
        }
        defer { reg.remove() }
        // setData = 문서를 통째로 덮어써서 예전 answer/error를 지운다.
        let fields: [String: Any] = ["name": viewerName, "offer": offer, "offerId": offerId, "at": nowMs]
        do {
            try await doc.setData(fields.merging(["device": device]) { a, _ in a })
        } catch let error as NSError where error.domain == FirestoreErrorDomain && error.code == 7 {
            // 7 = PERMISSION_DENIED
            // 콘솔 규칙이 아직 device 필드를 모르면 (게시 전) 기기 이름 없이 다시 쓴다.
            try await doc.setData(fields)
        }
        return try await box.wait(timeout: answerTimeout)
    }
}

enum CloudSignalingError: LocalizedError {
    case cameraOffline

    var errorDescription: String? {
        "카메라가 응답이 없어요. 카메라 폰에서 냥캠 앱이 켜져 있는지 확인해 주세요."
    }
}

/// 리스너 콜백 → async 결과 (한 번만 끝난다).
private final class AnswerBox {
    private let lock = NSLock()
    private var result: Result<ExchangeResult, Error>?
    private var continuation: CheckedContinuation<ExchangeResult, Error>?

    func succeed(_ value: ExchangeResult) { finish(.success(value)) }
    func fail(_ error: Error) { finish(.failure(error)) }

    private func finish(_ r: Result<ExchangeResult, Error>) {
        lock.lock()
        guard result == nil else { lock.unlock(); return }
        result = r
        let cont = continuation
        continuation = nil
        lock.unlock()
        cont?.resume(with: r)
    }

    func wait(timeout: TimeInterval) async throws -> ExchangeResult {
        try await withCheckedThrowingContinuation { cont in
            lock.lock()
            if let result { lock.unlock(); cont.resume(with: result); return }
            continuation = cont
            lock.unlock()
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { [weak self] in
                self?.fail(CloudSignalingError.cameraOffline)
            }
        }
    }
}

/// 오류가 나면 10초 뒤 다시 구독하는 Firestore 구독 (카메라 쪽 listenAsCamera용).
final class RetryingListener: NSObject, ListenerRegistration {
    var subscribe: (() -> Void)?
    var current: ListenerRegistration?
    private var stopped = false

    func retryLater() {
        current?.remove()
        current = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
            guard let self, !self.stopped else { return }
            self.subscribe?()
        }
    }

    func remove() {
        stopped = true
        current?.remove()
        current = nil
        subscribe = nil
    }
}
