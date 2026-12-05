import XCTest
@testable import Relax

final class EventDraftTests: XCTestCase {
    func testParseTime() {
        XCTAssertEqual(EventDraft.parseTime(in: "오후 3시 반 회의"), 15 * 60 + 30)
        XCTAssertEqual(EventDraft.parseTime(in: "오전 9시 스탠드업"), 9 * 60)
        XCTAssertEqual(EventDraft.parseTime(in: "저녁 7시 20분 저녁 약속"), 19 * 60 + 20)
        XCTAssertEqual(EventDraft.parseTime(in: "밤 11시 배포"), 23 * 60)
        // 앞말 없이 1~7시는 오후
        XCTAssertEqual(EventDraft.parseTime(in: "3시 회의"), 15 * 60)
        XCTAssertEqual(EventDraft.parseTime(in: "10시 회의"), 10 * 60)
        XCTAssertEqual(EventDraft.parseTime(in: "오전 12시"), 0)
        XCTAssertEqual(EventDraft.parseTime(in: "오후 12시 점심"), 12 * 60)
        XCTAssertNil(EventDraft.parseTime(in: "디자인 리뷰"))
    }

    func testDefaultStart() {
        let cal = CalendarStore.koreanCalendar
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 14, minute: 20))!
        XCTAssertEqual(EventDraft.defaultStart(for: now, now: now, calendar: cal), 15 * 60)
        let late = cal.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 23, minute: 40))!
        XCTAssertEqual(EventDraft.defaultStart(for: late, now: late, calendar: cal), 23 * 60)
        let tomorrow = cal.date(byAdding: .day, value: 1, to: now)!
        XCTAssertEqual(EventDraft.defaultStart(for: tomorrow, now: now, calendar: cal), 10 * 60)
    }

    func testTimeText() {
        XCTAssertEqual(EventDraft.timeText(15 * 60), "오후 3:00")
        XCTAssertEqual(EventDraft.timeText(0), "오전 12:00")
        XCTAssertEqual(EventDraft.timeText(9 * 60 + 45), "오전 9:45")
    }

    private func day(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        CalendarStore.koreanCalendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    func testRangeNormalizesReversedDrag() {
        // 11일에서 8일로 거꾸로 끌어도 시작 ≤ 종료, 둘 다 0시
        let range = EventDraft.normalizedRange(day(2026, 12, 11, 15, 30), day(2026, 12, 8, 9))
        XCTAssertEqual(range.start, day(2026, 12, 8))
        XCTAssertEqual(range.end, day(2026, 12, 11))
        XCTAssertEqual(EventDraft.dayCount(from: day(2026, 12, 11), to: day(2026, 12, 8)), 4)
        XCTAssertEqual(EventDraft.dayCount(from: day(2026, 12, 8), to: day(2026, 12, 8)), 1)
    }

    func testRangeAcrossMonthAndYear() {
        XCTAssertEqual(EventDraft.dayCount(from: day(2026, 12, 30), to: day(2027, 1, 2)), 4)
        XCTAssertEqual(EventDraft.rangeText(day(2027, 1, 2), day(2026, 12, 30)), "12월 30일 – 1월 2일 · 4일")
        XCTAssertEqual(EventDraft.rangeText(day(2026, 12, 8), day(2026, 12, 11)), "12월 8일 – 11일 · 4일")
        XCTAssertNil(EventDraft.rangeText(day(2026, 12, 8), day(2026, 12, 8, 10)))
        // 2월 말 → 3월 초(윤년 아님)
        XCTAssertEqual(EventDraft.dayCount(from: day(2027, 2, 27), to: day(2027, 3, 2)), 4)
    }

    func testAllDayRangeDates() {
        // 종일 4일: 시작일 0시 ~ 종료일 0시
        let dates = EventDraft.eventDates(start: day(2026, 12, 11), end: day(2026, 12, 8), startMinutes: 600, length: .allDay)
        XCTAssertTrue(dates.allDay)
        XCTAssertEqual(dates.start, day(2026, 12, 8))
        XCTAssertEqual(dates.end, day(2026, 12, 11))
        // 하루 종일(기간 없음): 시작 = 종료 = 그날 0시
        let single = EventDraft.eventDates(start: day(2026, 12, 8, 13), end: nil, startMinutes: 600, length: .allDay)
        XCTAssertEqual(single.start, day(2026, 12, 8))
        XCTAssertEqual(single.end, day(2026, 12, 8))
    }

    func testTimedRangeDates() {
        // 시간 있는 기간: 시작일 10:00 ~ 종료일 11:00(1시간)
        let dates = EventDraft.eventDates(start: day(2026, 12, 30), end: day(2027, 1, 2), startMinutes: 600, length: .hour)
        XCTAssertFalse(dates.allDay)
        XCTAssertEqual(dates.start, day(2026, 12, 30, 10))
        XCTAssertEqual(dates.end, day(2027, 1, 2, 11))
        // 하루: 23:45 + 30분은 다음 날 0:15
        let late = EventDraft.eventDates(start: day(2026, 12, 8), end: nil, startMinutes: 23 * 60 + 45, length: .half)
        XCTAssertEqual(late.end, day(2026, 12, 9, 0, 15))
    }
}

final class RangeRoleTests: XCTestCase {
    func testReversedRangePaintsInside() {
        let cal = CalendarStore.koreanCalendar
        func d(_ day: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: day))! }
        let reversed = (start: d(8), end: d(5))
        XCTAssertEqual(RangeRole.of(d(5), in: reversed, calendar: cal), .edge)
        XCTAssertEqual(RangeRole.of(d(8), in: reversed, calendar: cal), .edge)
        XCTAssertEqual(RangeRole.of(d(6), in: reversed, calendar: cal), .inside)
        XCTAssertEqual(RangeRole.of(d(9), in: reversed, calendar: cal), .none)
        XCTAssertEqual(RangeRole.of(d(6), in: nil, calendar: cal), .none)
    }
}
