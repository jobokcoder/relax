import SwiftUI
import UniformTypeIdentifiers

enum DropZone: Equatable {
    case shelf, airDrop
}

/// 파일 끌어다 놓기 패널 (개발 지시문 3-7): 226 높이, 두 칸.
struct DropPanelView: View {
    @ObservedObject var model: NotchViewModel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("놓을 곳을 고르세요")
                    .font(.suit(14, .bold))
                    .foregroundStyle(Theme.textLightGray)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(height: Metrics.topRowHeight)

            HStack(spacing: Metrics.cardGap) {
                DropZoneView(
                    zone: .shelf, model: model,
                    title: L("보관함에 넣기"), symbol: "tray",
                    color: Theme.file, tint: Color(hex: 0x262212),
                    idle: L("보관함 탭에 남아요"), done: L("보관함에 넣었어요")
                )
                .modifier(RiseIn(index: 0))
                DropZoneView(
                    zone: .airDrop, model: model,
                    title: L("AirDrop으로 보내기"), symbol: "dot.radiowaves.up.forward",
                    color: Theme.clipboard, tint: Color(hex: 0x14202E),
                    idle: L("받을 기기를 고르는 창이 떠요"), done: L("받을 기기를 고르세요")
                )
                .modifier(RiseIn(index: 1))
            }
        }
        .padding(.horizontal, Metrics.inset)
        .padding(.bottom, Metrics.inset)
        .foregroundStyle(Theme.textWhite)
    }
}

/// 커서가 있는 칸: 색 테두리 2pt, 옅은 색 면, 1.5% 확대, 아이콘 12% 확대, 설명은 "여기에 놓기".
private struct DropZoneView: View {
    let zone: DropZone
    @ObservedObject var model: NotchViewModel
    let title: String
    let symbol: String
    let color: Color
    let tint: Color
    let idle: String
    let done: String

    @State private var targeted = false

    private var isDone: Bool { model.dropDone == zone }
    private var on: Bool { targeted || isDone }

    var body: some View {
        HStack(spacing: 20) {
            Image(systemName: symbol)
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(.black)
                .frame(width: 64, height: 64)
                .background(Circle().fill(color))
                .scaleEffect(on ? 1.12 : 1)
                .animation(.spring(response: 0.5, dampingFraction: 0.55), value: on)
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.suit(22, .extrabold))
                    .tracking(-0.44)
                Text(isDone ? done : (targeted ? L("여기에 놓기") : idle))
                    .font(.suit(14, .semibold))
                    .foregroundStyle(on ? color : Theme.textGray)
                    .contentTransition(.opacity)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                .fill(on ? tint : Theme.card)
                .overlay {
                    RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                        .strokeBorder(on ? color : .clear, lineWidth: 2)
                }
        )
        .scaleEffect(on ? 1.015 : 1)
        .animation(Motion.ease, value: on)
        .animation(Motion.ease, value: isDone)
        .contentShape(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
        .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
            model.drop(providers, on: zone)
            return true
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
    }
}

#Preview("끌어다 놓기") {
    let model = NotchViewModel(geometry: .previewHardware, timer: TimerEngine(), shelf: ShelfStore(), calendar: CalendarStore(), music: NowPlayingService(), slack: SlackWatcher())
    return DropPanelView(model: model)
        .frame(width: Metrics.expandedWidth, height: 226)
        .background(.black)
}
