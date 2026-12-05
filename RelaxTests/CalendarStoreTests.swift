import XCTest
@testable import Relax

final class CalendarStoreTests: XCTestCase {
    private let cal = CalendarStore.koreanCalendar
    private let now = ISO8601DateFormatter().date(from: "2026-12-04T05:00:00Z")! // 금요일 오후 2시(서울)

    private func event(_ id: String, in minutes: Double, length: Double = 30, allDay: Bool = false) -> CalEvent {
        let start = now.addingTimeInterval(minutes * 60)
        return CalEvent(id: id, title: id, start: start, end: start.addingTimeInterval(length * 60), isAllDay: allDay)
    }

    func testSoonEventOnlyWithinTenMinutes() {
        let events = [event("지남", in: -5), event("하루", in: 3, allDay: true), event("곧", in: 8), event("나중", in: 30)]
        XCTAssertEqual(CalendarStore.soonEvent(in: events, now: now, lead: 600)?.id, "곧")
        XCTAssertNil(CalendarStore.soonEvent(in: [event("나중", in: 11)], now: now, lead: 600))
    }

    func testNextWakeIsTenMinutesBeforeOrStart() {
        // 30분 뒤 일정: 20분 뒤에 알림을 켜야 한다.
        let wake = CalendarStore.nextWake(in: [event("회의", in: 30)], now: now, lead: 600)
        XCTAssertEqual(wake, now.addingTimeInterval(20 * 60))
        // 5분 뒤 일정: 이미 알림 중이니 시작할 때 끈다.
        let wake2 = CalendarStore.nextWake(in: [event("회의", in: 5)], now: now, lead: 600)
        XCTAssertEqual(wake2, now.addingTimeInterval(5 * 60))
    }

    func testRemainingTodaySkipsPastAndAllDay() {
        let events = [event("지남", in: -60), event("하루", in: 0, allDay: true), event("남음", in: 60)]
        XCTAssertEqual(CalendarStore.remainingToday(in: events, now: now, calendar: cal).map(\.id), ["남음"])
    }

    func testMonthCellsStartOnMonday() {
        // 2026년 12월 1일은 화요일 → 앞에 빈칸 1개
        let cells = CalendarStore.monthCells(for: now, calendar: cal)
        XCTAssertNil(cells[0])
        XCTAssertEqual(cells[1].map { cal.component(.day, from: $0) }, 1)
        XCTAssertEqual(cells.compactMap { $0 }.count, 31)
    }

    func testCountDuringInterval() {
        let events = [event("오늘", in: 60), event("내일", in: 60 * 24), event("다음달", in: 60 * 24 * 40)]
        let month = cal.dateInterval(of: .month, for: now)!
        XCTAssertEqual(CalendarStore.count(in: events, during: month), 2)
    }
}
