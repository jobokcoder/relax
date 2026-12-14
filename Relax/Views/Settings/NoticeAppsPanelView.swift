import SwiftUI

/// 설정 › 알림 앱: 알림을 받을 앱 고르기 + 접힌 노치에 보이는 모양(4가지). 패널 높이 332.
struct NoticeAppsPanelView: View {
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            SettingsTopRow(title: L("알림 앱"), backLabel: L("설정으로 돌아가기"), onBack: onBack)
            HStack(alignment: .top, spacing: Metrics.cardGap) {
                AppsCard()
                    .modifier(RiseIn(index: 0))
                StyleCard()
                    .frame(width: 250)
                    .modifier(RiseIn(index: 1))
            }
        }
        .padding(.horizontal, Metrics.inset)
        .padding(.bottom, Metrics.inset)
        .foregroundStyle(Theme.textWhite)
    }
}

private func card<Content: View>(_ title: String, trailing: String? = nil, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 8) {
        HStack {
            Text(title).font(.suit(15, .extrabold))
            Spacer(minLength: 0)
            if let trailing {
                Text(trailing).font(.suit(12, .semibold)).foregroundStyle(Theme.textGray)
            }
        }
        .frame(height: 30)
        .padding(.horizontal, 8)
        content()
        Spacer(minLength: 0)
    }
    .padding(14)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(
        RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
            .fill(Theme.card)
            .overlay {
                RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                    .strokeBorder(.white.opacity(0.05), lineWidth: 0.5)
            }
    )
}

/// 받을 앱 9개(3×3). 켠 앱은 앱 색 테두리와 체크.
private struct AppsCard: View {
    @AppStorage(NoticeApp.defaultsKey) private var appsRaw = ""
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)

    var body: some View {
        card(L("받을 앱"), trailing: L("누르면 켜고 꺼요")) {
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(NoticeAppGroup.all) { group in
                    AppChip(group: group)
                }
            }
            .id(appsRaw)
        }
    }
}

private struct AppChip: View {
    let group: NoticeAppGroup

    var body: some View {
        let look = NoticeApp.look(for: group.primaryID)
        let on = group.isEnabled
        Button { withAnimation(Motion.ease) { group.setEnabled(!on) } } label: {
            HStack(spacing: 8) {
                Group {
                    if let icon = look.icon, group.isInstalled {
                        Image(nsImage: icon).resizable()
                    } else {
                        Circle().fill(look.color.opacity(0.25))
                            .overlay(Text(String(group.name.prefix(1))).font(.suit(11, .extrabold)).foregroundStyle(look.color))
                    }
                }
                .frame(width: 26, height: 26)
                .saturation(on ? 1 : 0)
                .opacity(on ? 1 : 0.5)
                Text(group.name)
                    .font(.suit(13, .bold))
                    .foregroundStyle(on ? Theme.textWhite : Theme.textGray)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(on ? look.color : Theme.tickOff)
            }
            .padding(.leading, 9)
            .padding(.trailing, 10)
            .frame(height: 50)
            .background(
                Capsule().fill(Theme.pill)
                    .overlay(Capsule().strokeBorder(on ? look.color.opacity(0.55) : .clear, lineWidth: 1.5))
            )
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(group.name + (group.isInstalled ? "" : L(", 설치 안 됨")))
        .accessibilityValue(on ? L("켬") : L("끔"))
        .accessibilityAddTraits(.isToggle)
    }
}

/// 접힌 노치에 보이는 모양 4가지
private struct StyleCard: View {
    @AppStorage(SlackDisplayStyle.defaultsKey) private var style = SlackDisplayStyle.basic.rawValue

    var body: some View {
        card(L("보이는 모양")) {
            VStack(spacing: 6) {
                ForEach(SlackDisplayStyle.allCases) { option in
                    let selected = option.rawValue == style
                    Button { withAnimation(Motion.ease) { style = option.rawValue } } label: {
                        SettingsPill(height: 44, leading: 16, trailing: 12) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(option.title).font(.suit(14, .bold))
                                Text(option.summary).font(.suit(11, .medium)).foregroundStyle(Theme.textGray)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(selected ? Theme.accent : Theme.tickOff)
                        }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel(option.title + ", " + option.summary)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }
}

#if DEBUG
#Preview("알림 앱") {
    NoticeAppsPanelView(onBack: {})
        .frame(width: 780, height: 332)
        .background(.black)
}
#endif
