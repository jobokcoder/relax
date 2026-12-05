import XCTest
@testable import Relax

final class SlackWatcherTests: XCTestCase {
    private func blob(_ request: [String: Any]) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: ["app": "com.tinyspeck.slackmacgap", "req": request], format: .binary, options: 0)
    }

    func testDirectMessageUsesTitleAsSender() throws {
        let message = SlackWatcher.parse(id: 7, data: try blob(["titl": "김민지", "body": "회의 자료 올렸어요\n두 번째 줄"]), date: Date())
        XCTAssertEqual(message?.sender, "김민지")
        XCTAssertEqual(message?.text, "회의 자료 올렸어요")
    }

    func testChannelMentionPrefersSubtitleAsSender() throws {
        let message = SlackWatcher.parse(id: 8, data: try blob(["titl": "#개발", "subt": "이준호", "body": "@나 확인 부탁"]), date: Date())
        XCTAssertEqual(message?.sender, "이준호")
    }

    func testDeepLinkFromIdentifier() throws {
        let dm = SlackWatcher.parse(id: 1, data: try blob(["titl": "김민지", "body": "안녕", "iden": "T0000TEAM01|D01ABCDEFGH|1733380000.000100"]), date: Date())
        XCTAssertEqual(dm?.deepLink?.absoluteString, "slack://channel?team=T0000TEAM01&id=D01ABCDEFGH")
        // 리마인더처럼 채널이 없으면 바로가기 없이 Slack 앱만 연다.
        let reminder = SlackWatcher.parse(id: 2, data: try blob(["titl": "리마인더", "body": "시험", "iden": "T0000TEAM01|saved|Sa0CPW622ULC|29940990"]), date: Date())
        XCTAssertNil(reminder?.deepLink)
    }

    func testBrokenDataIsIgnored() {
        XCTAssertNil(SlackWatcher.parse(id: 9, data: Data("엉뚱한 값".utf8), date: Date()))
    }

    func testSlackPriorityIsBelowTimerAboveMusic() {
        XCTAssertEqual(CollapsedPriority.resolve(CollapsedInputs(timerRunning: true, slackMessage: true)), .timerRunning)
        XCTAssertEqual(CollapsedPriority.resolve(CollapsedInputs(slackMessage: true, musicPlaying: true)), .slack)
    }

    func testOtherAppsUseTitleAsSender() throws {
        // 메일: 제목 = 보낸 사람, 부제목 = 메일 제목
        let mail = SlackWatcher.parse(id: 3, data: try blob(["titl": "이준호", "subt": "주간 보고", "body": "이번 주 정리입니다"]), date: Date(), bundleID: "com.apple.mail")
        XCTAssertEqual(mail?.sender, "이준호")
        XCTAssertEqual(mail?.text, "주간 보고")
        XCTAssertEqual(mail?.bundleID, "com.apple.mail")
        // 다른 앱은 Slack 바로가기를 만들지 않는다.
        let kakao = SlackWatcher.parse(id: 4, data: try blob(["titl": "김민지", "body": "점심 뭐 먹어요?", "iden": "T0000TEAM01|D01ABCDEFGH"]), date: Date(), bundleID: "com.kakao.KakaoTalkMac")
        XCTAssertEqual(kakao?.text, "점심 뭐 먹어요?")
        XCTAssertNil(kakao?.deepLink)
        // 보낸 사람이 없으면 앱 이름
        let noTitle = SlackWatcher.parse(id: 5, data: try blob(["body": "새 메시지"]), date: Date(), bundleID: "com.apple.MobileSMS")
        XCTAssertEqual(noTitle?.sender, "메시지")
    }

    func testDefaultNoticeAppsIncludeMessengers() {
        let ids = NoticeApp.known.map(\.bundleID)
        for id in ["com.tinyspeck.slackmacgap", "com.kakao.KakaoTalkMac", "com.apple.MobileSMS", "com.apple.mail"] {
            XCTAssertTrue(ids.contains(id), id)
        }
    }
}
