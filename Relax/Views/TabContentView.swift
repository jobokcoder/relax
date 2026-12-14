import SwiftUI

/// 탭별 카드 배치
struct TabContentView: View {
    let tab: NotchTab
    let timer: TimerEngine
    let shelf: ShelfStore
    let calendar: CalendarStore
    let music: NowPlayingService
    var slack: SlackWatcher? = nil
    var onOpenCalendar: () -> Void = {}
    var onMemoTextHeight: (CGFloat) -> Void = { _ in }

    var body: some View {
        switch tab {
        case .home:
            HomeTabView(calendar: calendar, music: music, onOpenCalendar: onOpenCalendar)
        case .shelf:
            ShelfTabView(store: shelf)
        case .memo:
            MemoTabView(store: shelf, onTextHeight: onMemoTextHeight)
        case .timer:
            TimerTabView(engine: timer)
        case .notices:
            if let slack { NoticesTabView(watcher: slack) }
        }
    }
}

/// 비율대로 폭을 나눈 카드 줄
private struct RatioRow<Card: View>: View {
    let ratios: [CGFloat]
    @ViewBuilder let card: (Int) -> Card

    var body: some View {
        GeometryReader { proxy in
            let total = ratios.reduce(0, +)
            let available = proxy.size.width - Metrics.cardGap * CGFloat(ratios.count - 1)
            HStack(spacing: Metrics.cardGap) {
                ForEach(ratios.indices, id: \.self) { index in
                    card(index)
                        .frame(width: available * ratios[index] / total)
                }
            }
        }
    }
}

/// 빈 카드 자리: #161618 면, 모서리 36, 윗면 1px 흰색 5% 빛줄.
struct EmptyCard: View {
    let label: String
    let index: Int

    var body: some View {
        RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
            .fill(Theme.card)
            .overlay {
                RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.05), .clear],
                            startPoint: .top,
                            endPoint: UnitPoint(x: 0.5, y: 0.12)
                        ),
                        lineWidth: 1
                    )
            }
            .overlay(alignment: .topLeading) {
                Text(label)
                    .font(.suit(13, .semibold))
                    .foregroundStyle(Theme.textGray)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 20)
            }
            .modifier(RiseIn(index: index))
    }
}

/// 카드가 0.08초 간격으로 차례로 떠오른다(아래 16pt → 제자리, 투명 → 불투명).
struct RiseIn: ViewModifier {
    let index: Int
    @State private var shown = false
    /// 화면 확인용 그림(ImageRenderer)은 onAppear 가 돌지 않아서 처음부터 보이게 한다.
    nonisolated(unsafe) static var instant = false

    func body(content: Content) -> some View {
        let visible = shown || Self.instant
        return content
            .opacity(visible ? 1 : 0)
            .offset(y: visible ? 0 : 16)
            .scaleEffect(visible ? 1 : 0.96)
            .onAppear {
                guard !Motion.reduceMotion else {
                    withAnimation(.easeOut(duration: 0.2)) { shown = true }
                    return
                }
                withAnimation(Motion.ease.delay(0.1 + Double(index) * 0.08)) { shown = true }
            }
    }
}

#Preview("홈 탭 카드") {
    TabContentView(tab: .home, timer: TimerEngine(), shelf: ShelfStore(), calendar: CalendarStore(), music: NowPlayingService())
        .frame(width: 748, height: 194)
        .padding()
        .background(.black)
}
