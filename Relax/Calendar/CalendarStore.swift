import AppKit
import Combine
import EventKit
import Foundation

/// 일정 하나(EventKit 에서 필요한 것만 옮겨 담음)
struct CalEvent: Identifiable, Equatable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    /// 캘린더 앱에서 그 캘린더에 정한 색(0xRRGGBB). 없으면 파랑.
    var colorHex: UInt32? = nil
}

/// 캘린더 권한 상태
enum CalendarAccess: Equatable {
    case notDetermined, denied, granted
}

/// 캘린더 읽기 (개발 지시문 3-3 · 3-4 · 4장).
/// - 앞으로 40일 · 지난 40일 일정을 들고 있다가 달력과 홈 카드에 준다.
/// - 다음 일정 시작 10분 전에 `soonEvent` 를 채워 접힌 노치 알림을 띄운다.
@MainActor
final class CalendarStore: ObservableObject {
    /// 알림을 띄우는 시간(초): 시작 10분 전
    static let soonLead: TimeInterval = 10 * 60

    @Published private(set) var access: CalendarAccess
    /// 지금 들고 있는 일정(시작 순)
    @Published private(set) var events: [CalEvent] = []
    /// 곧 시작하는 일정(10분 전 ~ 시작). 접힌 노치 알림에 쓴다.
    @Published private(set) var soonEvent: CalEvent?
    /// 매분 바뀌는 지금 시각(남은 분 · 오늘 남은 일정 갱신용)
    @Published private(set) var now = Date()

    private let store = EKEventStore()
    /// 일정 추가(EventDraft.swift)에서 쓴다.
    var eventStore: EKEventStore { store }
    private var changeObserver: NSObjectProtocol?
    private var clock: Timer?
    private var soonTimer: Timer?
    /// 불러온 범위의 첫날(달을 옮기면 넓힌다)
    private var loadedRange: DateInterval?
    private let calendar = CalendarStore.koreanCalendar

    /// 월요일 시작 달력
    nonisolated static var koreanCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "ko_KR")
        calendar.firstWeekday = 2
        return calendar
    }

    init() {
        access = Self.currentAccess()
    }

    func start() {
        changeObserver = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: store, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
        // 분이 바뀔 때마다 시각을 새로 맞춘다.
        let nextMinute = calendar.nextDate(after: Date(), matching: DateComponents(second: 0), matchingPolicy: .nextTime) ?? Date()
        clock = Timer(fire: nextMinute, interval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(clock!, forMode: .common)

        if access == .notDetermined {
            requestAccess()
        } else {
            reload()
        }
    }

    // MARK: 권한

    private static func currentAccess() -> CalendarAccess {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .granted
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    func requestAccess() {
        store.requestFullAccessToEvents { [weak self] _, _ in
            Task { @MainActor in
                guard let self else { return }
                self.access = Self.currentAccess()
                self.reload()
            }
        }
    }

    /// 권한이 없으면 시스템 설정의 개인정보 보호 · 캘린더 화면을 연다.
    func openPrivacySettings() {
        if access == .notDetermined {
            requestAccess()
            return
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }

    /// 설정에서 권한을 켜고 돌아왔을 때 다시 확인한다(패널을 펼칠 때 부름).
    func recheckAccess() {
        let current = Self.currentAccess()
        guard current != access else { return }
        access = current
        reload()
    }

    /// 캘린더 앱을 연다.
    func openCalendarApp() {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") else { return }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: 불러오기

    /// 달력에서 그 달을 보려 할 때: 범위 밖이면 넓혀서 다시 읽는다.
    func ensureLoaded(month: Date) {
        guard let interval = calendar.dateInterval(of: .month, for: month) else { return }
        if let loadedRange, loadedRange.start <= interval.start, loadedRange.end >= interval.end { return }
        let start = min(loadedRange?.start ?? interval.start, interval.start)
        let end = max(loadedRange?.end ?? interval.end, interval.end)
        load(DateInterval(start: start, end: end))
    }

    func reload() {
        guard access == .granted else {
            events = []
            loadedRange = nil
            updateSoon()
            return
        }
        let today = calendar.startOfDay(for: Date())
        let base = DateInterval(
            start: calendar.date(byAdding: .day, value: -40, to: today) ?? today,
            end: calendar.date(byAdding: .day, value: 40, to: today) ?? today
        )
        let range = loadedRange.map {
            DateInterval(start: min($0.start, base.start), end: max($0.end, base.end))
        } ?? base
        load(range)
    }

    private func load(_ range: DateInterval) {
        guard access == .granted else { return }
        loadedRange = range
        let predicate = store.predicateForEvents(withStart: range.start, end: range.end, calendars: nil)
        events = store.events(matching: predicate)
            .map {
                CalEvent(
                    id: ($0.calendarItemIdentifier) + "@" + String($0.startDate.timeIntervalSince1970),
                    title: ($0.title?.isEmpty == false ? $0.title! : "제목 없음"),
                    start: $0.startDate,
                    end: $0.endDate,
                    isAllDay: $0.isAllDay,
                    colorHex: $0.calendar.map { Self.hexColor($0.color) } ?? nil
                )
            }
            .sorted { $0.start < $1.start }
        updateSoon()
    }

    static func hexColor(_ color: NSColor?) -> UInt32? {
        guard let rgb = color?.usingColorSpace(.sRGB) else { return nil }
        let r = UInt32((rgb.redComponent * 255).rounded()), g = UInt32((rgb.greenComponent * 255).rounded()), b = UInt32((rgb.blueComponent * 255).rounded())
        return (r << 16) | (g << 8) | b
    }

    private func tick() {
        now = Date()
        updateSoon()
    }

    /// 곧 시작하는 일정을 고르고, 다음 바뀔 때(10분 전 · 시작)에 다시 확인하도록 건다.
    private func updateSoon() {
        let date = Date()
        let next = Self.soonEvent(in: events, now: date, lead: Self.soonLead)
        if next != soonEvent { soonEvent = next }

        soonTimer?.invalidate()
        guard let wake = Self.nextWake(in: events, now: date, lead: Self.soonLead) else { return }
        soonTimer = Timer(fire: wake, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.now = Date()
                self?.updateSoon()
            }
        }
        RunLoop.main.add(soonTimer!, forMode: .common)
    }

    // MARK: 계산 (테스트하기 쉽게 순수 함수로)

    /// 지금부터 lead 초 안에 시작하는 첫 일정(하루 종일 일정은 뺌)
    nonisolated static func soonEvent(in events: [CalEvent], now: Date, lead: TimeInterval) -> CalEvent? {
        events.first { !$0.isAllDay && $0.start > now && $0.start.timeIntervalSince(now) <= lead }
    }

    /// 알림이 켜지거나 꺼질 다음 시각
    nonisolated static func nextWake(in events: [CalEvent], now: Date, lead: TimeInterval) -> Date? {
        events
            .filter { !$0.isAllDay }
            .flatMap { [$0.start.addingTimeInterval(-lead), $0.start] }
            .filter { $0 > now }
            .min()
    }

    /// 그날 일정(하루 종일 일정 먼저, 그다음 시작 순)
    nonisolated static func events(in events: [CalEvent], on day: Date, calendar: Calendar) -> [CalEvent] {
        guard let interval = calendar.dateInterval(of: .day, for: day) else { return [] }
        return events
            .filter { ($0.start < interval.end && $0.end > interval.start) || $0.start == interval.start }
            .sorted { ($0.isAllDay ? 0 : 1, $0.start) < ($1.isAllDay ? 0 : 1, $1.start) }
    }

    /// 오늘 아직 시작하지 않은 일정(하루 종일 일정은 뺌)
    nonisolated static func remainingToday(in events: [CalEvent], now: Date, calendar: Calendar) -> [CalEvent] {
        Self.events(in: events, on: now, calendar: calendar).filter { !$0.isAllDay && $0.start > now }
    }

    /// 기간과 겹치는 일정 수
    nonisolated static func count(in events: [CalEvent], during interval: DateInterval) -> Int {
        events.filter { $0.start < interval.end && $0.end > interval.start }.count
    }

    /// 한 달 달력 칸: 월요일 시작, 앞쪽 빈칸은 nil
    nonisolated static func monthCells(for month: Date, calendar: Calendar) -> [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: month),
              let days = calendar.range(of: .day, in: .month, for: month) else { return [] }
        let weekday = calendar.component(.weekday, from: interval.start)
        let lead = (weekday - calendar.firstWeekday + 7) % 7
        let dates = days.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: interval.start) }
        return Array(repeating: nil, count: lead) + dates.map { Optional($0) }
    }

    // MARK: 화면에 쓰는 값

    func events(on day: Date) -> [CalEvent] {
        Self.events(in: events, on: day, calendar: calendar)
    }

    var remainingToday: [CalEvent] {
        Self.remainingToday(in: events, now: now, calendar: calendar)
    }

    /// 홈 날짜 카드의 다음 일정: 오늘 남은 첫 일정
    var nextToday: CalEvent? { remainingToday.first }

    func count(in component: Calendar.Component, containing date: Date) -> Int {
        guard let interval = calendar.dateInterval(of: component, for: date) else { return 0 }
        return Self.count(in: events, during: interval)
    }

    /// 접힌 알림의 "10분 뒤": 남은 분(올림)
    func minutesUntil(_ event: CalEvent) -> Int {
        max(1, Int(ceil(event.start.timeIntervalSince(now) / 60)))
    }

    #if DEBUG
    /// 화면 확인용: 가짜 일정으로 채운다.
    func debugFill(_ sample: [CalEvent]) {
        access = .granted
        events = sample.sorted { $0.start < $1.start }
        updateSoon()
    }
    #endif
}

extension CalEvent {
    /// "오후 3:00" / "하루 종일"
    var timeText: String {
        isAllDay ? "하루 종일" : CalEvent.timeFormatter.string(from: start)
    }

    static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "a h:mm"
        return formatter
    }()
}
