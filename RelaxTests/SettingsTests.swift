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
}
