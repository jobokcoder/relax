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
        XCTAssertEqual(AccentChoice.allCases.map(\.hex), [0xFF7A1A, 0xC6F05A, 0xFF6FA8, 0xFFFFFF])
    }

    func testCollapsedNoticeKeysAreDistinct() {
        let keys = CollapsedNoticeSetting.allCases.map(\.storageKey)
        XCTAssertEqual(Set(keys).count, keys.count)
    }
}
