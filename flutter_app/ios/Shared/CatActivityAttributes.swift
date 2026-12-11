import ActivityKit
import Foundation

/// 앱과 위젯 확장이 같이 쓰는 Live Activity 데이터.
/// 지금은 앱의 테스트 버튼이 가짜 상태를 넣는다. 나중에 카메라 폰이 고양이를 감지하면
/// 같은 ContentState를 (푸시나 앱에서) 갱신하고, 감지 사진은 별도 필드로 붙이면 된다.
@available(iOS 16.1, *)
struct CatActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        enum Mood: String, Codable, Hashable { case play, nap }

        var mood: Mood
        /// 같은 mood 안의 자세 번호 (낮잠 벡터 그림용).
        var pose: Int
        /// 애니메이션 컷 번호. 앱이 1초마다 올리면 위젯이 scene/face/meter N번 그림을 보여준다.
        var frame: Int = 0
        var message: String
        var detail: String
        var confidence: Int
        /// 이 상태가 시작된 시각 — 위젯에서 "3:12째" 같은 경과 시간이 시스템 타이머로 계속 흐른다.
        var since: Date
        /// 가족이 기록 탭에서 고른 지금 상태 (예: "산책 중"). 있으면 감지 문구 대신 이걸 보여준다.
        var petStatus: String? = nil
        /// 애니메이션 동작 모드 (play / sleep / walk / hospital / home / bath / eat / groom).
        var animMode: String = "play"
        /// 고양이 스킨 (classic / nanobanana).
        var skin: String = "nanobanana"
        /// 코드 벡터 품종 ID (cheese_tabby .. sphynx).
        var breed: String = "cheese_tabby"
    }

    var catName: String
    var cameraName: String
}

@available(iOS 16.1, *)
extension CatActivityAttributes.ContentState {
    static func play(pose: Int, since: Date) -> Self {
        .init(mood: .play, pose: pose, message: "치즈가 장난감이랑 놀고 있어요",
              detail: "낚싯대 장난감", confidence: [98, 97, 99][pose % 3], since: since)
    }

    static func nap(since: Date) -> Self {
        .init(mood: .nap, pose: 0, message: "치즈가 꿀잠 자는 중이에요",
              detail: "방석 위", confidence: 96, since: since)
    }
}
