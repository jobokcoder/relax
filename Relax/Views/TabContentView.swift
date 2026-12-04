import SwiftUI

/// 탭별 카드 배치. 1단계에서는 카드 자리만 둔다(내용은 다음 단계에서 채움).
struct TabContentView: View {
    let tab: NotchTab

    var body: some View {
        switch tab {
        case .home:
            // 카드 3칸 고정, 폭 비율 1.6 : 1.25 : 0.55
            RatioRow(ratios: [1.6, 1.25, 0.55]) { index in
                EmptyCard(label: ["음악", "날짜", "거울"][index], index: index)
            }
        case .shelf:
            // 카드 3칸, 같은 폭
            RatioRow(ratios: [1, 1, 1]) { index in
                EmptyCard(label: ["임시 보관", "복사 기록", "빠른 메모"][index], index: index)
            }
        case .timer:
            // 큰 카드 하나 + 오른쪽 빠른 시작 카드(폭 150)
            HStack(spacing: Metrics.cardGap) {
                EmptyCard(label: "타이머", index: 0)
                EmptyCard(label: "빠른 시작", index: 1)
                    .frame(width: 150)
            }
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

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 16)
            .scaleEffect(shown ? 1 : 0.96)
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
    TabContentView(tab: .home)
        .frame(width: 748, height: 194)
        .padding()
        .background(.black)
}
