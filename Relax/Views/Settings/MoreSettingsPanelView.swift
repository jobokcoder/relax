import SwiftUI

/// 설정 › 더 보기 (높이 332). 카드 3장: 노치 열기(여는 방식 · 단축키) · 알림 탭(보이는 시간 · 남기는 기간) · 날씨와 언어. 버전은 윗줄 오른쪽.
struct MoreSettingsPanelView: View {
    @ObservedObject var slack: SlackWatcher
    /// '처음 설정 다시 보기': 권한 마법사를 다시 연다.
    let onRunSetup: () -> Void
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            SettingsTopRow(title: L("더 보기"), backLabel: L("설정으로 돌아가기"), onBack: onBack) {
                RunSetupPill(action: onRunSetup)
                Text("Relax \(AppInfo.version)")
                    .font(.suit(12, .semibold))
                    .foregroundStyle(Theme.textGray)
                    .padding(.trailing, 10)
                    .accessibilityLabel("버전 \(AppInfo.version)")
            }
            HStack(alignment: .top, spacing: Metrics.cardGap) {
                OpenCard()
                    .modifier(RiseIn(index: 0))
                NoticesCard()
                    .modifier(RiseIn(index: 1))
                WeatherAndLanguageCard()
                    .modifier(RiseIn(index: 2))
            }
        }
        .padding(.horizontal, Metrics.inset)
        .padding(.bottom, Metrics.inset)
        .foregroundStyle(Theme.textWhite)
    }
}

/// 윗줄 '처음 설정 다시 보기' 알약
private struct RunSetupPill: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 12, weight: .bold))
                Text("처음 설정 다시 보기")
                    .font(.suit(13, .bold))
            }
            .foregroundStyle(hovering ? Theme.textWhite : Theme.textLightGray)
            .padding(.horizontal, 14)
            .frame(height: 34)
            .background(Capsule().fill(hovering ? Theme.pressedTab : Theme.pill))
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .onHover { hovering = $0 }
        .animation(Motion.ease, value: hovering)
        .help(L("권한을 켜는 처음 설정 화면을 다시 열어요"))
    }
}

// MARK: 노치 열기

private struct OpenCard: View {
    @AppStorage(NotchOpenMode.storageKey) private var mode: NotchOpenMode = .instant
    @AppStorage(NotchShortcut.storageKey) private var shortcut: NotchShortcut = .off
    @ObservedObject private var hotKey = HotKeyCenter.shared

    var body: some View {
        SettingsCard(title: L("노치 열기"), spacing: 0) {
            SectionLabel(L("여는 방식"))
            SegmentPicker(options: NotchOpenMode.allCases, selection: $mode, height: 50, padding: 4, selectedFill: Theme.accent) { option, selected in
                Image(systemName: option.symbol)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(selected ? .black : Theme.textGray)
            } spoken: { L("\($0.title) 열기, \($0.caption)") }
            Caption(mode.caption)
                .id(mode)
                .transition(.opacity)
                .animation(Motion.ease, value: mode)

            SectionLabel(L("열고 닫는 단축키")).padding(.top, 10)
            SegmentPicker(options: NotchShortcut.allCases, selection: $shortcut) { option, selected in
                Text(option.title)
                    .font(.suit(12, .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(selected ? Theme.textWhite : Theme.textGray)
            } spoken: { $0.spokenTitle }
            if hotKey.isTaken && shortcut != .off {
                Caption(L("다른 앱이 이미 쓰는 단축키예요"), color: Color(hex: 0xFF8A80))
            } else {
                Caption(shortcut == .off ? L("단축키 없이 마우스로만 열어요") : L("어느 앱에서든 눌러 열고 닫아요"))
            }
        }
    }
}

// MARK: 알림 탭

private struct NoticesCard: View {
    @AppStorage(NoticeShowDuration.storageKey) private var duration: NoticeShowDuration = .normal
    @AppStorage(NoticeKeepWindow.storageKey) private var keep: NoticeKeepWindow = .day

    var body: some View {
        SettingsCard(title: L("알림"), spacing: 0) {
            SectionLabel(L("접힌 노치에 보이는 시간"))
            SegmentPicker(options: NoticeShowDuration.allCases, selection: $duration) { option, selected in
                Text(option.title)
                    .font(.suit(13, .bold))
                    .foregroundStyle(selected ? Theme.textWhite : Theme.textGray)
            } spoken: { L("\($0.rawValue)초") }
            Caption(L("새 메신저 알림이 노치에 머무는 시간"))

            SectionLabel(L("알림 탭에 남기는 기간")).padding(.top, 10)
            SegmentPicker(options: NoticeKeepWindow.allCases, selection: $keep) { option, selected in
                Text(option.title)
                    .font(.suit(13, .bold))
                    .foregroundStyle(selected ? Theme.textWhite : Theme.textGray)
            } spoken: { $0.title }
            Caption(L("최대 \(SlackWatcher.historyLimit)개, 앱을 끄면 지워져요"))
        }
    }
}

// MARK: 날씨 · 언어

private struct WeatherAndLanguageCard: View {
    @AppStorage(WeatherSetting.enabledKey) private var weatherOn = true
    @AppStorage(WeatherSetting.unitKey) private var unit: WeatherSetting.Unit = .celsius
    @AppStorage(AppLanguage.storageKey) private var language: AppLanguage = .system

    var body: some View {
        SettingsCard(title: L("날씨 · 언어"), spacing: 0) {
            Button {
                weatherOn.toggle()
                if weatherOn { WeatherStore.shared.refreshIfNeeded() }
            } label: {
                SettingsPill(height: 44) {
                    Image(systemName: "cloud.sun.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Theme.clipboard))
                    Text("홈에 날씨")
                        .font(.suit(14, .bold))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    RelaxSwitch(isOn: weatherOn)
                }
                .contentShape(Capsule())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("홈에 날씨 보이기")
            .accessibilityValue(weatherOn ? L("켬") : L("끔"))
            .accessibilityAddTraits(.isToggle)

            SectionLabel(L("온도 단위")).padding(.top, 10)
            SegmentPicker(options: WeatherSetting.Unit.allCases, selection: $unit) { option, selected in
                Text(option.title)
                    .font(.suit(13, .bold))
                    .foregroundStyle(selected ? Theme.textWhite : Theme.textGray)
            } spoken: { $0 == .celsius ? L("섭씨") : L("화씨") }
                .opacity(weatherOn ? 1 : 0.4)
                .disabled(!weatherOn)
                .animation(Motion.ease, value: weatherOn)

            // 언어 이름은 늘 그 언어로 쓴다(한국어 · English). 고르면 바로 화면 전체가 바뀐다.
            SectionLabel("언어 · Language").padding(.top, 10)
            SegmentPicker(options: AppLanguage.allCases, selection: $language) { option, selected in
                Text(option.title)
                    .font(.suit(13, .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(selected ? Theme.textWhite : Theme.textGray)
            } spoken: { $0.title }
        }
    }
}

// MARK: 공용 조각

/// 카드 안 작은 제목
private struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.suit(12, .bold))
            .foregroundStyle(Theme.textGray)
            .lineLimit(1)
            .padding(.leading, 8)
            .frame(height: 22, alignment: .center)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 고른 값 아래 짧은 설명
private struct Caption: View {
    let text: String
    var color: Color = Color(hex: 0x76767C)
    init(_ text: String, color: Color = Color(hex: 0x76767C)) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text)
            .font(.suit(11, .semibold))
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .padding(.leading, 8)
            .frame(height: 22, alignment: .center)
    }
}

/// 어두운 알약 안에서 하나를 고르는 칸. 고른 칸 바탕이 스프링으로 옮겨 간다.
struct SegmentPicker<Value: Hashable, Label: View>: View {
    let options: [Value]
    @Binding var selection: Value
    var height: CGFloat = 36
    var padding: CGFloat = 3
    var selectedFill: Color = Theme.pressedTab
    @ViewBuilder let label: (Value, Bool) -> Label
    let spoken: (Value) -> String
    @Namespace private var space

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                let selected = option == selection
                Button {
                    withAnimation(Motion.reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.32, dampingFraction: 0.78)) {
                        selection = option
                    }
                } label: {
                    label(option, selected)
                        .frame(maxWidth: .infinity)
                        .frame(height: height - padding * 2)
                        .background {
                            if selected {
                                Capsule().fill(selectedFill)
                                    .matchedGeometryEffect(id: "segment", in: space)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(spoken(option))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(padding)
        .frame(height: height)
        .background(Capsule().fill(Color(hex: 0x0C0C0D)))
    }
}

#if DEBUG
#Preview("더 보기") {
    MoreSettingsPanelView(slack: SlackWatcher(), onRunSetup: {}, onBack: {})
        .frame(width: 780, height: 300)
        .background(.black)
}
#endif
