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

final class NoticeHistoryTests: XCTestCase {
    private func message(_ id: Int64) -> SlackMessage {
        SlackMessage(id: id, sender: "보낸이\(id)", text: "내용", date: Date())
    }

    /// 새 알림(오래된 것부터 옴)은 위로, 같은 번호는 한 번만, 최대 50개.
    func testMergeNewestFirstWithoutDuplicates() {
        var history = SlackWatcher.merged(history: [], adding: [message(1), message(2)])
        XCTAssertEqual(history.map(\.id), [2, 1])
        history = SlackWatcher.merged(history: history, adding: [message(2), message(3)])
        XCTAssertEqual(history.map(\.id), [3, 2, 1])
        history = SlackWatcher.merged(history: history, adding: (4...60).map { message($0) })
        XCTAssertEqual(history.count, SlackWatcher.historyLimit)
        XCTAssertEqual(history.first?.id, 60)
    }

    /// 남기는 기간보다 오래된 알림은 합칠 때 빠진다.
    func testMergeDropsOlderThanKeepWindow() {
        let now = Date()
        let old = SlackMessage(id: 1, sender: "a", text: "옛 알림", date: now.addingTimeInterval(-7 * 60 * 60))
        let fresh = SlackMessage(id: 2, sender: "b", text: "새 알림", date: now.addingTimeInterval(-60))
        let since = now.addingTimeInterval(-NoticeKeepWindow.sixHours.interval)
        XCTAssertEqual(SlackWatcher.merged(history: [old], adding: [fresh], since: since).map(\.id), [2])
        XCTAssertEqual(SlackWatcher.merged(history: [old], adding: [fresh]).map(\.id), [2, 1])
    }
}

final class NoticeSenderTests: XCTestCase {
    /// 알림 기록은 번들 ID 를 소문자로 둔다(카카오톡 알림이 빠지던 원인). 원래 표기로 되돌린다.
    func testCanonicalBundleIDIgnoresCase() {
        let apps = NoticeApp.known.map(\.bundleID)
        XCTAssertEqual(SlackWatcher.canonicalBundleID("com.kakao.kakaotalkmac", apps: apps), "com.kakao.KakaoTalkMac")
        XCTAssertEqual(SlackWatcher.canonicalBundleID("com.apple.mobilesms", apps: apps), "com.apple.MobileSMS")
        XCTAssertEqual(SlackWatcher.canonicalBundleID("com.example.other", apps: apps), "com.example.other")
    }

    func testTrimSlackTitleSuffix() {
        XCTAssertEqual(SlackWatcher.trimmedSender("탁유원 님의 새 메시지"), "탁유원")
        XCTAssertEqual(SlackWatcher.trimmedSender("#proj-alpha의 새 메시지"), "#proj-alpha")
        XCTAssertEqual(SlackWatcher.trimmedSender("team-개발의 새 메시지"), "team-개발")
        XCTAssertEqual(SlackWatcher.trimmedSender("김철수"), "김철수")
        XCTAssertEqual(SlackWatcher.trimmedSender("의 새 메시지"), "의 새 메시지")
    }
}

final class NoticesHeightTests: XCTestCase {
    /// 알림이 적으면 기존 높이(256), 많아지면 줄 수만큼 늘고 400에서 멈춘다(그 뒤로는 스크롤).
    func testHeightGrowsWithRowsAndStopsAtMax() {
        XCTAssertEqual(NotchViewModel.noticesPanelHeight(count: 0), 256)
        XCTAssertEqual(NotchViewModel.noticesPanelHeight(count: 4), 256)
        // 4줄(7~8개): 46+16+24+30+8 + 4×46+3×8 + 4 = 336
        XCTAssertEqual(NotchViewModel.noticesPanelHeight(count: 7), 336)
        XCTAssertEqual(NotchViewModel.noticesPanelHeight(count: 8), 336)
        XCTAssertEqual(NotchViewModel.noticesPanelHeight(count: 10), 390)
        XCTAssertEqual(NotchViewModel.noticesPanelHeight(count: 12), 400)
        XCTAssertEqual(NotchViewModel.noticesPanelHeight(count: 50), 400)
    }
}
