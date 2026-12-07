import XCTest
@testable import Relax

final class SettingsTests: XCTestCase {
    func testNoticeAppGroupsMergeSameApp() {
        let groups = NoticeAppGroup.all
        // 새 Teams · 옛 Teams, 텔레그램 두 판은 하나로 묶여 9개
        XCTAssertEqual(groups.count, 9)
        XCTAssertEqual(groups.first { $0.name == "Teams" }?.bundleIDs.count, 2)
    }

    func testAccentChoicesMatchSpec() {
        // 카드에 바로 보이는 네 가지는 개발 지시문 2-2 그대로
        XCTAssertEqual(AccentChoice.cardChoices.map(\.hex), [0xFF7A1A, 0xC6F05A, 0xFF6FA8, 0xFFFFFF])
        XCTAssertEqual(Set(AccentChoice.allCases.map(\.hex)).count, AccentChoice.allCases.count)
    }

    /// 저장 값: 추천 색은 이름, 직접 고른 색은 "#RRGGBB". 이상한 값은 주황.
    func testAccentStoredValues() {
        XCTAssertEqual(AccentColor.stored(for: 0xC6F05A), "lime")
        XCTAssertEqual(AccentColor.stored(for: 0x12AB34), "#12AB34")
        XCTAssertEqual(AccentColor.hex(from: "lime"), 0xC6F05A)
        XCTAssertEqual(AccentColor.hex(from: "#12AB34"), 0x12AB34)
        XCTAssertEqual(AccentColor.hex(from: "보라"), 0xFF7A1A)
        XCTAssertEqual(AccentColor.hex(from: nil), 0xFF7A1A)
    }

    /// 색상 · 진하기 ↔ 색이 서로 맞는다(밝기는 1).
    func testAccentHueSaturationRoundTrip() {
        XCTAssertEqual(AccentColor.hex(hue: 0, saturation: 1), 0xFF0000)
        XCTAssertEqual(AccentColor.hex(hue: 1.0 / 3, saturation: 1), 0x00FF00)
        XCTAssertEqual(AccentColor.hex(hue: 0.5, saturation: 0), 0xFFFFFF)
        let hs = AccentColor.hueSaturation(of: 0xFF7A1A)
        XCTAssertEqual(AccentColor.hex(hue: hs.hue, saturation: hs.saturation), 0xFF7A1A)
    }

    func testCollapsedNoticeKeysAreDistinct() {
        let keys = CollapsedNoticeSetting.allCases.map(\.storageKey)
        XCTAssertEqual(Set(keys).count, keys.count)
    }

    /// 여는 방식: 바로(기존 0.15초) · 머무르면 0.6초 · 누르면 올려도 안 열림. 기본은 바로.
    func testNotchOpenModeDelays() {
        XCTAssertEqual(NotchOpenMode.instant.hoverDelay, 0.15)
        XCTAssertEqual(NotchOpenMode.dwell.hoverDelay, 0.6)
        XCTAssertNil(NotchOpenMode.click.hoverDelay)
        XCTAssertEqual(Set(NotchOpenMode.allCases.map(\.symbol)).count, 3)
    }

    /// 단축키: 끔은 등록 안 함, 나머지는 스페이스 + 보조키가 서로 다름
    func testShortcutCombos() {
        XCTAssertNil(HotKeyCenter.combo(for: .off))
        let a = HotKeyCenter.combo(for: .optionSpace), b = HotKeyCenter.combo(for: .shiftCommandSpace)
        XCTAssertEqual(a?.key, 49)
        XCTAssertEqual(b?.key, 49)
        XCTAssertNotEqual(a?.modifiers, b?.modifiers)
    }

    /// 알림 시간 · 기간 값
    func testNoticeDurations() {
        XCTAssertEqual(NoticeShowDuration.allCases.map(\.seconds), [3, 5, 8])
        XCTAssertEqual(NoticeKeepWindow.day.interval, 24 * 60 * 60)
        XCTAssertEqual(NoticeKeepWindow.threeDays.interval, 3 * 24 * 60 * 60)
    }

    /// 온도: 섭씨는 반올림, 화씨는 바꿔서 반올림
    func testWeatherDegrees() {
        XCTAssertEqual(WeatherSetting.degrees(9.2, unit: .celsius), 9)
        XCTAssertEqual(WeatherSetting.degrees(-3.2, unit: .celsius), -3)
        XCTAssertEqual(WeatherSetting.degrees(0, unit: .fahrenheit), 32)
        XCTAssertEqual(WeatherSetting.degrees(9.2, unit: .fahrenheit), 49)
        XCTAssertEqual(WeatherSetting.degrees(-40, unit: .fahrenheit), -40)
    }
}
