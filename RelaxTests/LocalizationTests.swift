import XCTest
@testable import Relax

/// 번역 누락 · 형식 지정자(%@ · %lld) 짝 · 언어별 묶음 · 날짜 형식
final class LocalizationTests: XCTestCase {
    private static let projectRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    private func catalog(_ name: String) throws -> [String: Any] {
        let url = Self.projectRoot.appendingPathComponent("Relax/\(name).xcstrings")
        let data = try Data(contentsOf: url)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(json["sourceLanguage"] as? String, "ko")
        return try XCTUnwrap(json["strings"] as? [String: Any])
    }

    private func value(_ entry: Any, _ language: String) -> String? {
        let localizations = (entry as? [String: Any])?["localizations"] as? [String: Any]
        let unit = (localizations?[language] as? [String: Any])?["stringUnit"] as? [String: Any]
        return unit?["value"] as? String
    }

    /// %@ · %lld · %% 같은 형식 지정자를 순서대로
    private func specifiers(_ text: String) -> [String] {
        let regex = try! NSRegularExpression(pattern: #"%(?:\d+\$)?(?:lld|ld|d|@|lf|f|%)"#)
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map {
            String(text[Range($0.range, in: text)!]).replacingOccurrences(of: #"\d+\$"#, with: "", options: .regularExpression)
        }
    }

    /// 카탈로그의 모든 키에 영어 값이 있고, 형식 지정자 수 · 종류가 원문과 같다.
    func testEveryKeyHasEnglish() throws {
        let strings = try catalog("Localizable")
        XCTAssertGreaterThan(strings.count, 200)
        var missing: [String] = []
        for (key, entry) in strings {
            guard let en = value(entry, "en"), !en.isEmpty || key.isEmpty else {
                missing.append(key)
                continue
            }
            XCTAssertEqual(specifiers(en).sorted(), specifiers(key).sorted(), "형식 지정자가 다름: \(key) → \(en)")
        }
        XCTAssertEqual(missing.sorted(), [], "영어 번역이 없는 키")
    }

    /// 권한 설명(Info.plist)도 영어가 있다.
    func testInfoPlistHasEnglish() throws {
        let strings = try catalog("InfoPlist")
        for key in ["NSCalendarsFullAccessUsageDescription", "NSLocationUsageDescription", "NSLocationWhenInUseUsageDescription"] {
            let entry = try XCTUnwrap(strings[key], key)
            XCTAssertFalse((value(entry, "en") ?? "").isEmpty, key)
            XCTAssertFalse((value(entry, "ko") ?? "").isEmpty, key)
        }
    }

    /// 빌드된 앱에 ko · en 묶음이 있고, 고른 언어로 글자를 찾는다.
    func testBundlesResolveBothLanguages() {
        XCTAssertNotEqual(AppLanguage.bundle(for: "en"), .main)
        XCTAssertNotEqual(AppLanguage.bundle(for: "ko"), .main)
        XCTAssertEqual(String(localized: "캘린더에 저장", bundle: AppLanguage.bundle(for: "en")), "Save to Calendar")
        XCTAssertEqual(String(localized: "이 날은 일정이 없어요", bundle: AppLanguage.bundle(for: "en")), "No events this day")
        XCTAssertEqual(String(localized: "캘린더에 저장", bundle: AppLanguage.bundle(for: "ko")), "캘린더에 저장")
        let count = 3
        XCTAssertEqual(String(localized: "\(count)분 뒤", bundle: AppLanguage.bundle(for: "en")), "in 3 min")
    }

    func testLanguageCodes() {
        XCTAssertEqual(AppLanguage.code(for: .ko), "ko")
        XCTAssertEqual(AppLanguage.code(for: .en), "en")
        XCTAssertEqual(AppLanguage.locale(for: "en").language.languageCode?.identifier, "en")
        XCTAssertEqual(AppLanguage.ko.title, "한국어")
        XCTAssertEqual(AppLanguage.en.title, "English")
    }

    private func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        CalendarStore.koreanCalendar.date(from: DateComponents(year: y, month: m, day: d))!
    }

    /// 영어 시간 · 기간 · 날짜
    func testEnglishDates() {
        XCTAssertEqual(EventDraft.timeText(15 * 60 + 30, code: "en"), "3:30 PM")
        XCTAssertEqual(EventDraft.timeText(0, code: "en"), "12:00 AM")
        XCTAssertEqual(EventDraft.rangeText(day(2026, 12, 8), day(2026, 12, 11), code: "en"), "Dec 8 – 11 · 4 days")
        XCTAssertEqual(EventDraft.rangeText(day(2026, 12, 30), day(2027, 1, 2), code: "en"), "Dec 30 – Jan 2 · 4 days")
        XCTAssertEqual(AppDate.string(day(2026, 12, 8), template: "MMMMd", code: "en"), "December 8")
        XCTAssertEqual(AppDate.string(day(2026, 12, 8), template: "MMMMd", code: "ko"), "12월 8일")
    }

    /// 영어 제목 속 시간
    func testParseEnglishTime() {
        XCTAssertEqual(EventDraft.parseTime(in: "Design review 3pm"), 15 * 60)
        XCTAssertEqual(EventDraft.parseTime(in: "Call at 3:30 pm"), 15 * 60 + 30)
        XCTAssertEqual(EventDraft.parseTime(in: "Standup 9:15 AM"), 9 * 60 + 15)
        XCTAssertEqual(EventDraft.parseTime(in: "Brunch 11 a.m."), 11 * 60)
        XCTAssertEqual(EventDraft.parseTime(in: "Lunch at 12:30"), 12 * 60 + 30)
        XCTAssertEqual(EventDraft.parseTime(in: "Sync at 4"), 16 * 60)
        XCTAssertEqual(EventDraft.parseTime(in: "Midnight deploy 12am"), 0)
        XCTAssertEqual(EventDraft.parseTime(in: "Team lunch at noon"), 12 * 60)
        XCTAssertNil(EventDraft.parseTime(in: "Design review"))
        // 한국어는 그대로
        XCTAssertEqual(EventDraft.parseTime(in: "오후 3시 반 회의"), 15 * 60 + 30)
    }
}
