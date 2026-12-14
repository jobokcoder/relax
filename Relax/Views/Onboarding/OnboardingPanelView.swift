import SwiftUI

/// 처음 설정 마법사 패널 (시안 Setup.dc.html, 높이 298).
/// 왼쪽 그림 카드 176 · 오른쪽 제목 · 설명 · 아래 진행 점과 버튼. 모든 단계는 건너뛸 수 있고 ✕ 로 바로 닫는다.
struct OnboardingPanelView: View {
    @ObservedObject var flow: OnboardingFlow
    @ObservedObject var calendar: CalendarStore
    @ObservedObject var slack: SlackWatcher
    @ObservedObject var weather = WeatherStore.shared
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("처음 설정")
                    .font(.suit(12, .bold))
                    .foregroundStyle(Theme.textGray)
                Spacer(minLength: 0)
                CloseButton(action: onClose)
            }
            .frame(height: 30)
            .padding(.top, 10)
            .padding(.trailing, -8)

            HStack(alignment: .top, spacing: 30) {
                visual
                    .frame(width: 176, height: 176)
                VStack(alignment: .leading, spacing: 0) {
                    title
                        .padding(.top, 6)
                    Text(description)
                        .font(.suit(15, .medium))
                        .lineSpacing(5)
                        .foregroundStyle(Theme.textGray)
                        .frame(maxWidth: 500, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 12)
                    extra
                        .padding(.top, 12)
                    Spacer(minLength: 0)
                    HStack(spacing: 6) {
                        StepDots(current: flow.step)
                        Spacer(minLength: 0)
                        actions
                    }
                    .frame(height: 40)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .id(flow.step)
            .transition(.asymmetric(
                insertion: .opacity.combined(with: .offset(x: 14)),
                removal: .opacity
            ))
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .padding(.leading, 30)
        .padding(.trailing, 34)
        .foregroundStyle(Theme.textWhite)
        .task(id: flow.step) {
            // 시스템 설정에서 캘린더를 켜고 돌아오면 알아챈다(위치 · 디스크 접근은 스스로 알린다).
            guard flow.step == .calendar else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                calendar.recheckAccess()
            }
        }
    }

    private func go() {
        withAnimation(Motion.ease) { flow.next() }
    }

    // MARK: 단계별 내용

    private var calendarOn: Bool { calendar.access == .granted }
    private var locationOn: Bool { weather.access == .granted }
    private var noticesOn: Bool { slack.access == .granted }

    @ViewBuilder private var visual: some View {
        switch flow.step {
        case .hello:
            RelaxCatView(mode: .wave, size: 168)
        case .calendar:
            PermissionCard(symbol: "calendar", color: Theme.clipboard, tint: Color(hex: 0x14202E),
                           caption: calendarOn ? L("허용됨") : L("다음 일정 알림"), granted: calendarOn)
        case .location:
            PermissionCard(symbol: "location.fill", color: Theme.success, tint: Color(hex: 0x13241A),
                           caption: locationOn ? L("허용됨") : L("날씨"), granted: locationOn)
        case .notices:
            DiskAccessCard(granted: noticesOn)
        case .login:
            BigSwitchCard(isOn: $flow.launchAtLogin)
        case .done:
            RelaxCatView(mode: .sleep, size: 168)
        }
    }

    @ViewBuilder private var title: some View {
        switch flow.step {
        case .hello:
            HandwrittenGreeting(text: L("안녕하세요"))
        case .calendar:
            StepTitle(text: calendarOn ? L("캘린더 연결됨") : L("오늘 일정을 노치에 띄울게요"), done: calendarOn)
        case .location:
            StepTitle(text: locationOn ? L("날씨 준비됨") : L("지금 있는 곳의 날씨를 보여 줄게요"), done: locationOn)
        case .notices:
            StepTitle(text: noticesOn ? L("메신저 알림 준비 끝") : L("메신저 알림을 노치에 띄우려면"), done: noticesOn)
        case .login:
            StepTitle(text: L("맥을 켤 때 같이 켤까요?"), done: false)
        case .done:
            StepTitle(text: L("준비 끝!"), done: false)
        }
    }

    private var description: String {
        switch flow.step {
        case .hello: L("Relax가 노치에 자리 잡았어요. 쓰기 전에 권한 몇 가지만 같이 켜 볼게요. 1분이면 끝나요.")
        case .calendar: L("다음 일정과 10분 전 알림, 패널에서 일정 추가에 써요. 일정은 이 맥 밖으로 나가지 않아요.")
        case .location: L("홈 날짜 카드에 날씨가 나와요. 대략적인 위치(약 1km)만 써요.")
        case .notices:
            noticesOn
                ? L("카카오톡, Slack 같은 앱의 새 메시지가 노치에 떠요. 받을 앱은 설정에서 고를 수 있어요.")
                : L("맥 알림 기록을 읽어야 해서 '전체 디스크 접근'이 필요해요.")
        case .login: L("켜 두면 노치가 늘 준비돼 있어요. 나중에 설정에서 바꿀 수 있어요.")
        case .done: L("노치에 마우스를 올리면 열려요. 설정은 톱니바퀴에서 언제든 바꿀 수 있어요.")
        }
    }

    @ViewBuilder private var extra: some View {
        switch flow.step {
        case .calendar where calendar.access == .denied:
            WaitingHint(text: L("시스템 설정에서 Relax를 켜면 바로 넘어가요"), color: Theme.clipboard)
        case .location where weather.access == .denied:
            WaitingHint(text: L("시스템 설정에서 Relax를 켜면 바로 넘어가요"), color: Theme.success)
        case .notices where !noticesOn:
            if flow.waitingForDiskAccess {
                WaitingHint(text: L("시스템 설정에서 Relax를 켜면 바로 넘어가요"), color: Theme.slack)
            } else {
                Text("목록에 Relax가 없으면 아래의 + 를 눌러 응용 프로그램에서 골라요.")
                    .font(.suit(13, .semibold))
                    .foregroundStyle(Color(hex: 0x8E8E94))
            }
        case .done:
            HStack(spacing: 6) {
                ResultChip(title: L("캘린더"), on: calendarOn)
                ResultChip(title: L("위치"), on: locationOn)
                ResultChip(title: L("메신저 알림"), on: noticesOn)
                ResultChip(title: L("로그인 시 실행"), on: LoginItem.isEnabled)
            }
        default:
            EmptyView()
        }
    }

    @ViewBuilder private var actions: some View {
        switch flow.step {
        case .hello:
            WizardButton(title: L("시작하기"), fill: Theme.accent, action: go)
        case .calendar:
            if calendarOn {
                WizardButton(title: L("다음"), fill: Theme.accent, action: go)
            } else {
                WizardButton(title: L("건너뛰기"), fill: nil, action: go)
                WizardButton(title: calendar.access == .denied ? L("설정에서 허용") : L("캘린더 허용"), fill: Theme.clipboard) {
                    calendar.openPrivacySettings()
                }
            }
        case .location:
            if locationOn {
                WizardButton(title: L("다음"), fill: Theme.accent, action: go)
            } else {
                WizardButton(title: L("건너뛰기"), fill: nil, action: go)
                WizardButton(title: weather.access == .denied ? L("설정에서 허용") : L("위치 허용"), fill: Theme.success) {
                    weather.openLocationSettings()
                }
            }
        case .notices:
            if noticesOn {
                WizardButton(title: L("다음"), fill: Theme.accent, action: go)
            } else {
                WizardButton(title: L("건너뛰기"), fill: nil, action: go)
                WizardButton(title: flow.waitingForDiskAccess ? L("설정 다시 열기") : L("시스템 설정 열기"), fill: Theme.slack) {
                    slack.openFullDiskAccessSettings()
                    withAnimation(Motion.ease) { flow.waitingForDiskAccess = true }
                }
            }
        case .login:
            WizardButton(title: L("다음"), fill: Theme.accent, action: go)
        case .done:
            WizardButton(title: L("Relax 쓰기"), fill: Theme.accent, action: onClose)
        }
    }
}

// MARK: 조각

/// 오른쪽 위 ✕(나중에 하기)
private struct CloseButton: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(hovering ? Theme.textWhite : Theme.textLightGray)
                .frame(width: 30, height: 30)
                .background(Circle().fill(hovering ? Theme.pressedTab : Theme.pill))
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .onHover { hovering = $0 }
        .animation(Motion.ease, value: hovering)
        .help(L("나중에 하기"))
        .accessibilityLabel(L("나중에 하기"))
    }
}

/// 제목. 허용되면 앞에 초록 체크가 붙는다.
private struct StepTitle: View {
    let text: String
    let done: Bool

    var body: some View {
        HStack(spacing: 8) {
            if done {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(Theme.success)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color(hex: 0x13241A)))
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
            }
            Text(text)
                .font(.suit(26, .extrabold))
                .tracking(-0.3)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .animation(Motion.reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.65), value: done)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// 알약 버튼. fill 이 없으면 배경 없는 '건너뛰기' 버튼.
private struct WizardButton: View {
    let title: String
    let fill: Color?
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.suit(14, .extrabold))
                .lineLimit(1)
                .foregroundStyle(fill == nil ? (hovering ? Theme.textWhite : Theme.textGray) : .black)
                .padding(.horizontal, 20)
                .frame(height: 40)
                .background {
                    if let fill {
                        Capsule().fill(fill).brightness(hovering ? 0.06 : 0)
                    } else {
                        Capsule().fill(hovering ? Theme.card : .clear)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .onHover { hovering = $0 }
        .animation(Motion.ease, value: hovering)
    }
}

/// 진행 점 6개: 지금 단계는 길게 강조색, 지난 단계는 흰색, 남은 단계는 회색
private struct StepDots: View {
    let current: OnboardingStep

    var body: some View {
        HStack(spacing: 6) {
            ForEach(OnboardingStep.allCases) { step in
                Capsule()
                    .fill(step == current ? Theme.accent : step.rawValue < current.rawValue ? .white.opacity(0.45) : Theme.switchOff)
                    .frame(width: step == current ? 20 : 6, height: 6)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(L("\(current.rawValue + 1) / \(OnboardingStep.allCases.count) 단계"))
    }
}

/// 캘린더 · 위치 그림 카드
private struct PermissionCard: View {
    let symbol: String
    let color: Color
    let tint: Color
    let caption: String
    let granted: Bool

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 84, height: 84)
                .background(Circle().fill(tint))
            CardCaption(text: caption, color: granted ? Theme.success : Theme.textLightGray)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(cardBackground)
        .accessibilityElement(children: .combine)
    }
}

private struct CardCaption: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.suit(12, .bold))
            .foregroundStyle(color)
            .lineLimit(1)
            .padding(.horizontal, 11)
            .frame(height: 26)
            .background(Capsule().fill(Theme.pill))
            .animation(Motion.ease, value: text)
    }
}

/// 시스템 설정의 '전체 디스크 접근' 목록을 작게 그린 카드: 어디서 Relax 를 켜면 되는지 보여 준다.
private struct DiskAccessCard: View {
    let granted: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("전체 디스크 접근")
                .font(.suit(11, .bold))
                .foregroundStyle(Color(hex: 0x8E8E94))
                .padding(.leading, 4)
            HStack(spacing: 8) {
                RelaxCatView(mode: .sleep, size: 22)
                Text(verbatim: "Relax")
                    .font(.suit(13, .bold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Capsule()
                    .fill(granted ? Theme.success : Theme.switchOff)
                    .frame(width: 34, height: 20)
                    .overlay(alignment: granted ? .trailing : .leading) {
                        Circle().fill(.white).frame(width: 16, height: 16).padding(2)
                    }
                    .animation(Motion.reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.6), value: granted)
            }
            .padding(.horizontal, 10)
            .frame(height: 40)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.pill))
            CardCaption(text: granted ? L("허용됨") : L("여기서 Relax 켜기"), color: granted ? Theme.success : Theme.textLightGray)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(cardBackground)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("전체 디스크 접근 목록에서 Relax 켜기"))
        .accessibilityValue(granted ? L("허용됨") : "")
    }
}

/// 로그인 시 실행: 큰 스위치(96×52)
private struct BigSwitchCard: View {
    @Binding var isOn: Bool

    var body: some View {
        VStack(spacing: 14) {
            Button { isOn.toggle() } label: {
                ZStack(alignment: isOn ? .leading : .trailing) {
                    Capsule()
                        .fill(isOn ? Theme.accent : Theme.switchOff)
                        .shadow(color: isOn ? Theme.accent.opacity(0.5) : .clear, radius: 10, y: 6)
                    Text(isOn ? L("켬") : L("끔"))
                        .font(.suit(15, .extrabold))
                        .foregroundStyle(isOn ? .black : Theme.textGray)
                        .padding(.horizontal, 18)
                    Circle()
                        .fill(.white)
                        .frame(width: 40, height: 40)
                        .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
                        .padding(6)
                        .frame(maxWidth: .infinity, alignment: isOn ? .trailing : .leading)
                }
                .frame(width: 96, height: 52)
                .contentShape(Capsule())
            }
            .buttonStyle(PressableStyle())
            .animation(Motion.reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.4, dampingFraction: 0.62), value: isOn)
            .accessibilityLabel(L("로그인 시 실행"))
            .accessibilityValue(isOn ? L("켬") : L("끔"))
            .accessibilityAddTraits(.isToggle)
            CardCaption(text: L("로그인 시 실행"), color: Theme.textLightGray)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(cardBackground)
    }
}

/// 시스템 설정에서 허용하기를 기다리는 중
private struct WaitingHint: View {
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 8) {
            Spinner(color: color)
            Text(text)
                .font(.suit(13, .semibold))
                .foregroundStyle(color)
        }
        .transition(.opacity)
    }
}

/// 도는 고리(AppKit 진행 표시 대신 그려서 색을 맞춘다)
private struct Spinner: View {
    let color: Color
    @State private var turning = false

    var body: some View {
        Circle()
            .trim(from: 0.15, to: 1)
            .stroke(color, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            .frame(width: 13, height: 13)
            .rotationEffect(.degrees(turning ? 360 : 0))
            .animation(Motion.reduceMotion ? nil : .linear(duration: 0.9).repeatForever(autoreverses: false), value: turning)
            .onAppear { turning = true }
            .accessibilityHidden(true)
    }
}

/// 완료 화면의 결과 칩: 켠 것은 초록, 건너뛴 것은 회색
private struct ResultChip: View {
    let title: String
    let on: Bool

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: on ? "checkmark" : "minus")
                .font(.system(size: 10, weight: .heavy))
            Text(title)
                .font(.suit(12, .bold))
                .lineLimit(1)
        }
        .foregroundStyle(on ? Theme.success : Color(hex: 0x8E8E94))
        .padding(.horizontal, 11)
        .frame(height: 28)
        .background(Capsule().fill(on ? Color(hex: 0x13241A) : Theme.pill))
        .accessibilityElement(children: .combine)
        .accessibilityValue(on ? L("켬") : L("끔"))
    }
}

#if DEBUG
#Preview("처음 설정") {
    OnboardingPanelView(flow: OnboardingFlow(), calendar: CalendarStore(), slack: SlackWatcher()) {}
        .frame(width: 780, height: 298)
        .background(.black)
}
#endif
