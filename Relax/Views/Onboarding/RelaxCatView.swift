import SwiftUI

/// 로고 고양이(앱 아이콘과 같은 그림). 200 단위 좌표로 그리고 크기에 맞춰 줄인다.
/// `.wave`: 눈을 뜨고 오른쪽 앞발을 들어 두 번 흔든 뒤 내려놓는다(6초마다 되풀이).
/// `.sleep`: 아이콘처럼 눈 감고 자는 모습.
struct RelaxCatView: View {
    enum Mode { case wave, sleep }

    var mode: Mode = .wave
    var size: CGFloat = 168

    var body: some View {
        Group {
            if mode == .sleep {
                CatCanvas(pose: .sleeping, size: size)
            } else if Motion.reduceMotion {
                // 동작 줄이기: 손을 든 채로 멈춘 모습
                CatCanvas(pose: .waving, size: size)
            } else {
                KeyframeAnimator(initialValue: CatPose.sleeping, repeating: true) { pose in
                    CatCanvas(pose: pose, size: size)
                } keyframes: { _ in
                    // 6초 한 바퀴. 비율은 시안 CSS(11% 눈 뜨기 · 16% 앞발 · 27~62% 흔들기 · 70% 내리기 · 86% 눈 감기)와 같다.
                    KeyframeTrack(\.eyes) {
                        LinearKeyframe(0, duration: 0.66)
                        CubicKeyframe(1, duration: 0.3)
                        LinearKeyframe(1, duration: 4.2)
                        CubicKeyframe(0, duration: 0.36)
                        LinearKeyframe(0, duration: 0.48)
                    }
                    KeyframeTrack(\.rise) {
                        LinearKeyframe(92, duration: 0.96)
                        CubicKeyframe(-4, duration: 0.48)
                        CubicKeyframe(0, duration: 0.18)
                        LinearKeyframe(0, duration: 2.58)
                        CubicKeyframe(92, duration: 0.48)
                        LinearKeyframe(92, duration: 1.32)
                    }
                    KeyframeTrack(\.angle) {
                        LinearKeyframe(0, duration: 1.62)
                        CubicKeyframe(-12, duration: 0.36)
                        CubicKeyframe(10, duration: 0.36)
                        CubicKeyframe(-12, duration: 0.36)
                        CubicKeyframe(10, duration: 0.36)
                        CubicKeyframe(-6, duration: 0.36)
                        CubicKeyframe(0, duration: 0.3)
                        LinearKeyframe(0, duration: 2.28)
                    }
                }
            }
        }
        .frame(width: size, height: size)
        // 작은 아이콘(설정 목록 흉내)에는 그림자를 넣지 않는다.
        .shadow(color: .black.opacity(size > 60 ? 0.55 : 0), radius: 9, y: 14)
        .accessibilityElement()
        .accessibilityLabel(mode == .wave ? L("손 흔드는 Relax 고양이") : L("낮잠 자는 Relax 고양이"))
    }
}

/// 고양이 한 순간의 모습
struct CatPose {
    /// 눈 뜬 정도 0(감음) ~ 1(뜸)
    var eyes: Double
    /// 앞발이 내려간 만큼(200 단위). 92 면 화면 밖.
    var rise: Double
    /// 앞발 기울기(도)
    var angle: Double

    static let sleeping = CatPose(eyes: 0, rise: 92, angle: 0)
    static let waving = CatPose(eyes: 1, rise: 0, angle: 0)
}

struct CatCanvas: View {
    let pose: CatPose
    let size: CGFloat

    private static let black = Color(hex: 0x141416)
    private static let lid = Color(hex: 0xFFD9B0)
    private static let bean = Color(hex: 0xFFB3A3)

    var body: some View {
        Canvas { context, canvasSize in
            context.scaleBy(x: canvasSize.width / 200, y: canvasSize.height / 200)
            let square = Path(roundedRect: CGRect(x: 0, y: 0, width: 200, height: 200), cornerRadius: 45, style: .continuous)
            context.clip(to: square)

            // 바탕: 갈색 그라데이션 + 위쪽 광택
            context.fill(square, with: .linearGradient(
                Gradient(colors: [Color(hex: 0xA4785D), Color(hex: 0x6F4B39)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: 200)
            ))
            context.fill(square, with: .linearGradient(
                Gradient(stops: [.init(color: .white.opacity(0.18), location: 0), .init(color: .white.opacity(0), location: 0.3)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: 200)
            ))
            context.fill(Self.notch, with: .color(.black))

            // 머리 · 귀
            context.fill(Self.ear(left: true), with: .color(Self.black))
            context.fill(Self.ear(left: false), with: .color(Self.black))
            context.fill(Path(ellipseIn: CGRect(x: 20, y: 110, width: 160, height: 160)), with: .color(Self.black))

            // 감은 눈(눈을 뜨기 시작하면 사라진다)
            let lidOpacity = max(0, 1 - pose.eyes * 2.5)
            if lidOpacity > 0 {
                var lids = Path()
                lids.move(to: CGPoint(x: 62, y: 149))
                lids.addQuadCurve(to: CGPoint(x: 90, y: 153), control: CGPoint(x: 76, y: 161))
                lids.move(to: CGPoint(x: 110, y: 153))
                lids.addQuadCurve(to: CGPoint(x: 138, y: 149), control: CGPoint(x: 124, y: 161))
                context.opacity = lidOpacity
                context.stroke(lids, with: .color(Self.lid), style: StrokeStyle(lineWidth: 7, lineCap: .round))
                context.opacity = 1
            }

            // 뜬 눈: 가운데 줄(151)을 기준으로 위아래로 열린다
            if pose.eyes > 0.02 {
                var eyes = context
                eyes.translateBy(x: 0, y: 151)
                eyes.scaleBy(x: 1, y: max(0.08, pose.eyes))
                eyes.translateBy(x: 0, y: -151)
                for (cx, px, gx) in [(76.0, 77.0, 79.5), (124.0, 123.0, 125.5)] {
                    eyes.fill(Path(ellipseIn: CGRect(x: cx - 10, y: 139, width: 20, height: 24)), with: .color(Self.lid))
                    eyes.fill(Path(ellipseIn: CGRect(x: px - 6, y: 147, width: 12, height: 12)), with: .color(Self.black))
                    eyes.fill(Path(ellipseIn: CGRect(x: gx - 2.2, y: 147.8, width: 4.4, height: 4.4)), with: .color(.white))
                }
            }

            // 꼬리(흰 끝)
            var tail = Path()
            tail.move(to: CGPoint(x: 24, y: 200))
            tail.addCurve(to: CGPoint(x: 100, y: 172), control1: CGPoint(x: 26, y: 182), control2: CGPoint(x: 58, y: 172))
            tail.addCurve(to: CGPoint(x: 180, y: 196), control1: CGPoint(x: 142, y: 172), control2: CGPoint(x: 172, y: 180))
            tail.addLine(to: CGPoint(x: 180, y: 200))
            tail.closeSubpath()
            context.fill(tail, with: .color(Color(hex: 0x2A2A2E)))
            var tip = Path()
            tip.move(to: CGPoint(x: 24, y: 200))
            tip.addCurve(to: CGPoint(x: 52, y: 175), control1: CGPoint(x: 25, y: 188), control2: CGPoint(x: 36, y: 179))
            tip.addCurve(to: CGPoint(x: 50, y: 200), control1: CGPoint(x: 46, y: 184), control2: CGPoint(x: 46, y: 193))
            tip.closeSubpath()
            context.fill(tip, with: .color(.white))

            // 앞발: 아래에서 올라와 (157, 208)을 축으로 흔든다
            if pose.rise < 90 {
                var paw = context
                paw.translateBy(x: 0, y: pose.rise)
                paw.translateBy(x: 157, y: 208)
                paw.rotate(by: .degrees(pose.angle))
                paw.translateBy(x: -157, y: -208)
                var arm = Path()
                arm.move(to: CGPoint(x: 137, y: 214))
                arm.addLine(to: CGPoint(x: 137, y: 134))
                arm.addArc(center: CGPoint(x: 157, y: 134), radius: 20, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                arm.addLine(to: CGPoint(x: 177, y: 214))
                arm.closeSubpath()
                paw.fill(arm, with: .color(Self.black))
                paw.stroke(arm, with: .color(Color(hex: 0x3B3B41)), lineWidth: 2)
                paw.fill(Path(ellipseIn: CGRect(x: 148, y: 138.5, width: 18, height: 15)), with: .color(Self.bean))
                for (x, y) in [(145.0, 129.0), (157.0, 124.0), (169.0, 129.0)] {
                    paw.fill(Path(ellipseIn: CGRect(x: x - 4, y: y - 4, width: 8, height: 8)), with: .color(Self.bean))
                }
            }
        }
        .frame(width: size, height: size)
        .overlay {
            RoundedRectangle(cornerRadius: 45 * size / 200, style: .continuous)
                .strokeBorder(.white.opacity(0.55), lineWidth: max(0.75, 1.5 * size / 200))
        }
    }

    /// 위쪽 가운데 검은 노치
    private static let notch: Path = {
        var path = Path()
        path.move(to: CGPoint(x: 34, y: 0))
        path.addLine(to: CGPoint(x: 166, y: 0))
        path.addCurve(to: CGPoint(x: 146, y: 20), control1: CGPoint(x: 152, y: 0), control2: CGPoint(x: 146, y: 7))
        path.addLine(to: CGPoint(x: 146, y: 28))
        path.addCurve(to: CGPoint(x: 122, y: 52), control1: CGPoint(x: 146, y: 42), control2: CGPoint(x: 136, y: 52))
        path.addLine(to: CGPoint(x: 78, y: 52))
        path.addCurve(to: CGPoint(x: 54, y: 28), control1: CGPoint(x: 64, y: 52), control2: CGPoint(x: 54, y: 42))
        path.addLine(to: CGPoint(x: 54, y: 20))
        path.addCurve(to: CGPoint(x: 34, y: 0), control1: CGPoint(x: 54, y: 7), control2: CGPoint(x: 48, y: 0))
        path.closeSubpath()
        return path
    }()

    /// 귀. 오른쪽은 왼쪽을 가운데(100) 기준으로 뒤집은 모양.
    private static func ear(left: Bool) -> Path {
        func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: left ? x : 200 - x, y: y) }
        var path = Path()
        path.move(to: p(40, 150))
        path.addCurve(to: p(52, 100), control1: p(40, 128), control2: p(44, 108))
        path.addCurve(to: p(64, 98), control1: p(55, 95), control2: p(60, 95))
        path.addCurve(to: p(94, 122), control1: p(76, 106), control2: p(88, 116))
        path.closeSubpath()
        return path
    }
}

#if DEBUG
#Preview("고양이") {
    HStack(spacing: 20) {
        RelaxCatView(mode: .wave)
        RelaxCatView(mode: .sleep)
    }
    .padding(30)
    .background(.black)
}
#endif
