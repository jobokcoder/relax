import SwiftUI

/// 펼친 패널 안쪽: 맨 윗줄(탭 스위치 · 설정 버튼) + 탭 내용.
struct ExpandedPanelView: View {
    @ObservedObject var model: NotchViewModel

    var body: some View {
        if let flow = model.onboarding {
            OnboardingPanelView(flow: flow, calendar: model.calendar, slack: model.slack) { model.finishOnboarding() }
                .transition(.opacity.animation(Motion.ease))
        } else if model.isDropping {
            DropPanelView(model: model)
                .transition(.opacity.animation(Motion.ease))
        } else if let page = model.settingsPage {
            Group {
                switch page {
                case .main:
                    SettingsPanelView(
                        calendar: model.calendar, slack: model.slack,
                        onOpenApps: { model.openSettings(.apps) }, onOpenMore: { model.openSettings(.more) },
                        onBack: { model.settingsBack() }
                    )
                case .apps:
                    NoticeAppsPanelView { model.settingsBack() }
                case .more:
                    MoreSettingsPanelView(
                        slack: model.slack,
                        onRunSetup: { model.startOnboarding(OnboardingFlow()) },
                        onBack: { model.settingsBack() }
                    )
                }
            }
            .transition(.opacity.animation(Motion.ease))
        } else if model.tab == .home && model.showingCalendar {
            CalendarPanelView(calendar: model.calendar, adding: $model.isAddingEvent) { model.closeCalendar() }
                .transition(.opacity.animation(Motion.ease))
        } else {
            tabs
        }
    }

    private var tabs: some View {
        VStack(spacing: 0) {
            // 맨 윗줄(높이 46): 카메라 왼쪽에 탭 스위치, 오른쪽에 설정 원형 버튼
            HStack {
                TabSwitcher(selection: model.tab) { model.select($0) }
                Spacer(minLength: 0)
                NoticesButton(selected: model.tab == .notices) { model.select(.notices) }
                SettingsButton { model.openSettings() }
            }
            .padding(.horizontal, 4)
            .frame(height: Metrics.topRowHeight)

            TabContentView(
                tab: model.tab, timer: model.timer, shelf: model.shelf, calendar: model.calendar, music: model.music,
                slack: model.slack,
                onOpenCalendar: { model.openCalendar() },
                onMemoTextHeight: { model.setMemoTextHeight($0) }
            )
                .id(model.tab)
                .transition(.opacity.animation(Motion.ease))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, Metrics.inset)
        .padding(.bottom, Metrics.inset)
        .foregroundStyle(Theme.textWhite)
    }
}

/// 홈 · 보관함 · 타이머 탭 스위치. 고른 탭 배경이 미끄러지듯 옮겨 간다.
struct TabSwitcher: View {
    let selection: NotchTab
    let onSelect: (NotchTab) -> Void
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 2) {
            ForEach(NotchTab.switcherTabs) { tab in
                let selected = tab == selection
                Button { onSelect(tab) } label: {
                    Text(tab.title)
                        .font(.suit(13, selected ? .bold : .semibold))
                        .foregroundStyle(selected ? Theme.textWhite : Theme.textGray)
                        .padding(.horizontal, 14)
                        .frame(height: 28)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(Theme.pressedTab)
                                    .overlay(alignment: .top) {
                                        Capsule().strokeBorder(.white.opacity(0.07), lineWidth: 0.5)
                                    }
                                    .shadow(color: .black.opacity(0.7), radius: 6, y: 4)
                                    .matchedGeometryEffect(id: "selectedTab", in: namespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(PressableStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(Theme.card))
    }
}

/// 알림 원형 버튼(종). 알림 탭이 열려 있으면 보라 원에 검정 종.
struct NoticesButton: View {
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "bell.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(selected ? Color.black : Theme.textLightGray)
                .frame(width: 34, height: 34)
                .background(Circle().fill(selected ? Theme.slack : Theme.card))
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .animation(Motion.ease, value: selected)
        .accessibilityLabel("알림")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// 설정 원형 버튼(톱니바퀴). 누르면 패널 안에서 설정 화면이 열린다.
struct SettingsButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.textLightGray)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Theme.card))
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("설정")
    }
}

/// 누르면 0.94배로 살짝 들어가는 버튼 (개발 지시문 5장)
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(Motion.ease, value: configuration.isPressed)
    }
}
