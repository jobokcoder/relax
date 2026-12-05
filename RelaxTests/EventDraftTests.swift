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
}
