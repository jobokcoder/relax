import SwiftUI

/// 설정 (개발 지시문 3-9, 시안 Settings.dc.html). 윗줄 톱니바퀴로 열고, 패널 높이는 332.
/// 카드 3묶음: 접힌 노치 알림 스위치 · 연결과 권한 · 강조색 / 로그인 시 자동 실행 / 노치 없는 화면.
struct SettingsPanelView: View {
    @ObservedObject var calendar: CalendarStore
    @ObservedObject var slack: SlackWatcher
    let onOpenApps: () -> Void
    let onOpenMore: () -> Void
    let onBack: () -> Void
    /// 강조색 직접 고르기 창(오른쪽 칸을 덮음)
    @State private var pickingAccent = false

    var body: some View {
        VStack(spacing: 0) {
            SettingsTopRow(title: L("설정"), backLabel: L("탭으로 돌아가기"), onBack: onBack) {
                MorePill(action: onOpenMore)
            }
            HStack(alignment: .top, spacing: Metrics.cardGap) {
                // 폭 748 = 알림 263 + 연결 239 + 오른쪽 226 + 간격 20 (시안 비율 1.1 : 1 : 0.95)
                NoticeSwitchCard()
                    .frame(width: 263)
                    .modifier(RiseIn(index: 0))
                ConnectionCard(calendar: calendar, slack: slack, onOpenApps: onOpenApps)
                    .frame(width: 239)
                    .modifier(RiseIn(index: 1))
                VStack(spacing: Metrics.cardGap) {
                    AccentCard { withAnimation(Self.popupMotion) { pickingAccent = true } }
                        .frame(height: 98)
                        .modifier(RiseIn(index: 2))
                    LoginItemRow()
                        .modifier(RiseIn(index: 3))
                    ExternalNotchCard()
                        .modifier(RiseIn(index: 4))
                }
                .frame(width: 226)
                .overlay {
                    if pickingAccent {
                        AccentPicker { withAnimation(Self.popupMotion) { pickingAccent = false } }
                            .padding(-6)
                            .transition(.scale(scale: 0.9, anchor: .top).combined(with: .offset(y: 6)).combined(with: .opacity))
                            .zIndex(1)
                    }
                }
            }
        }
        .padding(.horizontal, Metrics.inset)
        .padding(.bottom, Metrics.inset)
        .foregroundStyle(Theme.textWhite)
        .onAppear {
            calendar.recheckAccess()
            #if DEBUG
            // `-RelaxDebugAccentPicker YES`: 강조색 직접 고르기 창을 연 채로
            if UserDefaults.standard.bool(forKey: "RelaxDebugAccentPicker") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { withAnimation(Self.popupMotion) { pickingAccent = true } }
            }
            #endif
        }
    }

    static var popupMotion: Animation {
        Motion.reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.36, dampingFraction: 0.8)
    }
}

/// 설정 · 알림 앱 화면 윗줄: 뒤로 + 제목 (+ 오른쪽 끝 버튼)
struct SettingsTopRow<Trailing: View>: View {
    let title: String
    let backLabel: String
    let onBack: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 10) {
            CircleButton(symbol: "chevron.left", size: 34, label: backLabel, action: onBack)
            Text(title)
                .font(.suit(16, .extrabold))
            Spacer(minLength: 0)
            trailing
        }
        .padding(.horizontal, 4)
        .frame(height: Metrics.topRowHeight)
    }
}

extension SettingsTopRow where Trailing == EmptyView {
    init(title: String, backLabel: String, onBack: @escaping () -> Void) {
        self.init(title: title, backLabel: backLabel, onBack: onBack) { EmptyView() }
    }
}

/// 설정 윗줄 오른쪽 "더 보기 ›" 알약
private struct MorePill: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 12, weight: .bold))
                Text("더 보기")
                    .font(.suit(13, .bold))
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .heavy))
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
        .accessibilityLabel("설정 더 보기: 노치 여는 방식, 단축키, 알림 탭, 날씨")
    }
}

// MARK: 카드

/// 설정 카드 바탕(카드색, 위쪽 얇은 빛)
struct SettingsCard<Content: View>: View {
    let title: String
    var spacing: CGFloat = 6
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            Text(title)
                .font(.suit(15, .extrabold))
                .frame(height: 30)
                .padding(.leading, 8)
            content
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(cardBackground)
    }
}

var cardBackground: some View {
    RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
        .fill(Theme.card)
        .overlay(alignment: .top) {
            RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                .strokeBorder(.white.opacity(0.05), lineWidth: 0.5)
        }
}

/// 알약 줄 바탕(#232326)
struct SettingsPill<Content: View>: View {
    var height: CGFloat = 46
    var leading: CGFloat = 7
    var trailing: CGFloat = 7
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 10) { content }
            .padding(.leading, leading)
            .padding(.trailing, trailing)
            .frame(height: height)
            .background(
                Capsule().fill(Theme.pill)
                    .overlay(alignment: .top) { Capsule().strokeBorder(.white.opacity(0.04), lineWidth: 0.5) }
            )
    }
}

/// 접힌 노치 알림: 종류별 스위치 4개
private struct NoticeSwitchCard: View {
    @AppStorage(CollapsedNoticeSetting.eventSoon.storageKey) private var eventSoon = true
    @AppStorage(CollapsedNoticeSetting.timer.storageKey) private var timer = true
    @AppStorage(CollapsedNoticeSetting.notices.storageKey) private var notices = true
    @AppStorage(CollapsedNoticeSetting.music.storageKey) private var music = true

    var body: some View {
        SettingsCard(title: L("접힌 노치 알림")) {
            row(.eventSoon, color: Theme.clipboard, isOn: $eventSoon)
            row(.timer, color: Theme.accent, isOn: $timer)
            row(.notices, color: Theme.slack, isOn: $notices)
            row(.music, color: Theme.accent, isOn: $music)
        }
    }

    private func row(_ kind: CollapsedNoticeSetting, color: Color, isOn: Binding<Bool>) -> some View {
        Button { isOn.wrappedValue.toggle() } label: {
            SettingsPill(leading: 16, trailing: 10) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(kind.title)
                    .font(.suit(14, .bold))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                RelaxSwitch(isOn: isOn.wrappedValue)
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(kind.title)
        .accessibilityValue(isOn.wrappedValue ? L("켬") : L("끔"))
        .accessibilityAddTraits(.isToggle)
    }
}

/// 연결: 메신저 알림(전체 디스크 접근) · 캘린더 권한 · 알림 받을 앱
private struct ConnectionCard: View {
    @ObservedObject var calendar: CalendarStore
    @ObservedObject var slack: SlackWatcher
    let onOpenApps: () -> Void
    @AppStorage(NoticeApp.defaultsKey) private var appsRaw = ""
    @AppStorage(ShelfAddMode.storageKey) private var shelfMode = ShelfAddMode.copy.rawValue
    @Namespace private var shelfSpace

    var body: some View {
        SettingsCard(title: L("연결")) {
            row(symbol: "bubble.left.fill", color: Theme.slack, title: L("메신저 알림")) {
                if slack.access == .granted {
                    GrantedLabel()
                } else {
                    ActionPill(title: L("허용하러 가기"), fill: Theme.slack) { slack.openFullDiskAccessSettings() }
                        .accessibilityHint("시스템 설정의 전체 디스크 접근 권한 화면을 엶")
                }
            }
            row(symbol: "calendar", color: Theme.clipboard, title: L("캘린더")) {
                if calendar.access == .granted {
                    GrantedLabel()
                } else {
                    ActionPill(title: calendar.access == .notDetermined ? L("허용하기") : L("허용하러 가기"), fill: Theme.clipboard) {
                        calendar.openPrivacySettings()
                    }
                }
            }
            Button(action: onOpenApps) {
                SettingsPill(height: Self.rowHeight) {
                    AppIconStack()
                    Text("알림 앱")
                        .font(.suit(14, .bold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 4) {
                        Text("\(NoticeAppGroup.enabledCount)개")
                            .font(.suit(13, .bold))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .foregroundStyle(Theme.textLightGray)
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .background(Capsule().fill(Theme.pressedTab))
                }
                .contentShape(Capsule())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("알림 받을 앱 고르기, \(NoticeAppGroup.enabledCount)개 켜짐")
            .id(appsRaw)
            // 보관함에 넣을 때 복사할지 이동할지
            row(symbol: "tray.full.fill", color: Theme.file, title: L("보관함")) {
                HStack(spacing: 0) {
                    ForEach(ShelfAddMode.allCases) { mode in
                        shelfOption(mode)
                    }
                }
                .padding(2)
                .background(Capsule().fill(Color(hex: 0x0C0C0D)))
                .accessibilityElement(children: .contain)
                .accessibilityLabel("보관함에 넣을 때")
            }
            .help("파일을 보관함에 넣을 때 원본을 남길지(복사) 옮길지(이동)")
        }
    }

    /// 줄 높이: 4줄이 카드에 들어가게 44
    static let rowHeight: CGFloat = 44

    private func shelfOption(_ mode: ShelfAddMode) -> some View {
        let selected = shelfMode == mode.rawValue
        return Button {
            withAnimation(Motion.ease) { shelfMode = mode.rawValue }
        } label: {
            Text(mode.title)
                .font(.suit(13, .bold))
                .foregroundStyle(selected ? Theme.textWhite : Theme.textGray)
                .frame(width: 44, height: 30)
                .background {
                    if selected {
                        Capsule().fill(Theme.pressedTab)
                            .matchedGeometryEffect(id: "shelfMode", in: shelfSpace)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(mode == .copy ? L("복사, 원본을 남김") : L("이동, 원본을 옮김"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func row<Trailing: View>(symbol: String, color: Color, title: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        SettingsPill(height: Self.rowHeight) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 36, height: 36)
                .background(Circle().fill(color))
            Text(title)
                .font(.suit(14, .bold))
                .lineLimit(1)
                // 영어 제목이 길면 조금 줄인다(한국어는 그대로 들어간다).
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
    }
}

/// 초록 체크 "허용됨"
private struct GrantedLabel: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark").font(.system(size: 12, weight: .heavy))
            Text("허용됨").font(.suit(13, .bold))
        }
        .foregroundStyle(Theme.success)
        .fixedSize()
        .padding(.horizontal, 8)
        .frame(height: 34)
    }
}

/// 색 알약 버튼("허용하기" 등)
private struct ActionPill: View {
    let title: String
    let fill: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.suit(13, .bold))
                .foregroundStyle(.black)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(Capsule().fill(fill))
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
    }
}

/// 켜 둔 앱 아이콘 몇 개를 겹쳐 보여 준다.
private struct AppIconStack: View {
    var body: some View {
        let icons = NoticeAppGroup.all.filter(\.isEnabled).compactMap { NoticeApp.look(for: $0.primaryID).icon }.prefix(3)
        ZStack {
            Circle().fill(Theme.switchOff).frame(width: 36, height: 36)
            if icons.isEmpty {
                Image(systemName: "bell.slash.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.textGray)
            } else {
                ForEach(Array(icons.enumerated()), id: \.offset) { index, icon in
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 20, height: 20)
                        .offset(x: CGFloat(index - (icons.count - 1) / 2) * 7 - (icons.count.isMultiple(of: 2) ? 3.5 : 0))
                }
            }
        }
        .frame(width: 36, height: 36)
        .accessibilityHidden(true)
    }
}

/// 강조색: 추천 4개 + 직접 고르기 원. 고른 원에는 흰 고리.
private struct AccentCard: View {
    let onCustom: () -> Void
    private var current: UInt32 { AccentStore.shared.hex }
    private var isCustom: Bool { !AccentChoice.cardChoices.contains { $0.hex == current } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("강조색").font(.suit(15, .extrabold))
            HStack(spacing: 6) {
                ForEach(AccentChoice.cardChoices) { choice in
                    let selected = choice.hex == current
                    Button {
                        withAnimation(Motion.ease) { AccentStore.shared.set(choice.hex) }
                    } label: {
                        AccentDot(hex: choice.hex, size: 30, selected: selected)
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel(choice.name)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
                // 직접 고르기: 무지개 테두리. 추천 4개 밖의 색이면 안에 그 색이 찬다.
                Button(action: onCustom) {
                    ZStack {
                        Circle().fill(isCustom ? Color(hex: current) : Theme.pill)
                            .padding(4)
                        Circle().strokeBorder(AccentPicker.rainbow, lineWidth: 3)
                        if !isCustom {
                            Image(systemName: "plus")
                                .font(.system(size: 11, weight: .heavy))
                                .foregroundStyle(Theme.textLightGray)
                        }
                    }
                    .frame(width: 30, height: 30)
                    .padding(2)
                    .overlay(Circle().strokeBorder(.white, lineWidth: isCustom ? 2 : 0))
                    .contentShape(Circle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("강조색 직접 고르기")
                .accessibilityAddTraits(isCustom ? .isSelected : [])
            }
            .padding(.leading, -2)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(cardBackground)
    }
}

/// 색 원 하나(고르면 흰 고리)
private struct AccentDot: View {
    let hex: UInt32
    let size: CGFloat
    let selected: Bool

    var body: some View {
        Circle()
            .fill(Color(hex: hex))
            .frame(width: size, height: size)
            .padding(2)
            .overlay(Circle().strokeBorder(.white, lineWidth: selected ? 2 : 0))
            .contentShape(Circle())
            .animation(Motion.ease, value: selected)
    }
}

/// 강조색 직접 고르기 창: 추천 8색 · 색상 슬라이더 · 진하기 슬라이더 · 지금 색(#RRGGBB).
/// 밝기는 검은 노치 위에서 잘 보이게 1로 둔다.
private struct AccentPicker: View {
    let onClose: () -> Void
    @State private var hue: Double
    @State private var saturation: Double

    static let rainbow = AngularGradient(
        colors: stride(from: 0.0, through: 1.0, by: 1.0 / 6).map { Color(hue: $0, saturation: 0.75, brightness: 1) },
        center: .center
    )

    init(onClose: @escaping () -> Void) {
        self.onClose = onClose
        let hs = AccentColor.hueSaturation(of: AccentStore.shared.hex)
        _hue = State(initialValue: hs.hue)
        _saturation = State(initialValue: hs.saturation)
    }

    private var current: UInt32 { AccentStore.shared.hex }
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("강조색").font(.suit(15, .extrabold))
                Spacer(minLength: 0)
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.textLightGray)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Theme.pill))
                        .contentShape(Circle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("강조색 창 닫기")
            }
            .frame(height: 26)

            Text("추천")
                .font(.suit(11, .bold))
                .foregroundStyle(Color(hex: 0x76767C))
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(AccentChoice.allCases) { choice in
                    Button { pick(choice.hex) } label: {
                        AccentDot(hex: choice.hex, size: 30, selected: choice.hex == current)
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel(choice.name)
                }
            }
            Spacer(minLength: 0)

            HStack(spacing: 6) {
                Text("직접 고르기")
                    .font(.suit(11, .bold))
                    .foregroundStyle(Color(hex: 0x76767C))
                Spacer(minLength: 0)
                Circle().fill(Color(hex: current)).frame(width: 10, height: 10)
                Text(String(format: "#%06X", current))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Theme.textLightGray)
            }
            ColorSlider(
                value: $hue,
                track: LinearGradient(
                    colors: stride(from: 0.0, through: 1.0, by: 1.0 / 6).map { Color(hue: $0, saturation: max(saturation, 0.35), brightness: 1) },
                    startPoint: .leading, endPoint: .trailing
                ),
                thumb: Color(hex: current),
                label: L("색상")
            ) { apply() }
            ColorSlider(
                value: $saturation,
                track: LinearGradient(
                    colors: [.white, Color(hue: hue, saturation: 1, brightness: 1)],
                    startPoint: .leading, endPoint: .trailing
                ),
                thumb: Color(hex: current),
                label: L("진하기")
            ) { apply() }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Color(hex: 0x1E1E21))
                .topHighlight(RoundedRectangle(cornerRadius: 26, style: .continuous), opacity: 0.08)
                .shadow(color: .black.opacity(0.85), radius: 22, y: 16)
        )
        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .onExitCommand(perform: onClose)
    }

    private func pick(_ hex: UInt32) {
        withAnimation(Motion.ease) {
            AccentStore.shared.set(hex)
            let hs = AccentColor.hueSaturation(of: hex)
            hue = hs.hue
            saturation = hs.saturation
        }
    }

    private func apply() {
        AccentStore.shared.set(AccentColor.hex(hue: hue, saturation: saturation))
    }
}

/// 색 슬라이더(높이 24): 색 띠 위에서 끌거나 누르면 값(0~1)이 바뀐다. 손잡이는 지금 색.
private struct ColorSlider: View {
    @Binding var value: Double
    let track: LinearGradient
    let thumb: Color
    let label: String
    let onChange: () -> Void

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let knob: CGFloat = 20
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                    .overlay(Capsule().strokeBorder(.white.opacity(0.08), lineWidth: 0.5))
                Circle()
                    .fill(thumb)
                    .overlay(Circle().strokeBorder(.white, lineWidth: 2.5))
                    .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
                    .frame(width: knob, height: knob)
                    .offset(x: 2 + CGFloat(value) * (width - knob - 4))
            }
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let next = Double((drag.location.x - knob / 2 - 2) / (width - knob - 4))
                        value = min(max(next, 0), 1)
                        onChange()
                    }
            )
        }
        .frame(height: 24)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(Int(value * 100))%")
        .accessibilityAdjustableAction { direction in
            value = min(max(value + (direction == .increment ? 0.05 : -0.05), 0), 1)
            onChange()
        }
    }
}

/// 로그인 시 자동 실행 스위치 (SMAppService)
private struct LoginItemRow: View {
    @State private var enabled = LoginItem.isEnabled

    var body: some View {
        Button {
            enabled = LoginItem.set(!enabled)
        } label: {
            HStack(spacing: 10) {
                Text("로그인 시 자동 실행")
                    .font(.suit(14, .bold))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                RelaxSwitch(isOn: enabled)
            }
            .padding(.leading, 22)
            .padding(.trailing, 14)
            .frame(height: 60)
            .background(
                Capsule().fill(Theme.card)
                    .overlay(alignment: .top) { Capsule().strokeBorder(.white.opacity(0.05), lineWidth: 0.5) }
            )
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("로그인 시 자동 실행")
        .accessibilityValue(enabled ? L("켬") : L("끔"))
        .accessibilityAddTraits(.isToggle)
        .onAppear { enabled = LoginItem.isEnabled }
    }
}

/// 노치 없는 화면: 가상 노치 / 숨김
private struct ExternalNotchCard: View {
    @AppStorage(ExternalNotchMode.storageKey) private var mode = ExternalNotchMode.virtual.rawValue
    @Namespace private var namespace

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("노치 없는 화면")
                .font(.suit(15, .extrabold))
                .padding(.leading, 8)
            HStack(spacing: 0) {
                option(.virtual, L("가상 노치"))
                option(.hidden, L("숨김"))
            }
            .padding(3)
            .background(Capsule().fill(Color(hex: 0x0C0C0D)))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(cardBackground)
    }

    private func option(_ value: ExternalNotchMode, _ title: String) -> some View {
        let selected = mode == value.rawValue
        return Button {
            withAnimation(Motion.ease) { mode = value.rawValue }
        } label: {
            Text(title)
                .font(.suit(13, .bold))
                .foregroundStyle(selected ? Theme.textWhite : Theme.textGray)
                .frame(maxWidth: .infinity)
                .frame(height: 32)
                .background {
                    if selected {
                        Capsule().fill(Theme.pressedTab)
                            .matchedGeometryEffect(id: "externalMode", in: namespace)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: 스위치

/// 스위치 (3-9): 58×32, 손잡이 24, 트랙 안에 "켬" · "끔". 켜지면 강조색이고 빛이 난다.
struct RelaxSwitch: View {
    let isOn: Bool

    var body: some View {
        ZStack(alignment: isOn ? .leading : .trailing) {
            Capsule()
                .fill(isOn ? Theme.accent : Theme.switchOff)
                .shadow(color: isOn ? Theme.accent.opacity(0.55) : .clear, radius: 9, y: 6)
            Text(isOn ? L("켬") : L("끔"))
                .font(.suit(11, .extrabold))
                .foregroundStyle(isOn ? .black : Theme.textGray)
                .padding(isOn ? .leading : .trailing, isOn ? 11 : 10)
            Circle()
                .fill(.white)
                .frame(width: 24, height: 24)
                .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
                .padding(4)
                .frame(maxWidth: .infinity, alignment: isOn ? .trailing : .leading)
        }
        .frame(width: 58, height: 32)
        .animation(Motion.reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.4, dampingFraction: 0.62), value: isOn)
        .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview("설정") {
    SettingsPanelView(calendar: CalendarStore(), slack: SlackWatcher(), onOpenApps: {}, onOpenMore: {}, onBack: {})
        .frame(width: 780, height: 332)
        .background(.black)
}
#endif
