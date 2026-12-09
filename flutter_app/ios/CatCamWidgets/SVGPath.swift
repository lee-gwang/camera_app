import SwiftUI

/// 목업 HTML의 SVG 조각을 그대로 옮겨 쓰기 위한 아주 작은 SVG path 파서.
/// 지원: M m L l H h V v C c Q q Z z (목업에 쓰인 것만).
enum SVGPath {
    static func parse(_ d: String) -> Path {
        var path = Path()
        let tokens = tokenize(d)
        var i = 0
        var cmd: Character = "M"
        var cur = CGPoint.zero
        var start = CGPoint.zero

        func num() -> CGFloat {
            guard i < tokens.count, case let .number(v) = tokens[i] else { return 0 }
            i += 1
            return v
        }
        func hasNumber() -> Bool {
            if i < tokens.count, case .number = tokens[i] { return true }
            return false
        }

        while i < tokens.count {
            if case let .command(c) = tokens[i] { cmd = c; i += 1 }
            let rel = cmd.isLowercase
            let base = rel ? cur : .zero
            switch cmd {
            case "M", "m":
                cur = CGPoint(x: base.x + num(), y: base.y + num())
                start = cur
                path.move(to: cur)
                cmd = rel ? "l" : "L" // 이어지는 좌표쌍은 선
            case "L", "l":
                cur = CGPoint(x: base.x + num(), y: base.y + num())
                path.addLine(to: cur)
            case "H", "h":
                cur = CGPoint(x: (rel ? cur.x : 0) + num(), y: cur.y)
                path.addLine(to: cur)
            case "V", "v":
                cur = CGPoint(x: cur.x, y: (rel ? cur.y : 0) + num())
                path.addLine(to: cur)
            case "C", "c":
                let c1 = CGPoint(x: base.x + num(), y: base.y + num())
                let c2 = CGPoint(x: base.x + num(), y: base.y + num())
                cur = CGPoint(x: base.x + num(), y: base.y + num())
                path.addCurve(to: cur, control1: c1, control2: c2)
            case "Q", "q":
                let c1 = CGPoint(x: base.x + num(), y: base.y + num())
                cur = CGPoint(x: base.x + num(), y: base.y + num())
                path.addQuadCurve(to: cur, control: c1)
            case "Z", "z":
                path.closeSubpath()
                cur = start
                if hasNumber() { i += 1 } // 잘못된 입력에서 무한 반복 방지
            default:
                i += 1
            }
        }
        return path
    }

    private enum Token { case command(Character), number(CGFloat) }

    private static func tokenize(_ d: String) -> [Token] {
        var out: [Token] = []
        var buf = ""
        func flush() {
            if let v = Double(buf) { out.append(.number(CGFloat(v))) }
            buf = ""
        }
        for ch in d {
            if ch.isLetter, ch != "e" {
                flush(); out.append(.command(ch))
            } else if ch == "-" {
                if !buf.isEmpty, buf.last != "e" { flush() }
                buf.append(ch)
            } else if ch == "," || ch == " " || ch == "\n" {
                flush()
            } else {
                buf.append(ch)
            }
        }
        flush()
        return out
    }
}

/// 목업 viewBox(기본 0 0 320 160) 좌표로 정의한 도형 조각.
enum Piece {
    case d(String)
    case ellipse(CGFloat, CGFloat, CGFloat, CGFloat, rot: Double = 0, about: CGPoint = .zero)
    case circle(CGFloat, CGFloat, CGFloat)
    case rect(CGFloat, CGFloat, CGFloat, CGFloat, r: CGFloat = 0)
    case line(CGFloat, CGFloat, CGFloat, CGFloat)

    var path: Path {
        switch self {
        case let .d(s):
            return SVGPath.parse(s)
        case let .ellipse(cx, cy, rx, ry, rot, about):
            let p = Path(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
            guard rot != 0 else { return p }
            let t = CGAffineTransform(translationX: about.x, y: about.y)
                .rotated(by: rot * .pi / 180)
                .translatedBy(x: -about.x, y: -about.y)
            return p.applying(t)
        case let .circle(cx, cy, r):
            return Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        case let .rect(x, y, w, h, r):
            return Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
        case let .line(x1, y1, x2, y2):
            var p = Path(); p.move(to: .init(x: x1, y: y1)); p.addLine(to: .init(x: x2, y: y2)); return p
        }
    }
}

/// 조각들을 하나의 Shape로: pivot 기준 회전 → offset 이동 → viewBox를 실제 크기로 맞춤.
/// angle/offset이 animatable이라 Live Activity가 상태를 바꿀 때 자세가 부드럽게 넘어간다.
struct PieceShape: Shape {
    var pieces: [Piece]
    var angle: Double = 0
    var pivot: CGPoint = .zero
    var offset: CGSize = .zero
    var viewBox = CGRect(x: 0, y: 0, width: 320, height: 160)

    var animatableData: AnimatablePair<Double, AnimatablePair<CGFloat, CGFloat>> {
        get { .init(angle, .init(offset.width, offset.height)) }
        set { angle = newValue.first; offset = .init(width: newValue.second.first, height: newValue.second.second) }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        for piece in pieces { p.addPath(piece.path) }
        let pose = CGAffineTransform(translationX: pivot.x, y: pivot.y)
            .rotated(by: angle * .pi / 180)
            .translatedBy(x: -pivot.x, y: -pivot.y)
            .concatenating(CGAffineTransform(translationX: offset.width, y: offset.height))
        let fit = CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: rect.width / viewBox.width, y: rect.height / viewBox.height)
            .translatedBy(x: -viewBox.minX, y: -viewBox.minY)
        return p.applying(pose.concatenating(fit))
    }
}
