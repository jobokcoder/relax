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
            case .half: "30분"
            case .hour: "1시간"
            case .twoHours: "2시간"
            case .allDay: "종일"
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

    /// 제목 속 시간("오후 3시 반 회의" → 15:30). 못 찾으면 nil. 값은 0시부터 분.
    /// 오후 · 저녁 · 밤이고 12 미만이면 +12, 앞말 없이 1~7시면 오후로 본다.
    nonisolated static func parseTime(in text: String) -> Int? {
        let range = NSRange(text.startIndex..., in: text)
        guard let match = timePattern.firstMatch(in: text, range: range) else { return nil }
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

    /// "오후 3:00"
    nonisolated static func timeText(_ minutes: Int) -> String {
        let hour = minutes / 60, minute = minutes % 60
        let half = hour < 12 ? "오전" : "오후"
        let shown = hour % 12 == 0 ? 12 : hour % 12
        return String(format: "%@ %d:%02d", half, shown, minute)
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
            case .noAccess: "캘린더 접근 권한이 없어요"
            case .noCalendar: "저장할 캘린더를 찾지 못했어요"
            case .emptyTitle: "제목을 적어 주세요"
            }
        }
    }

    /// 일정을 macOS 캘린더에 바로 저장하고 목록을 새로 읽는다. 저장한 일정의 식별자를 돌려준다.
    @discardableResult
    func addEvent(
        title: String, day: Date, startMinutes: Int, length: EventDraft.Length, calendarID: String?, location: String? = nil
    ) throws -> String? {
        guard access == .granted else { throw AddError.noAccess }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw AddError.emptyTitle }
        let calendar = calendarID.flatMap { eventStore.calendar(withIdentifier: $0) } ?? eventStore.defaultCalendarForNewEvents
        guard let calendar, calendar.allowsContentModifications else { throw AddError.noCalendar }
        let dayStart = Self.koreanCalendar.startOfDay(for: day)
        let event = EKEvent(eventStore: eventStore)
        event.title = trimmed
        event.calendar = calendar
        // 장소나 메모(선택)는 일정의 위치에 넣는다.
        if let place = location?.trimmingCharacters(in: .whitespacesAndNewlines), !place.isEmpty {
            event.location = place
        }
        if length == .allDay {
            event.isAllDay = true
            event.startDate = dayStart
            event.endDate = dayStart
        } else {
            let start = dayStart.addingTimeInterval(TimeInterval(startMinutes * 60))
            event.startDate = start
            event.endDate = start.addingTimeInterval(TimeInterval(length.rawValue * 60))
        }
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
