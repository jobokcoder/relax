import SwiftUI

/// 홈 탭 (개발 지시문 3-3): 음악 · 날짜 카드 2칸, 폭 비율 1.6 : 1.25.
/// 거울 카드는 사용자 요청으로 뺐다(2026-12-05).
/// 음악 카드는 MusicViews.swift.
struct HomeTabView: View {
    @ObservedObject var calendar: CalendarStore
    let music: NowPlayingService
    let onOpenCalendar: () -> Void

    var body: some View {
        GeometryReader { proxy in
            let ratios: [CGFloat] = [1.6, 1.25]
            let available = proxy.size.width - Metrics.cardGap
            let width = { (index: Int) in available * ratios[index] / ratios.reduce(0, +) }
            HStack(spacing: Metrics.cardGap) {
                MusicCard(music: music)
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
            }
        }
    }
}

// MARK: 날짜

/// 누르면 달력이 열리는 카드: 요일 · 큰 날짜 · 오늘 다음 일정 알약
private struct DateCard: View {
    @ObservedObject var calendar: CalendarStore
    @ObservedObject private var weather = WeatherStore.shared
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
                HStack(alignment: .center, spacing: 10) {
                    Text(Self.date.string(from: calendar.now))
                        .font(.suit(34, .extrabold))
                        .tracking(-1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    WeatherBadge(store: weather)
                }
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
        .onAppear { weather.refreshIfNeeded() }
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

/// 날짜 오른쪽 날씨: 아이콘 · 지금 기온 / 아래에 "맑음 · 7° / -2°".
/// 위치 권한이 없으면 "날씨 보기" 작은 알약(누르면 권한 묻기 · 설정 열기).
private struct WeatherBadge: View {
    @ObservedObject var store: WeatherStore
    @AppStorage(WeatherSetting.enabledKey) private var enabled = true
    @AppStorage(WeatherSetting.unitKey) private var unitRaw = WeatherSetting.Unit.celsius.rawValue

    private var unit: WeatherSetting.Unit { WeatherSetting.Unit(rawValue: unitRaw) ?? .celsius }
    private func deg(_ celsius: Double) -> Int { WeatherSetting.degrees(celsius, unit: unit) }

    var body: some View {
        if !enabled {
            EmptyView()
        } else if let now = store.weather, store.access == .granted {
            VStack(alignment: .trailing, spacing: 2) {
                HStack(spacing: 6) {
                    Image(systemName: now.symbol)
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: 20, weight: .semibold))
                    Text("\(deg(now.temperature))°")
                        .font(.suit(26, .extrabold))
                        .tracking(-0.6)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                Text("\(now.summary) · \(deg(now.high))° / \(deg(now.low))°")
                    .font(.suit(12, .semibold))
                    .foregroundStyle(Theme.textGray)
                    .lineLimit(1)
                    .fixedSize()
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("날씨 \(now.summary), \(unit == .celsius ? "섭씨" : "화씨") \(deg(now.temperature))도, 최고 \(deg(now.high))도 최저 \(deg(now.low))도")
        } else if store.access == .denied {
            Button { store.openLocationSettings() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "location.slash.fill").font(.system(size: 11, weight: .bold))
                    Text("날씨 보기").font(.suit(12, .bold))
                }
                .foregroundStyle(Theme.textLightGray)
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(Capsule().fill(Theme.pill))
                .contentShape(Capsule())
            }
            .buttonStyle(PressableStyle())
            .help("위치 권한을 허용하면 날씨를 보여 줘요")
            .accessibilityHint("시스템 설정의 위치 서비스 화면을 엶")
        }
    }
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
    HomeTabView(calendar: .preview(events: true), music: NowPlayingService(), onOpenCalendar: {})
        .frame(width: 748, height: 194).padding().background(.black)
}

#Preview("홈 · 오늘 일정 없음") {
    HomeTabView(calendar: .preview(events: false), music: NowPlayingService(), onOpenCalendar: {})
        .frame(width: 748, height: 194).padding().background(.black)
}

#Preview("홈 · 권한 없음") {
    HomeTabView(calendar: CalendarStore(), music: NowPlayingService(), onOpenCalendar: {})
        .frame(width: 748, height: 194).padding().background(.black)
}
#endif
