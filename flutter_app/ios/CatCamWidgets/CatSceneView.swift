import SwiftUI

/// 목업(cat_widget_mockup.html)의 팔레트.
enum Mock {
    static let ink = Color(red: 1, green: 0.98, blue: 0.953)
    static let inkSoft = ink.opacity(0.72)
    static let live = Color(red: 1, green: 0.302, blue: 0.369)
    static let livePill = Color(red: 1, green: 0.702, blue: 0.733)
    static let fur = Color(red: 0.957, green: 0.635, blue: 0.349)
    static let furDark = Color(red: 0.851, green: 0.502, blue: 0.227)
    static let cream = Color(red: 1, green: 0.953, blue: 0.894)
    static let pink = Color(red: 1, green: 0.624, blue: 0.698)
    static let nose = Color(red: 1, green: 0.478, blue: 0.565)
    static let toy = Color(red: 0.486, green: 0.776, blue: 0.996)
    static let toyDark = Color(red: 0.239, green: 0.561, blue: 0.788)
    static let toy2 = Color(red: 1, green: 0.82, blue: 0.4)
    static let feather = Color(red: 1, green: 0.561, blue: 0.671)
    static let roomA = Color(red: 0.094, green: 0.122, blue: 0.161)
    static let roomB = Color(red: 0.141, green: 0.176, blue: 0.231)
    static let floor = Color(red: 0.082, green: 0.106, blue: 0.141)
    static let glass = Color(red: 0.098, green: 0.122, blue: 0.157)
}

/// CSS @keyframes의 대표 자세들. Live Activity는 계속 움직이는 애니메이션을 못 돌리고
/// 상태가 갱신될 때만 전환 애니메이션을 보여주므로, 앱이 자세 번호를 돌려가며 갱신한다.
struct CatPose {
    var paw: Double, head: Double, tail: Double, wand: Double
    var ballX: CGFloat, ballSpin: Double, wiggle: CGFloat, pupil: CGSize

    static func of(_ s: CatActivityAttributes.ContentState) -> CatPose {
        if s.mood == .nap {
            return .init(paw: 0, head: 6, tail: -14, wand: 0, ballX: 280, ballSpin: 0, wiggle: 2, pupil: .zero)
        }
        switch s.pose % 3 {
        case 1: return .init(paw: -62, head: -7, tail: 14, wand: 16, ballX: 296, ballSpin: 240, wiggle: -3, pupil: .init(width: 1.5, height: -2))
        case 2: return .init(paw: -70, head: -7, tail: 3, wand: 4, ballX: 280, ballSpin: 120, wiggle: -3, pupil: .init(width: 0, height: -2))
        default: return .init(paw: 0, head: 0, tail: -8, wand: -10, ballX: 262, ballSpin: 0, wiggle: 0, pupil: .init(width: -1.5, height: -1))
        }
    }
}

/// 목업의 CAM 화면 한 장: 방, 낚싯대·털실, 치즈, 스캔라인, 노란 감지 박스, OSD.
struct CatSceneView: View {
    let state: CatActivityAttributes.ContentState
    var cameraName = "거실"
    var showOSD = true

    var body: some View {
        GeometryReader { geo in
            let k = geo.size.width / 320
            let pose = CatPose.of(state)
            let napping = state.mood == .nap
            ZStack(alignment: .topLeading) {
                if napping {
                    // 자는 중: 움직일 게 없으니 벡터 그림 한 장
                    Group {
                        LinearGradient(colors: [Mock.roomB, Mock.roomA], startPoint: .top, endPoint: .bottom)
                        PieceShape(pieces: [.d("M230,0 L300,0 L260,110 L190,110 Z")]).fill(.white.opacity(0.06))
                        PieceShape(pieces: [.rect(0, 138, 320, 22)]).fill(Mock.floor)
                        PieceShape(pieces: [.ellipse(165, 146, 70, 6)]).fill(.black.opacity(0.25))
                        ball(pose, k)
                        CatBody(pose: pose, napping: true, k: k)
                    }
                } else {
                    // 노는 중: 목업 애니메이션 10컷 중 지금 컷
                    FrameImage(prefix: "scene", frame: state.frame)
                }

                ScanLines().fill(.white.opacity(0.035))

                detectionBox(k)

                if showOSD {
                    osd(k)
                }
            }
        }
        .aspectRatio(2, contentMode: .fit)
    }

    private func wand(_ pose: CatPose, _ k: CGFloat) -> some View {
        let pivot = CGPoint(x: 70, y: -6)
        let tip = CGPoint(x: 70, y: 56)
        return ZStack {
            PieceShape(pieces: [.line(70, -6, 70, 52)], angle: pose.wand, pivot: pivot)
                .stroke(Mock.ink.opacity(0.8), lineWidth: 1.2 * k)
            PieceShape(pieces: [.ellipse(65, 62, 4, 11, rot: 20, about: tip)], angle: pose.wand, pivot: pivot).fill(Mock.feather)
            PieceShape(pieces: [.ellipse(75, 62, 4, 11, rot: -20, about: tip)], angle: pose.wand, pivot: pivot).fill(Mock.toy)
            PieceShape(pieces: [.ellipse(70, 64, 3.5, 12), .circle(70, 55, 4)], angle: pose.wand, pivot: pivot).fill(Mock.toy2)
        }
    }

    private func ball(_ pose: CatPose, _ k: CGFloat) -> some View {
        let off = CGSize(width: pose.ballX, height: 146)
        return ZStack {
            PieceShape(pieces: [.circle(0, -9, 9)], angle: pose.ballSpin, offset: off).fill(Mock.toy)
            PieceShape(pieces: [.d("M-8,-12 Q0,-4 8,-12 M-9,-7 Q0,0 9,-7 M-4,-17 Q2,-9 -2,-1")], angle: pose.ballSpin, offset: off)
                .stroke(Mock.toyDark, lineWidth: 1.3 * k)
        }
    }

    private func detectionBox(_ k: CGFloat) -> some View {
        let box = CGRect(x: 99, y: 35, width: 141, height: 115)
        return ZStack(alignment: .topLeading) {
            PieceShape(pieces: [.rect(box.minX, box.minY, box.width, box.height, r: 4)])
                .stroke(Mock.toy2, lineWidth: 1.5)
            Text("고양이 \(state.confidence)%")
                .font(.system(size: max(8, 10 * k), weight: .bold, design: .rounded))
                .foregroundStyle(Mock.floor)
                .padding(.horizontal, 4 * k)
                .background(Mock.toy2, in: UnevenRoundedCorners(r: 3 * k))
                .offset(x: box.minX * k - 0.75, y: box.minY * k - max(8, 10 * k) - 4 * k)
        }
    }

    private func osd(_ k: CGFloat) -> some View {
        let font = Font.system(size: max(7, 9 * k), weight: .medium, design: .rounded).monospacedDigit()
        return HStack {
            Text("CAM 01 · \(cameraName)")
            Spacer()
            Text(state.since, style: .timer)
                .multilineTextAlignment(.trailing)
        }
        .font(font)
        .foregroundStyle(.white.opacity(0.75))
        .padding(.horizontal, 8 * k)
        .padding(.top, 5 * k)
    }
}

/// 고양이 본체 (꼬리·엉덩이·앞발·머리). viewBox를 바꾸면 얼굴만 잘라서 아이콘으로도 쓴다.
struct CatBody: View {
    let pose: CatPose
    var napping = false
    var k: CGFloat
    var viewBox = CGRect(x: 0, y: 0, width: 320, height: 160)

    var body: some View {
        let vb = viewBox
        let headPivot = CGPoint(x: 122, y: 100)
        ZStack {
            PieceShape(pieces: [.d("M206,128 C236,124 244,96 232,78 C228,72 222,76 226,82 C234,96 226,114 204,118 Z")],
                       angle: pose.tail, pivot: .init(x: 208, y: 128), viewBox: vb).fill(Mock.fur)
            Group {
                PieceShape(pieces: [.ellipse(172, 120, 44, 26), .ellipse(196, 140, 14, 6)],
                           offset: .init(width: 0, height: pose.wiggle), viewBox: vb).fill(Mock.fur)
                PieceShape(pieces: [.d("M150,104 q8,-6 16,0 M170,100 q8,-6 16,0 M190,104 q6,-5 12,0")],
                           offset: .init(width: 0, height: pose.wiggle), viewBox: vb)
                    .stroke(Mock.furDark, style: .init(lineWidth: 3 * k, lineCap: .round))
            }
            PieceShape(pieces: [.ellipse(148, 140, 11, 6)], viewBox: vb).fill(Mock.cream)
            PieceShape(pieces: [.rect(120, 108, 15, 34, r: 7.5)], angle: pose.paw, pivot: .init(x: 128, y: 112), viewBox: vb).fill(Mock.fur)
            PieceShape(pieces: [.ellipse(127.5, 140, 9, 6)], angle: pose.paw, pivot: .init(x: 128, y: 112), viewBox: vb).fill(Mock.cream)

            // 머리
            Group {
                head([.d("M100,78 L104,52 L120,70 Z"), .d("M134,70 L148,52 L148,78 Z"), .ellipse(124, 90, 30, 25)]).fill(Mock.fur)
                head([.d("M104,72 L106,59 L114,68 Z"), .d("M138,68 L146,59 L145,72 Z")]).fill(Mock.pink)
                head([.d("M112,68 q4,6 0,10 M124,66 v10 M136,68 q-4,6 0,10")])
                    .stroke(Mock.furDark, style: .init(lineWidth: 3 * k, lineCap: .round))
                head([.ellipse(124, 101, 13, 9)]).fill(Mock.cream)
                if napping {
                    head([.d("M106,89 q6,5 12,0 M130,89 q6,5 12,0")])
                        .stroke(Mock.floor, style: .init(lineWidth: 2.2 * k, lineCap: .round))
                } else {
                    head([.ellipse(112, 88, 6, 7), .ellipse(136, 88, 6, 7)]).fill(Mock.floor)
                    PieceShape(pieces: [.circle(110, 85, 2.2), .circle(134, 85, 2.2)],
                               angle: pose.head, pivot: headPivot, offset: pose.pupil, viewBox: vb).fill(.white)
                }
                head([.d("M121,97 h6 l-3,3 z")]).fill(Mock.nose)
                head([.d("M124,100 q-3,5 -7,3 M124,100 q3,5 7,3")])
                    .stroke(Mock.floor, style: .init(lineWidth: 1.4 * k, lineCap: .round))
                head([.ellipse(103, 98, 5, 3), .ellipse(145, 98, 5, 3)]).fill(Mock.pink.opacity(0.55))
                head([.d("M96,96 h-12 M96,100 l-11,3 M152,96 h12 M152,100 l11,3")])
                    .stroke(Mock.ink.opacity(0.8), lineWidth: 1 * k)
            }
        }
    }

    private func head(_ pieces: [Piece]) -> PieceShape {
        PieceShape(pieces: pieces, angle: pose.head, pivot: .init(x: 122, y: 100), viewBox: viewBox)
    }
}

/// Dynamic Island·앱 아이콘 자리에 쓰는 치즈 얼굴.
struct CatFaceView: View {
    let state: CatActivityAttributes.ContentState

    var body: some View {
        GeometryReader { geo in
            if state.mood == .nap {
                CatBody(pose: CatPose.of(state), napping: true, k: geo.size.width / 88,
                        viewBox: CGRect(x: 80, y: 46, width: 88, height: 88))
            } else {
                FrameImage(prefix: "face", frame: state.frame)
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

struct ScanLines: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        var y = rect.minY
        while y < rect.maxY { p.addRect(.init(x: rect.minX, y: y, width: rect.width, height: 1)); y += 3 }
        return p
    }
}

/// 감지 라벨: 왼쪽 아래만 각진 말풍선 모양 (border-radius: 3px 3px 3px 0).
struct UnevenRoundedCorners: Shape {
    var r: CGFloat
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: .init(x: rect.minX, y: rect.maxY))
        p.addLine(to: .init(x: rect.minX, y: rect.minY + r))
        p.addQuadCurve(to: .init(x: rect.minX + r, y: rect.minY), control: .init(x: rect.minX, y: rect.minY))
        p.addLine(to: .init(x: rect.maxX - r, y: rect.minY))
        p.addQuadCurve(to: .init(x: rect.maxX, y: rect.minY + r), control: .init(x: rect.maxX, y: rect.minY))
        p.addLine(to: .init(x: rect.maxX, y: rect.maxY - r))
        p.addQuadCurve(to: .init(x: rect.maxX - r, y: rect.maxY), control: .init(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// 목업 오른쪽 아래의 노란 이퀄라이저 막대. 자세마다 높이를 바꿔 "들썩이는" 느낌.
struct MeterView: View {
    let state: CatActivityAttributes.ContentState
    var height: CGFloat = 26

    var body: some View {
        if state.mood == .nap {
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(0..<5, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Mock.toy2)
                        .frame(width: 4, height: height * (i % 2 == 0 ? 0.2 : 0.25))
                }
            }
            .frame(height: height, alignment: .bottom)
        } else {
            FrameImage(prefix: "meter", frame: state.frame)
                .frame(height: height)
        }
    }
}

/// 목업 헤더의 앱 아이콘 (주황 네모 + 고양이 머리 실루엣).
struct AppGlyph: View {
    var size: CGFloat = 20
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.3)
            .fill(Mock.fur)
            .frame(width: size, height: size)
            .overlay(
                PieceShape(pieces: [.d("M1 11V2l3 3h5l3-3v9z")], viewBox: .init(x: 0, y: 0, width: 13, height: 12))
                    .fill(Mock.floor)
                    .frame(width: size * 0.65, height: size * 0.6)
            )
    }
}

/// 프레임 애니메이션 한 컷: 위젯 에셋의 scene0~9 / face0~9 / meter0~9 (tools/live_frames로 생성).
/// 앱이 1초마다 ContentState.frame을 올려서 컷이 넘어간다.
struct FrameImage: View {
    let prefix: String
    let frame: Int

    var body: some View {
        Image("\(prefix)\(((frame % 10) + 10) % 10)")
            .resizable()
            .scaledToFit()
            .accessibilityHidden(true)
    }
}
