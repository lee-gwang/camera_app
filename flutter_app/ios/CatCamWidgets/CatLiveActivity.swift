import ActivityKit
import SwiftUI
import WidgetKit

@main
struct CatCamWidgetsBundle: WidgetBundle {
    var body: some Widget {
        CatLiveActivity()
    }
}

/// 잠금화면·다이나믹 아일랜드의 냥캠 Live Activity.
/// 잠금화면 카드는 cat_widget_mockup.html의 .widget 카드를 옮긴 것. 단, Live Activity는
/// 높이가 160pt로 제한돼서 목업의 세로 배치(헤더 → CAM → 메시지)를 헤더 + [CAM | 메시지] 가로 배치로 접었다.
struct CatLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CatActivityAttributes.self) { context in
            LockScreenCard(attributes: context.attributes, state: context.state)
                .activityBackgroundTint(Mock.glass.opacity(0.72))
                .activitySystemActionForegroundColor(Mock.ink)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        AppGlyph(size: 18)
                        Text("냥캠 · \(context.attributes.cameraName)")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    LivePill(napping: context.state.mood == .nap).padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 10) {
                        CatSceneView(state: context.state, cameraName: context.attributes.cameraName, showOSD: false)
                            .frame(height: 74)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(context.state.message)
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .lineLimit(2)
                                .minimumScaleFactor(0.85)
                            DetailLine(state: context.state)
                            MeterView(state: context.state, height: 16)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .foregroundStyle(Mock.ink)
                }
            } compactLeading: {
                CatFaceView(state: context.state)
                    .frame(width: 24, height: 24)
                    .background(Mock.fur.opacity(0.25), in: Circle())
            } compactTrailing: {
                HStack(spacing: 4) {
                    Circle().fill(context.state.mood == .nap ? Mock.toy : Mock.live).frame(width: 6, height: 6)
                    Text(context.state.since, style: .timer)
                        .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Mock.livePill)
                        .frame(maxWidth: 40)
                }
            } minimal: {
                CatFaceView(state: context.state)
                    .frame(width: 22, height: 22)
            }
            .keylineTint(Mock.fur)
        }
    }
}

struct LockScreenCard: View {
    let attributes: CatActivityAttributes
    let state: CatActivityAttributes.ContentState

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 7) {
                AppGlyph()
                Text("냥캠 · \(attributes.cameraName)")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                Spacer()
                LivePill(napping: state.mood == .nap)
            }
            HStack(alignment: .center, spacing: 12) {
                CatSceneView(state: state, cameraName: attributes.cameraName)
                    .frame(height: 92)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 4) {
                    Text(state.message)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .lineLimit(3)
                        .minimumScaleFactor(0.85)
                    DetailLine(state: state)
                    Spacer(minLength: 0)
                    MeterView(state: state, height: 22)
                }
                .frame(maxWidth: .infinity, maxHeight: 92, alignment: .leading)
            }
        }
        .foregroundStyle(Mock.ink)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}

/// "낚싯대 장난감 · 3:12째 사냥 중" — 경과 시간은 시스템 타이머라 앱이 갱신 안 해도 흐른다.
struct DetailLine: View {
    let state: CatActivityAttributes.ContentState

    var body: some View {
        (Text("\(state.detail) · ") +
         Text(state.since, style: .timer) +
         Text(state.petStatus != nil ? "째" : state.mood == .nap ? "째 쿨쿨" : "째 사냥 중"))
            .font(.system(size: 12, design: .rounded).monospacedDigit())
            .foregroundStyle(Mock.inkSoft)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }
}

struct LivePill: View {
    var napping = false

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(napping ? Mock.toy : Mock.live).frame(width: 7, height: 7)
            Text(napping ? "ZZZ" : "LIVE")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .tracking(0.9)
        }
        .foregroundStyle(napping ? Mock.toy : Mock.livePill)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background((napping ? Mock.toy : Mock.live).opacity(0.18), in: Capsule())
    }
}
