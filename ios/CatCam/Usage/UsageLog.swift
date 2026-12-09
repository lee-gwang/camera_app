import FirebaseAuth
import FirebaseFirestore
import Foundation

/// 사용자별 하루 사용량 기록 (대시보드용, 안드로이드 UsageLog.kt와 동일).
/// - 사용자 = Firebase 익명 로그인 uid (앱 설치마다 하나)
/// - 문서: `usage/{uid}/days/{yyyy-MM-dd}` (기기 현지 날짜), merge + increment
/// - 뷰어 연결 1회가 끝날 때 쓰기 1번. 기록이 실패해도 시청에는 영향 없음 (로그만 남김).
enum UsageLog {
    /// 앱 시작 시: Firebase가 설정돼 있고 로그인 전이면 익명 로그인.
    static func ensureSignedIn() {
        guard CloudSignaling.isAvailable, Auth.auth().currentUser == nil else { return }
        Auth.auth().signInAnonymously { _, error in
            if let error { print("UsageLog anonymous sign-in failed: \(error)") }
        }
    }

    /// 뷰어의 연결 시도 1회. `onConnected()` 후 `finish()`면 성공, 바로 `finish()`면 실패.
    final class Session {
        private let cameraId: String
        private let lock = NSLock()
        private var connectedAt: Date?
        private var finished = false
        private var link: LinkStats?

        init(cameraId: String) { self.cameraId = cameraId }

        var isOpen: Bool {
            lock.lock(); defer { lock.unlock() }
            return !finished
        }

        func onConnected() {
            lock.lock(); defer { lock.unlock() }
            if !finished, connectedAt == nil { connectedAt = Date() }
        }

        /// 연결 중 주기적으로: 마지막으로 본 경로·누적 수신 바이트.
        func updateLink(_ stats: LinkStats) {
            lock.lock(); defer { lock.unlock() }
            if !finished { link = stats }
        }

        /// 연결이 끝났을 때 (실패·끊김·사용자가 끊음). 여러 번 불러도 한 번만 기록.
        func finish() {
            lock.lock()
            guard !finished else { lock.unlock(); return }
            finished = true
            let start = connectedAt
            let link = self.link
            lock.unlock()
            guard CloudSignaling.isAvailable else { return }
            let watch = start.map { Int64(Date().timeIntervalSince($0)) } ?? 0
            UsageLog.write(success: start != nil, watchSeconds: watch, cameraId: cameraId, link: link)
        }
    }

    private static func write(success: Bool, watchSeconds: Int64, cameraId: String, link: LinkStats?) {
        guard let uid = Auth.auth().currentUser?.uid else {
            print("UsageLog: not signed in, skip usage")
            return
        }
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        let now = Date()
        let day = f.string(from: now)
        // Firestore 무료 한도는 미국 태평양 날짜 기준으로 초기화 → 대시보드가 그 날짜로 다시 묶을 수 있게.
        f.timeZone = TimeZone(identifier: "America/Los_Angeles")
        let quotaDay = f.string(from: now)
        let bytes = link?.bytesReceived ?? 0
        var data: [String: Any] = [
            "connectAttempts": FieldValue.increment(Int64(1)),
            "connectSuccess": FieldValue.increment(Int64(success ? 1 : 0)),
            "connectFail": FieldValue.increment(Int64(success ? 0 : 1)),
            "watchSeconds": FieldValue.increment(watchSeconds),
            "bytesReceived": FieldValue.increment(bytes),
            "platform": "ios",
            "cameraIds": FieldValue.arrayUnion([cameraId]),
            "quotaAttempts": [quotaDay: FieldValue.increment(Int64(1))],
        ]
        // 경로별 연결 수 (routeDirect/routeStun/routeTurn), TURN이면 중계 바이트도 따로.
        if let link {
            data["route" + link.route.prefix(1).uppercased() + link.route.dropFirst()] = FieldValue.increment(Int64(1))
            if link.route == LinkStats.turn { data["turnBytes"] = FieldValue.increment(bytes) }
        }
        Firestore.firestore()
            .collection("usage").document(uid).collection("days").document(day)
            .setData(data, merge: true) { error in
                if let error { print("UsageLog write failed: \(error)") }
            }
    }
}
