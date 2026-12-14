import AppKit
import EventKit
import Foundation

/// 패널 안에서 일정 추가하기(달력 › 일정 카드). 제목 속 시간 읽기 · 기본 시간 · 길이.
enum EventDraft {
    /// 일정 길이: 30분 · 1시간 · 2시간 · 종일
    enum Length: Int, CaseIterable, Identifiable {
        case half = 30, hour = 60, twoHours = 120, allDay = 0

        var id: Int { rawValue }

        var title: String {
            switch self {
            case .half: L("30분")
            case .hour: L("1시간")
            case .twoHours: L("2시간")
            case .allDay: L("종일")
            }
        }
    }

    /// 시간 고르기 범위(분): 0:00 ~ 23:45, 15분 단위
    static let stepMinutes = 15
    static let lastStart = 23 * 60 + 45

    /// 기본 시작 시각(그 날 0시부터 분): 오늘이면 다음 정각(최대 23:00), 다른 날이면 오전 10:00
    nonisolated static func defaultStart(for day: Date, now: Date = Date(), calendar: Calendar = CalendarStore.koreanCalendar) -> Int {
        guard calendar.isDate(day, inSameDayAs: now) else { return 10 * 60 }
        let hour = calendar.component(.hour, from: now)
        return min(hour + 1, 23) * 60
    }

    private nonisolated static let timePattern = try! NSRegularExpression(
        pattern: #"(오전|오후|아침|저녁|밤)?\s*(\d{1,2})\s*시(?:\s*(\d{1,2})\s*분|\s*(반))?"#
    )

    /// 영어 시간: "3pm", "3:30 pm", "11 a.m.", "at 9", "noon"
    private nonisolated static let englishMeridiemPattern = try! NSRegularExpression(
        pattern: #"\b(\d{1,2})(?::(\d{2}))?\s*([ap])\.?m\b\.?"#, options: [.caseInsensitive]
    )
    private nonisolated static let englishAtPattern = try! NSRegularExpression(
        pattern: #"\bat\s+(\d{1,2})(?::(\d{2}))?\b"#, options: [.caseInsensitive]
    )
    private nonisolated static let englishNoonPattern = try! NSRegularExpression(pattern: #"\bnoon\b"#, options: [.caseInsensitive])

    /// 제목 속 시간("오후 3시 반 회의" → 15:30, "Lunch at 12:30" → 12:30). 못 찾으면 nil. 값은 0시부터 분.
    /// 오후 · 저녁 · 밤 · pm 이고 12 미만이면 +12, 앞말 없이 1~7시면 오후로 본다.
    nonisolated static func parseTime(in text: String) -> Int? {
        let range = NSRange(text.startIndex..., in: text)
        guard let match = timePattern.firstMatch(in: text, range: range) else { return parseEnglishTime(in: text) }
        func group(_ index: Int) -> String? {
            Range(match.range(at: index), in: text).map { String(text[$0]) }
        }
        guard var hour = group(2).flatMap(Int.init), (0...24).contains(hour) else { return nil }
        let minute = group(3).flatMap(Int.init) ?? (group(4) != nil ? 30 : 0)
        guard minute < 60 else { return nil }
        switch group(1) {
        case "오후", "저녁", "밤":
            if hour < 12 { hour += 12 }
        case "오전", "아침":
            if hour == 12 { hour = 0 }
        default:
            if (1...7).contains(hour) { hour += 12 }
        }
        if hour == 24 { hour = 0 }
        return hour * 60 + minute
    }

    nonisolated private static func parseEnglishTime(in text: String) -> Int? {
        let range = NSRange(text.startIndex..., in: text)
        func number(_ match: NSTextCheckingResult, _ index: Int) -> Int? {
            Range(match.range(at: index), in: text).flatMap { Int(text[$0]) }
        }
        if let match = englishMeridiemPattern.firstMatch(in: text, range: range),
           var hour = number(match, 1), (1...12).contains(hour) {
            let minute = number(match, 2) ?? 0
            guard minute < 60, let marker = Range(match.range(at: 3), in: text) else { return nil }
            let isPM = text[marker].lowercased() == "p"
            if isPM, hour < 12 { hour += 12 }
            if !isPM, hour == 12 { hour = 0 }
            return hour * 60 + minute
        }
        if let match = englishAtPattern.firstMatch(in: text, range: range),
           var hour = number(match, 1), (0...23).contains(hour) {
            let minute = number(match, 2) ?? 0
            guard minute < 60 else { return nil }
            if (1...7).contains(hour) { hour += 12 }
            return hour * 60 + minute
        }
        if englishNoonPattern.firstMatch(in: text, range: range) != nil { return 12 * 60 }
        return nil
    }

    /// "오후 3:00" · "3:00 PM" (고른 언어)
    nonisolated static func timeText(_ minutes: Int, code: String = AppLanguage.code) -> String {
        let hour = minutes / 60, minute = minutes % 60
        let shown = hour % 12 == 0 ? 12 : hour % 12
        if code == "en" {
            return String(format: "%d:%02d %@", shown, minute, hour < 12 ? "AM" : "PM")
        }
        return String(format: "%@ %d:%02d", hour < 12 ? "오전" : "오후", shown, minute)
    }

    // MARK: 기간(여러 날)

    /// 두 날(드래그 시작 · 끝, 순서 무관)을 0시로 맞추고 시작 ≤ 종료로 정렬한다.
    nonisolated static func normalizedRange(_ a: Date, _ b: Date, calendar: Calendar = CalendarStore.koreanCalendar) -> (start: Date, end: Date) {
        let x = calendar.startOfDay(for: a), y = calendar.startOfDay(for: b)
        return x <= y ? (x, y) : (y, x)
    }

    /// 기간의 날 수(시작 · 종료 포함). 같은 날이면 1.
    nonisolated static func dayCount(from start: Date, to end: Date, calendar: Calendar = CalendarStore.koreanCalendar) -> Int {
        let range = normalizedRange(start, end, calendar: calendar)
        return (calendar.dateComponents([.day], from: range.start, to: range.end).day ?? 0) + 1
    }

    /// 저장할 시작 · 종료 시각.
    /// 종일: 시작일 0시 ~ 종료일 0시(EventKit 종일 일정은 끝날 0시를 넣으면 그날까지 포함한다).
    /// 시간 있음: 시작일 시작 시각 ~ 종료일 (시작 시각 + 길이).
    nonisolated static func eventDates(
        start: Date, end: Date?, startMinutes: Int, length: Length, calendar: Calendar = CalendarStore.koreanCalendar
    ) -> (start: Date, end: Date, allDay: Bool) {
        let range = normalizedRange(start, end ?? start, calendar: calendar)
        if length == .allDay { return (range.start, range.end, true) }
        let begin = calendar.date(byAdding: .minute, value: startMinutes, to: range.start) ?? range.start
        let finish = calendar.date(byAdding: .minute, value: startMinutes + length.rawValue, to: range.end) ?? range.end
        return (begin, finish, false)
    }

    /// "12월 8일 – 11일 · 4일", 달이 바뀌면 "12월 30일 – 1월 2일 · 4일". 같은 날이면 nil.
    /// 영어: "Dec 8 – 11 · 4 days", "Dec 30 – Jan 2 · 4 days"
    nonisolated static func rangeText(
        _ start: Date, _ end: Date, calendar: Calendar = CalendarStore.koreanCalendar, code: String = AppLanguage.code
    ) -> String? {
        let range = normalizedRange(start, end, calendar: calendar)
        guard range.start != range.end else { return nil }
        let a = calendar.dateComponents([.month, .day], from: range.start)
        let b = calendar.dateComponents([.month, .day], from: range.end)
        let count = dayCount(from: range.start, to: range.end, calendar: calendar)
        if code == "en" {
            let head = AppDate.string(range.start, template: "MMMd", code: code)
            let tail = a.month == b.month ? "\(b.day ?? 0)" : AppDate.string(range.end, template: "MMMd", code: code)
            return "\(head) – \(tail) · \(count) days"
        }
        let tail = a.month == b.month ? "\(b.day ?? 0)일" : "\(b.month ?? 0)월 \(b.day ?? 0)일"
        return "\(a.month ?? 0)월 \(a.day ?? 0)일 – \(tail) · \(count)일"
    }
}

/// 일정을 넣을 수 있는 캘린더 하나(메뉴에 보이는 것)
struct CalendarChoice: Identifiable, Equatable {
    let id: String
    let title: String
    let colorHex: UInt32
}

extension CalendarStore {
    static let lastCalendarKey = "lastEventCalendar"

    /// 쓰기 가능한 캘린더들
    var writableCalendars: [CalendarChoice] {
        guard access == .granted else { return [] }
        return eventStore.calendars(for: .event)
            .filter(\.allowsContentModifications)
            .map { CalendarChoice(id: $0.calendarIdentifier, title: $0.title, colorHex: Self.hexColor($0.color) ?? 0x6DB2FF) }
    }

    /// 새 일정 기본 캘린더(시스템 기본)
    var defaultCalendarID: String? { eventStore.defaultCalendarForNewEvents?.calendarIdentifier }

    enum AddError: LocalizedError {
        case noAccess, noCalendar, emptyTitle

        var errorDescription: String? {
            switch self {
            case .noAccess: L("캘린더 접근 권한이 없어요")
            case .noCalendar: L("저장할 캘린더를 찾지 못했어요")
            case .emptyTitle: L("제목을 적어 주세요")
            }
        }
    }

    /// 일정을 macOS 캘린더에 바로 저장하고 목록을 새로 읽는다. 저장한 일정의 식별자를 돌려준다.
    @discardableResult
    func addEvent(
        title: String, day: Date, endDay: Date? = nil, startMinutes: Int, length: EventDraft.Length,
        calendarID: String?, notes: String? = nil
    ) throws -> String? {
        guard access == .granted else { throw AddError.noAccess }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw AddError.emptyTitle }
        let calendar = calendarID.flatMap { eventStore.calendar(withIdentifier: $0) } ?? eventStore.defaultCalendarForNewEvents
        guard let calendar, calendar.allowsContentModifications else { throw AddError.noCalendar }
        let dates = EventDraft.eventDates(start: day, end: endDay, startMinutes: startMinutes, length: length, calendar: Self.koreanCalendar)
        let event = EKEvent(eventStore: eventStore)
        event.title = trimmed
        event.calendar = calendar
        // 설명(선택)은 일정의 메모에 넣는다.
        if let text = notes?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            event.notes = text
        }
        event.isAllDay = dates.allDay
        event.startDate = dates.start
        event.endDate = dates.end
        try eventStore.save(event, span: .thisEvent)
        reload()
        return event.eventIdentifier
    }

    #if DEBUG
    /// 화면 확인용으로 만든 일정을 지운다.
    func debugRemoveEvent(identifier: String) -> Bool {
        guard let event = eventStore.event(withIdentifier: identifier) else { return false }
        do {
            try eventStore.remove(event, span: .thisEvent)
            reload()
            return true
        } catch {
            return false
        }
    }
    #endif
}
