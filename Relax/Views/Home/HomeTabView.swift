import SwiftUI

/// 홈 탭 (개발 지시문 3-3): 카드 3칸 고정, 폭 비율 1.6 : 1.25 : 0.55.
/// 음악은 5단계, 거울은 7단계에서 연결한다. 지금 음악 카드는 '음악 없음' 상태를 보여 준다.
struct HomeTabView: View {
    @ObservedObject var calendar: CalendarStore
    let onOpenCalendar: () -> Void

    var body: some View {
        GeometryReader { proxy in
            let ratios: [CGFloat] = [1.6, 1.25, 0.55]
            let available = proxy.size.width - Metrics.cardGap * 2
            let width = { (index: Int) in available * ratios[index] / ratios.reduce(0, +) }
            HStack(spacing: Metrics.cardGap) {
                MusicEmptyCard()
                    .frame(width: width(0))
                    .modifier(RiseIn(index: 0))
                Group {
                    if calendar.access == .granted {
                        DateCard(calendar: calendar, onOpen: onOpenCalendar)
                    } else {
                        CalendarLockedCard(calendar: calendar)
                    }
                }
                .frame(width: width(1))
                .modifier(RiseIn(index: 1))
                MirrorCard()
                    .frame(width: width(2))
                    .modifier(RiseIn(index: 2))
            }
        }
    }
}

// MARK: 음악 (5단계 전까지는 빈 상태)

private struct MusicEmptyCard: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "music.note")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color(hex: 0x8E8E95))
                .frame(width: 52, height: 52)
                .background(Circle().fill(Theme.pill))
            Text("재생 중인 음악이 없어요")
                .font(.suit(16, .bold))
                .foregroundStyle(Color(hex: 0xE6E6EA))
            Button {
                if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Music") {
                    NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
                }
            } label: {
                Text("음악 앱 열기")
                    .font(.suit(13, .bold))
                    .padding(.horizontal, 18)
                    .frame(height: 36)
                    .background(Capsule().fill(Theme.subCircle))
                    .contentShape(Capsule())
            }
            .buttonStyle(PressableStyle())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CardBackground())
    }
}

// MARK: 날짜

/// 누르면 달력이 열리는 카드: 요일 · 큰 날짜 · 오늘 다음 일정 알약
private struct DateCard: View {
    @ObservedObject var calendar: CalendarStore
    let onOpen: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("오늘 · " + Self.weekday.string(from: calendar.now))
                        .font(.suit(14, .semibold))
                        .foregroundStyle(Theme.textGray)
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.textGray)
                }
                Spacer(minLength: 0)
                Text(Self.date.string(from: calendar.now))
                    .font(.suit(34, .extrabold))
                    .tracking(-1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                NextEventPill(event: calendar.nextToday)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                    .fill(hovering ? Color(hex: 0x1E1E21) : Theme.card)
                    .overlay { CardBackground().opacity(hovering ? 0 : 1) }
            )
            .contentShape(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .onHover { hovering = $0 }
        .animation(Motion.ease, value: hovering)
        .accessibilityLabel("오늘 날짜와 다음 일정, 누르면 달력")
    }

    static let weekday: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "EEEE"
        return formatter
    }()

    static let date: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "M월 d일"
        return formatter
    }()
}

/// 다음 일정 알약(높이 44). 없으면 체크와 "오늘 남은 일정 없음".
private struct NextEventPill: View {
    let event: CalEvent?

    var body: some View {
        HStack(spacing: 10) {
            if let event {
                Image(systemName: "calendar")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Theme.clipboard))
                Text(event.title)
                    .font(.suit(14, .bold))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(event.timeText)
                    .font(.suit(13, .semibold))
                    .foregroundStyle(Theme.textGray)
                    .lineLimit(1)
                    .fixedSize()
            } else {
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(Theme.clipboard)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Theme.pressedTab))
                Text("오늘 남은 일정 없음")
                    .font(.suit(14, .bold))
                    .foregroundStyle(Theme.textLightGray)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.leading, 6)
        .padding(.trailing, 16)
        .frame(height: 44)
        .background(
            Capsule().fill(Theme.pill)
                .overlay(alignment: .top) { Capsule().strokeBorder(.white.opacity(0.04), lineWidth: 0.5) }
        )
    }
}

/// 캘린더 권한 없음(3-11): 파란 자물쇠, 안내, "허용하러 가기"
private struct CalendarLockedCard: View {
    @ObservedObject var calendar: CalendarStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: "lock.fill")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Theme.clipboard))
            Spacer(minLength: 0)
            Text("일정을 보려면\n캘린더 권한이 필요해요")
                .font(.suit(18, .extrabold))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button { calendar.openPrivacySettings() } label: {
                Text(calendar.access == .notDetermined ? "허용하기" : "허용하러 가기")
                    .font(.suit(14, .extrabold))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(Capsule().fill(Theme.clipboard))
                    .shadow(color: Theme.clipboard.opacity(0.5), radius: 12, y: 10)
                    .contentShape(Capsule())
            }
            .buttonStyle(PressableStyle())
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                .fill(Theme.card)
                .overlay {
                    RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                        .strokeBorder(Color(hex: 0x24384F), lineWidth: 2)
                }
        )
    }
}

// MARK: 거울 (7단계에서 연결)

private struct MirrorCard: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "camera")
                .font(.system(size: 20, weight: .semibold))
                .frame(width: 58, height: 58)
                .background(Circle().fill(Theme.subCircle))
            Text("거울")
                .font(.suit(14, .semibold))
                .foregroundStyle(Theme.textLightGray)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CardBackground())
        .accessibilityLabel("카메라 거울")
    }
}

#if DEBUG
extension CalendarStore {
    static func preview(events: Bool) -> CalendarStore {
        let store = CalendarStore()
        let now = Date()
        store.debugFill(events ? [
            CalEvent(id: "1", title: "디자인 리뷰", start: now.addingTimeInterval(3600), end: now.addingTimeInterval(5400), isAllDay: false),
            CalEvent(id: "2", title: "점심 약속", start: now.addingTimeInterval(86400), end: now.addingTimeInterval(90000), isAllDay: false),
        ] : [])
        return store
    }
}

#Preview("홈 · 일정 있음") {
    HomeTabView(calendar: .preview(events: true), onOpenCalendar: {})
        .frame(width: 748, height: 194).padding().background(.black)
}

#Preview("홈 · 오늘 일정 없음") {
    HomeTabView(calendar: .preview(events: false), onOpenCalendar: {})
        .frame(width: 748, height: 194).padding().background(.black)
}

#Preview("홈 · 권한 없음") {
    HomeTabView(calendar: CalendarStore(), onOpenCalendar: {})
        .frame(width: 748, height: 194).padding().background(.black)
}
#endif
