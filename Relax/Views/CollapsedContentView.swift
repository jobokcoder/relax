import SwiftUI

/// 접힌 노치 안쪽 내용. 가운데(카메라 자리)는 비우고 왼쪽 · 오른쪽 날개에만 둔다.
struct CollapsedContentView: View {
    let activity: CollapsedActivity
    @ObservedObject var timer: TimerEngine

    var body: some View {
        HStack(spacing: 0) {
            left
            Spacer(minLength: 0)
            right
        }
        .padding(.leading, 12)
        .padding(.trailing, activity == .timerDone ? 8 : 12)
    }

    @ViewBuilder private var left: some View {
        switch activity {
        case .timerRunning:
            // 눈금 12개, 남은 만큼 강조색
            TickRow(count: 12, lit: timer.collapsedTicksOn)
        case .timerDone:
            TickRow(count: 8, lit: 8)
        default:
            EmptyView()
        }
    }

    @ViewBuilder private var right: some View {
        switch activity {
        case .timerRunning:
            Text(String(format: "%02d:%02d", timer.remain / 60, timer.remain % 60))
                .font(.suit(15, .extrabold))
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
                .animation(Motion.ease, value: timer.remain)
                .foregroundStyle(Theme.accent)
                .accessibilityLabel("타이머 남은 시간")
        case .timerDone:
            Text("끝")
                .font(.suit(13, .extrabold))
                .foregroundStyle(.black)
                .padding(.horizontal, 12)
                .frame(height: 22)
                .background(Capsule().fill(Theme.accent))
                .accessibilityLabel("타이머 끝, 누르면 타이머 탭")
        default:
            EmptyView()
        }
    }
}

private struct TickRow: View {
    let count: Int
    let lit: Int

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<count, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(index < lit ? Theme.accent : Theme.switchOff)
                    .frame(width: 3, height: 14)
            }
        }
        .animation(Motion.ease, value: lit)
        .accessibilityHidden(true)
    }
}
