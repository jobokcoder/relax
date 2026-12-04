import AppKit
import SwiftUI

/// 눈금자 피커 (개발 지시문 3-6). 높이 90: 위 30 은 핀 알약 자리, 아래 60 에 눈금.
struct RulerView: View {
    @ObservedObject var ruler: RulerState
    let engine: TimerEngine
    let pinSeconds: Int

    var body: some View {
        let pos = ruler.pos
        let hoverX = ruler.isDragging ? nil : ruler.hoverX
        let accent = Theme.accent

        ZStack(alignment: .top) {
            Canvas { context, size in
                let spacing = TimerEngine.spacing
                let cx = size.width / 2
                // 돋보기 초점: 끄는 중이면 핀, 마우스만 올려 둔 상태면 커서
                let focus = hoverX.map(Double.init) ?? cx
                let lo = max(0, Int((pos - cx / spacing).rounded(.down)) - 1)
                let hi = min(90, Int((pos + cx / spacing).rounded(.up)) + 1)
                guard lo <= hi else { return }
                for minute in lo...hi {
                    let x = cx + (Double(minute) - pos) * spacing
                    let scale = 1 + 0.85 * exp(-pow((x - focus) / 36, 2))
                    let height = (minute % 5 == 0 ? 30.0 : 17.0) * scale
                    let rect = CGRect(x: x - 1.5, y: size.height - height, width: 3, height: height)
                    let lit = Double(minute) <= pos + 0.01
                    context.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(lit ? accent : Theme.tickOff))
                }
            }
            .padding(.top, 30)
            // 양 끝은 페이드 마스크로 흐리게
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: 0.16),
                        .init(color: .black, location: 0.84),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            }

            RulerPin(seconds: pinSeconds)
                .allowsHitTesting(false)

            RulerInput(engine: engine)
        }
        .frame(height: 90)
        .accessibilityElement()
        .accessibilityLabel("타이머 시간(분)")
        .accessibilityValue(TimerEngine.label(seconds: pinSeconds))
        .accessibilityAdjustableAction { direction in
            engine.step(minutes: direction == .increment ? 1 : -1)
        }
    }
}

/// 가운데 고정 핀: 강조색 알약("18분", "2분 30초") + 흰 핀(3×58).
/// 흰 핀은 움직이지 않는다. 숫자가 바뀌면 알약이 위로 4pt 떴다가 0.11초 뒤 내려온다.
/// 빠르게 넘길 때는 내려오기 전에 다시 바뀌므로 떨지 않고 떠 있다가, 멈추면 내려온다.
private struct RulerPin: View {
    let seconds: Int
    @State private var lift: CGFloat = 0
    @State private var settle: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 4) {
            Text(TimerEngine.label(seconds: seconds))
                .font(.suit(13, .extrabold))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(seconds)))
                .animation(.timingCurve(0.34, 1.35, 0.5, 1, duration: 0.5), value: seconds)
                .foregroundStyle(.black)
                .padding(.horizontal, 11)
                .frame(height: 24)
                .background(Capsule().fill(Theme.accent))
                .shadow(color: Theme.accent.opacity(0.8), radius: 8, y: 6)
                .fixedSize()
                .offset(y: lift)
                .onChange(of: seconds) { _, _ in hop() }

            RoundedRectangle(cornerRadius: 1.5)
                .fill(.white)
                .frame(width: 3, height: 58)
                .shadow(color: .white.opacity(0.35), radius: 7)
        }
    }

    private func hop() {
        guard !Motion.reduceMotion else { return }
        if lift == 0 {
            withAnimation(.spring(response: 0.12, dampingFraction: 0.9)) { lift = -4 }
        }
        settle?.cancel()
        settle = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 110_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.26, dampingFraction: 0.62)) { lift = 0 }
        }
    }
}

/// 눈금자 위 입력: 끌기 · 스크롤 · 마우스 올림(돋보기) · ←→ 키.
/// 비활성 앱의 패널에서도 받도록 AppKit 뷰로 처리한다.
private struct RulerInput: NSViewRepresentable {
    let engine: TimerEngine

    func makeNSView(context: Context) -> RulerInputView {
        let view = RulerInputView()
        view.engine = engine
        return view
    }

    func updateNSView(_ view: RulerInputView, context: Context) {
        view.engine = engine
    }
}

final class RulerInputView: NSView {
    weak var engine: TimerEngine?

    override var acceptsFirstResponder: Bool { true }
    override var needsPanelToBecomeKey: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        ))
    }

    private func localX(_ event: NSEvent) -> CGFloat {
        convert(event.locationInWindow, from: nil).x
    }

    override func mouseMoved(with event: NSEvent) {
        engine?.hover(at: localX(event))
        NSCursor.openHand.set()
    }

    override func mouseExited(with event: NSEvent) {
        engine?.hover(at: nil)
        NSCursor.arrow.set()
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        NSCursor.closedHand.set()
        engine?.beginDrag(at: localX(event))
    }

    override func mouseDragged(with event: NSEvent) {
        engine?.drag(to: localX(event))
    }

    override func mouseUp(with event: NSEvent) {
        engine?.endDrag()
        NSCursor.openHand.set()
    }

    override func scrollWheel(with event: NSEvent) {
        engine?.scroll(
            deltaX: event.scrollingDeltaX,
            deltaY: event.scrollingDeltaY,
            precise: event.hasPreciseScrollingDeltas,
            phase: event.phase,
            momentumPhase: event.momentumPhase
        )
    }

    override func keyDown(with event: NSEvent) {
        // ←→ 1분씩, ⌥←→ 1초씩
        let fine = event.modifierFlags.contains(.option)
        let delta: Int
        switch event.keyCode {
        case 123, 125: delta = -1 // ← ↓
        case 124, 126: delta = 1 // → ↑
        default:
            super.keyDown(with: event)
            return
        }
        if fine {
            engine?.step(seconds: delta)
        } else {
            engine?.step(minutes: delta)
        }
    }
}
