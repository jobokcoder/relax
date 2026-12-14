import AppKit
import Combine
import Foundation
import SQLite3

/// 메신저 · 메일 앱에서 온 알림 하나 (처음엔 Slack 만 받아서 이름이 SlackMessage 다)
struct SlackMessage: Equatable, Identifiable {
    let id: Int64
    let sender: String
    let text: String
    let date: Date
    /// 알림을 보낸 앱
    var bundleID: String = SlackWatcher.slackBundleID
    /// 본문 전체(최대 300자, '자세히' 모양에서 씀)
    var body: String = ""
    /// 알림의 대화 위치(팀 · 채널). 있으면 누를 때 그 대화로 바로 간다.
    var teamID: String? = nil
    var channelID: String? = nil

    /// slack://channel?team=T…&id=C…
    var deepLink: URL? {
        guard bundleID == SlackWatcher.slackBundleID, let teamID, let channelID else { return nil }
        return URL(string: "slack://channel?team=\(teamID)&id=\(channelID)")
    }
}

/// Slack 멘션 · DM 과 다른 메신저 · 메일 알림 (개발 지시문 3-1 · 6단계, 사용자 선택: B 맥 알림 기록 읽기).
/// 받을 앱은 `NoticeApp.enabledBundleIDs`(기본: 자주 쓰는 메신저와 메일, 7단계 설정에서 고름).
///
/// 앱이 맥에 띄운 알림을 맥 알림 기록(sqlite)에서 읽는다. 토큰이 필요 없지만
/// 알림 기록은 보호 폴더라 Relax 에 '전체 디스크 접근 권한'이 있어야 한다. 권한이 없거나
/// 비공식 형식이 바뀌어 읽지 못하면 알림만 조용히 빠진다(3-11).
@MainActor
final class SlackWatcher: ObservableObject {
    enum Access: Equatable { case unknown, granted, denied }

    nonisolated static let slackBundleID = "com.tinyspeck.slackmacgap"
    /// 접힌 노치에 보이는 시간(초): 보라 줄이 이만큼 동안 줄어든다. 설정 › 더 보기에서 3 · 5 · 8초.
    static var showDuration: TimeInterval { NoticeShowDuration.saved.seconds }

    @Published private(set) var access: Access = .unknown
    /// 지금 접힌 노치에 보여 줄 메시지(5초 동안)
    @Published private(set) var showing: SlackMessage?
    /// 알림 탭 목록(새것이 위). 알림 내용은 민감할 수 있어 메모리에만 둔다.
    /// 앱을 켤 때 남기는 기간(기본 하루) 안의 알림을 채우고, 그 뒤 오는 알림을 위에 쌓는다.
    @Published private(set) var history: [SlackMessage] = []

    /// 알림 탭에 남기는 개수 · 앱을 켤 때 가져오는 기간
    nonisolated static let historyLimit = 50
    /// 설정 › 더 보기에서 6시간 · 하루 · 3일
    nonisolated static var historyWindow: TimeInterval { NoticeKeepWindow.saved.interval }

    private var lastRecordID: Int64?
    private var pollTimer: Timer?
    private var hideWork: DispatchWorkItem?

    nonisolated static var databaseURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Group Containers/group.com.apple.usernoted/db2/db")
    }

    func start() {
        poll()
        setPollInterval(Self.fastPoll)
    }

    /// 감시를 못 붙였을 때(권한 없음 · 기록 파일 없음) 확인 간격. 권한이 생기면 곧바로 알아챈다.
    nonisolated static let fastPoll: TimeInterval = 2
    /// 파일 감시가 붙어 있을 때 놓친 것을 줍는 확인 간격
    nonisolated static let slowPoll: TimeInterval = 30

    private var watchers: [DispatchSourceFileSystemObject] = []
    private var pendingPoll: DispatchWorkItem?

    private func setPollInterval(_ interval: TimeInterval) {
        guard pollTimer?.timeInterval != interval else { return }
        pollTimer?.invalidate()
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        // 맥이 다른 깨어남과 묶을 수 있게 여유를 준다(배터리).
        timer.tolerance = interval * 0.1
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    /// 알림 기록은 WAL 모드 sqlite 라 새 알림은 먼저 `db-wal` 에 쓰인다.
    /// 그 파일이 바뀔 때만 읽으면 2초마다 열어 보지 않아도 알림이 바로 뜬다.
    private func attachWatchers() {
        guard watchers.isEmpty else { return }
        let wal = Self.databaseURL.path + "-wal"
        let fd = Darwin.open(wal, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd, eventMask: [.write, .extend, .delete, .rename, .revoke], queue: .main
        )
        source.setEventHandler { [weak self, weak source] in
            MainActor.assumeIsolated {
                guard let self, let source else { return }
                if !source.data.isDisjoint(with: [.delete, .rename, .revoke]) {
                    // 기록 파일이 새로 만들어졌다. 다음 확인 때 다시 붙인다.
                    self.detachWatchers()
                    self.setPollInterval(Self.fastPoll)
                }
                self.pollSoon()
            }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        watchers = [source]
        setPollInterval(Self.slowPoll)
    }

    private func detachWatchers() {
        watchers.forEach { $0.cancel() }
        watchers = []
    }

    /// 한 알림에 쓰기가 여러 번 일어나므로 잠깐 모았다가 한 번만 읽는다.
    private func pollSoon() {
        pendingPoll?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.poll() }
        pendingPoll = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    /// 새 알림이 있는지 본다. 처음에는 지금까지 쌓인 것은 건너뛴다.
    private func poll() {
        let since = lastRecordID
        let apps = NoticeApp.enabledBundleIDs
        Task.detached(priority: .utility) {
            let result = Self.read(after: since, apps: apps)
            await MainActor.run { self.handle(result) }
        }
    }

    private func handle(_ result: ReadResult) {
        switch result {
        case .denied:
            if access != .denied { access = .denied }
            detachWatchers()
            setPollInterval(Self.fastPoll)
        case let .records(maxID, messages):
            if access != .granted { access = .granted }
            attachWatchers()
            let isFirst = lastRecordID == nil
            lastRecordID = max(lastRecordID ?? 0, maxID)
            history = Self.merged(history: history, adding: messages, since: Date().addingTimeInterval(-Self.historyWindow))
            // 앱을 켜기 전에 온 알림은 접힌 노치에 띄우지 않는다(목록에만 넣는다).
            if !isFirst, let newest = messages.last { show(newest) }
        }
        writeDebugStatus()
    }

    private func show(_ message: SlackMessage) {
        NoticeApp.prepare(message.bundleID)
        hideWork?.cancel()
        showing = message
        let work = DispatchWorkItem { [weak self] in self?.showing = nil }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.showDuration, execute: work)
    }

    /// 접힌 노치의 알림을 눌렀을 때: Slack 은 그 대화로, 다른 앱은 그 앱을 앞으로 가져온다.
    func openSlack() {
        hideWork?.cancel()
        let link = showing?.deepLink
        let bundleID = showing?.bundleID ?? Self.slackBundleID
        showing = nil
        if let link, NSWorkspace.shared.open(link) { return }
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    /// 새 알림(오래된 것부터)을 목록 위에 쌓는다. 같은 번호는 한 번만, 최대 50개.
    /// 알림 기록의 소문자 번들 ID 를 고른 앱 목록의 원래 표기로 되돌린다(아이콘 · 이름 · 색을 찾을 때 쓴다).
    nonisolated static func canonicalBundleID(_ raw: String, apps: [String]) -> String {
        apps.first { $0.caseInsensitiveCompare(raw) == .orderedSame } ?? raw
    }

    /// since 를 주면 그보다 오래된 알림은 뺀다(남기는 기간).
    nonisolated static func merged(history: [SlackMessage], adding messages: [SlackMessage], since: Date? = nil) -> [SlackMessage] {
        let known = Set(history.map(\.id))
        let fresh = messages.filter { !known.contains($0.id) }.reversed()
        let all = fresh + history
        let kept = since.map { limit in all.filter { $0.date >= limit } } ?? Array(all)
        return Array(kept.prefix(historyLimit))
    }

    /// 알림 탭에서 누른 알림: Slack 은 그 대화로, 다른 앱은 그 앱을 연다.
    func open(_ message: SlackMessage) {
        if let link = message.deepLink, NSWorkspace.shared.open(link) { return }
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: message.bundleID) {
            NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    func removeFromHistory(_ message: SlackMessage) {
        history.removeAll { $0.id == message.id }
    }

    func clearHistory() {
        history.removeAll()
    }

    /// 남기는 기간을 줄였을 때 오래된 알림을 바로 뺀다. 늘린 기간만큼은 다음에 앱을 켤 때 채워진다.
    func trimHistory() {
        let trimmed = Self.merged(history: history, adding: [], since: Date().addingTimeInterval(-Self.historyWindow))
        if trimmed.count != history.count { history = trimmed }
    }

    /// 시스템 설정의 '전체 디스크 접근 권한' 화면을 연다(7단계 설정 · 첫 실행 화면에서도 씀).
    func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: 알림 기록 읽기

    enum ReadResult {
        case denied
        case records(maxID: Int64, messages: [SlackMessage])
    }

    /// 알림 기록에서 고른 앱들의 알림을 읽는다. `after` 가 없으면 가장 큰 번호만 알아낸다.
    nonisolated static func read(after: Int64?, apps: [String]) -> ReadResult {
        var db: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX
        guard sqlite3_open_v2(databaseURL.path, &db, flags, nil) == SQLITE_OK, let db else {
            sqlite3_close(db)
            return .denied
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 500)

        // 고른 앱이 하나도 없어도 번호는 따라가야 해서 빈 값 하나를 넣는다.
        let apps = apps.isEmpty ? [""] : apps
        let placeholders = Array(repeating: "?", count: apps.count).joined(separator: ",")
        let sql = """
            SELECT r.rec_id, r.data, r.delivered_date, a.identifier
            FROM record r JOIN app a ON a.app_id = r.app_id
            WHERE lower(a.identifier) IN (\(placeholders)) AND r.rec_id > ?
            ORDER BY r.rec_id
            """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            // 파일은 열려도 보호 폴더면 읽을 때 실패한다.
            return .denied
        }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (index, app) in apps.enumerated() {
            // 알림 기록에는 번들 ID 가 소문자로 들어 있다(com.kakao.kakaotalkmac).
            sqlite3_bind_text(statement, Int32(index + 1), app.lowercased(), -1, transient)
        }
        sqlite3_bind_int64(statement, Int32(apps.count + 1), after ?? 0)

        var maxID = after ?? 0
        var messages: [SlackMessage] = []
        let recentSince = Date().addingTimeInterval(-historyWindow)
        while true {
            let step = sqlite3_step(statement)
            if step == SQLITE_DONE { break }
            guard step == SQLITE_ROW else { return after == nil ? .denied : .records(maxID: maxID, messages: messages) }
            let id = sqlite3_column_int64(statement, 0)
            maxID = max(maxID, id)
            let date = Date(timeIntervalSinceReferenceDate: sqlite3_column_double(statement, 2))
            // 처음 읽을 때는 알림 탭에 채울 최근 것(남기는 기간)만 읽는다.
            if after == nil, date < recentSince { continue }
            guard let blob = sqlite3_column_blob(statement, 1) else { continue }
            let data = Data(bytes: blob, count: Int(sqlite3_column_bytes(statement, 1)))
            let raw = sqlite3_column_text(statement, 3).map { String(cString: $0) } ?? slackBundleID
            let bundleID = canonicalBundleID(raw, apps: apps)
            if let message = parse(id: id, data: data, date: date, bundleID: bundleID) { messages.append(message) }
        }
        // 처음 읽을 때는 고른 앱 알림이 없어도 전체에서 가장 큰 번호를 기억해 둔다.
        if after == nil, maxID == 0 {
            var maxStatement: OpaquePointer?
            if sqlite3_prepare_v2(db, "SELECT IFNULL(MAX(rec_id), 0) FROM record", -1, &maxStatement, nil) == SQLITE_OK,
               sqlite3_step(maxStatement) == SQLITE_ROW {
                maxID = sqlite3_column_int64(maxStatement, 0)
            }
            sqlite3_finalize(maxStatement)
        }
        return .records(maxID: maxID, messages: messages)
    }

    /// Slack 제목의 꼬리말을 뗀다: "탁유원 님의 새 메시지" → "탁유원", "#채널의 새 메시지" → "#채널"
    nonisolated static func trimmedSender(_ text: String) -> String {
        for suffix in [" 님의 새 메시지", "님의 새 메시지", "의 새 메시지"] where text.hasSuffix(suffix) {
            let head = String(text.dropLast(suffix.count)).trimmingCharacters(in: .whitespaces)
            if !head.isEmpty { return head }
        }
        return text
    }

    /// 알림 내용(plist): req.titl 제목, req.subt 부제목, req.body 본문
    nonisolated static func parse(id: Int64, data: Data, date: Date, bundleID: String = slackBundleID) -> SlackMessage? {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let request = plist["req"] as? [String: Any] else { return nil }
        let title = (request["titl"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let subtitle = (request["subt"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let body = (request["body"] as? String) ?? ""
        let bodyFirstLine = body.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let isSlack = bundleID == slackBundleID
        var sender: String
        let firstLine: String
        if isSlack {
            // Slack 채널 알림은 제목이 채널, 부제목이 보낸 사람인 경우가 있다.
            sender = subtitle.isEmpty ? title : subtitle
            firstLine = bodyFirstLine
        } else {
            // 메일 등은 제목이 보낸 사람, 부제목이 메일 제목이다.
            sender = title.isEmpty ? subtitle : title
            firstLine = (!title.isEmpty && !subtitle.isEmpty) ? subtitle : bodyFirstLine
        }
        sender = trimmedSender(sender)
        guard !sender.isEmpty || !firstLine.isEmpty else { return nil }
        // req.iden 은 "팀|채널|…" 모양이다. 채널(C · D · G 로 시작)이 있으면 바로가기를 만든다.
        let parts = ((request["iden"] as? String) ?? "").split(separator: "|").map(String.init)
        let team = isSlack ? parts.first { $0.hasPrefix("T") } : nil
        let channel = isSlack ? parts.dropFirst().first { ["C", "D", "G"].contains($0.prefix(1)) && $0.count >= 9 } : nil
        return SlackMessage(
            id: id, sender: sender.isEmpty ? NoticeApp.fallbackName(for: bundleID) : sender, text: firstLine, date: date,
            bundleID: bundleID,
            body: String(body.trimmingCharacters(in: .whitespacesAndNewlines).prefix(300)),
            teamID: team, channelID: channel
        )
    }

    private func writeDebugStatus() {
        #if DEBUG
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("com.jobokcoder.relax", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let showing { lastShownDebug = "\(showing.sender) · \(showing.text)" }
        let text = "access=\(access) lastRecordID=\(lastRecordID.map(String.init) ?? "nil") showing=\(showing?.sender ?? "-") lastShown=\(lastShownDebug)\n"
            + Self.debugLatestSlackRecord() + Self.debugAppSummary()
        try? text.write(to: folder.appendingPathComponent("slack-status.txt"), atomically: true, encoding: .utf8)
        #endif
    }

    #if DEBUG
    private var lastShownDebug = "-"

    /// 화면 확인용: 가장 최근 Slack 알림 내용(plist 의 req 키와 값 앞부분)
    nonisolated static func debugLatestSlackRecord() -> String {
        var db: OpaquePointer?
        guard sqlite3_open_v2(databaseURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db else { return "" }
        defer { sqlite3_close(db) }
        var statement: OpaquePointer?
        let sql = "SELECT r.rec_id, r.data FROM record r JOIN app a ON a.app_id = r.app_id WHERE a.identifier = ? ORDER BY r.rec_id DESC LIMIT 1"
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return "prepare failed\n" }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, slackBundleID, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        guard sqlite3_step(statement) == SQLITE_ROW, let blob = sqlite3_column_blob(statement, 1) else { return "no slack record\n" }
        let data = Data(bytes: blob, count: Int(sqlite3_column_bytes(statement, 1)))
        let plist = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
        let request = plist?["req"] as? [String: Any] ?? [:]
        let pairs = request.map { "\($0.key)=\(String(describing: $0.value).prefix(40))" }.sorted().joined(separator: " | ")
        return "latest rec=\(sqlite3_column_int64(statement, 0)) top=\(plist?.keys.sorted() ?? []) req: \(pairs)\n"
    }

    /// 화면 확인용: 알림 기록에 있는 앱별 개수 · 마지막 번호 · 마지막 시각과, 카카오톡 마지막 알림의 키(내용은 길이만)
    nonisolated static func debugAppSummary() -> String {
        var db: OpaquePointer?
        guard sqlite3_open_v2(databaseURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db else { return "" }
        defer { sqlite3_close(db) }
        var lines = ["apps:"]
        var statement: OpaquePointer?
        let sql = "SELECT a.identifier, count(r.rec_id), max(r.rec_id), max(r.delivered_date) FROM app a LEFT JOIN record r ON r.app_id = a.app_id GROUP BY a.app_id ORDER BY (a.identifier LIKE '%kakao%' OR a.identifier LIKE '%tinyspeck%') DESC, 3 DESC LIMIT 12"
        if sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK {
            while sqlite3_step(statement) == SQLITE_ROW {
                let id = sqlite3_column_text(statement, 0).map { String(cString: $0) } ?? "?"
                let date = Date(timeIntervalSinceReferenceDate: sqlite3_column_double(statement, 3))
                lines.append("  \(id) n=\(sqlite3_column_int(statement, 1)) max=\(sqlite3_column_int64(statement, 2)) last=\(date)")
            }
        }
        sqlite3_finalize(statement)
        statement = nil
        let kakao = "SELECT r.rec_id, r.data FROM record r JOIN app a ON a.app_id = r.app_id WHERE a.identifier LIKE '%kakao%' ORDER BY r.rec_id DESC LIMIT 3"
        if sqlite3_prepare_v2(db, kakao, -1, &statement, nil) == SQLITE_OK {
            while sqlite3_step(statement) == SQLITE_ROW, let blob = sqlite3_column_blob(statement, 1) {
                let data = Data(bytes: blob, count: Int(sqlite3_column_bytes(statement, 1)))
                let plist = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
                let request = plist?["req"] as? [String: Any] ?? [:]
                let shape = request.map { "\($0.key)=\(type(of: $0.value))(\(String(describing: $0.value).count))" }.sorted().joined(separator: " ")
                let parsed = parse(id: 0, data: data, date: Date(), bundleID: "com.kakao.KakaoTalkMac") != nil
                lines.append("kakao rec=\(sqlite3_column_int64(statement, 0)) parsed=\(parsed) top=\(plist?.keys.sorted() ?? []) req: \(shape)")
            }
        }
        sqlite3_finalize(statement)
        return lines.joined(separator: "\n") + "\n"
    }

    func debugShow(_ message: SlackMessage) { show(message) }
    #endif
}

/// 접힌 노치에서 Slack 알림을 보여 주는 모양. 7단계 설정 화면에서 고른다(지금은 UserDefaults "slackStyle").
enum SlackDisplayStyle: String, CaseIterable, Identifiable {
    /// 카메라 아래 한 줄: [보낸 사람] · [첫 줄] (높이 72)
    case basic
    /// 보낸 사람 한 줄 + 메시지 두 줄까지 (높이 100)
    case detailed
    /// 한 줄이 전광판처럼 옆으로 흐름 (높이 72)
    case marquee
    /// 글 없이 날개에 아이콘과 보낸 사람 이름만 (높이 그대로)
    case minimal

    static let defaultsKey = "slackStyle"

    static var current: SlackDisplayStyle {
        UserDefaults.standard.string(forKey: defaultsKey).flatMap(SlackDisplayStyle.init(rawValue:)) ?? .basic
    }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .basic: L("기본")
        case .detailed: L("자세히")
        case .marquee: L("흐르는 글")
        case .minimal: L("간단히")
        }
    }

    /// 설정 화면에 쓰는 짧은 설명
    var summary: String {
        switch self {
        case .basic: L("카메라 아래 한 줄")
        case .detailed: L("보낸 사람 + 두 줄")
        case .marquee: L("한 줄이 옆으로 흐름")
        case .minimal: L("날개에 이름만")
        }
    }

    /// 접힌 노치 높이(nil 이면 한 줄 노치 그대로)
    var collapsedHeight: CGFloat? {
        switch self {
        case .basic, .marquee: 72
        case .detailed: 100
        case .minimal: nil
        }
    }
}
