import AppKit
import Combine
import Foundation

/// 지금 재생 중인 곡(맥 전체: 음악 앱 · Spotify · 브라우저 등)
struct NowPlaying: Equatable {
    var bundleID: String?
    var appName: String?
    var title: String
    var artist: String
    var album: String
    var isPlaying: Bool
    var duration: TimeInterval?
    /// `elapsedAt` 시각의 재생 위치
    var elapsed: TimeInterval
    var elapsedAt: Date

    /// 지금 시각의 재생 위치(재생 중이면 흐른 만큼 더함)
    func position(at date: Date) -> TimeInterval {
        let value = isPlaying ? elapsed + date.timeIntervalSince(elapsedAt) : elapsed
        guard let duration, duration > 0 else { return max(0, value) }
        return min(max(0, value), duration)
    }

    /// 0~1 재생한 비율(길이를 모르면 nil)
    func progress(at date: Date) -> Double? {
        guard let duration, duration > 0 else { return nil }
        return position(at: date) / duration
    }
}

/// 맥 전체 '지금 재생 중' 정보 (개발 지시문 4장 음악, 사용자 선택: A 맥 전체 재생 정보).
///
/// macOS 15.4 부터 일반 앱은 MediaRemote(비공개)를 직접 못 읽고, macOS 27 에서는 osascript 길도 막혔다.
/// 그래서 앱에 넣은 읽기 모듈(소스: tools/nowplaying, 압축해서 넣고 켤 때 풂)을 애플이 서명한 `/usr/bin/perl` 로
/// 띄워 두고(`relax-now-playing.pl`), 한 줄 JSON 을 받는다.
/// 비공개 기능이라 macOS 업데이트로 막힐 수 있다. 막히면 곡이 늘 없음으로 보이고, 앱은 그대로 돈다.
@MainActor
final class NowPlayingService: ObservableObject {
    @Published private(set) var current: NowPlaying?
    @Published private(set) var artwork: NSImage?

    /// 일시정지 뒤 이만큼 지나면 접힌 노치에서는 뺀다(홈 카드에는 남김).
    static let pausedCollapsedTimeout: TimeInterval = 60
    @Published private(set) var showsInCollapsed = false

    private var process: Process?
    private var buffer = Data()
    private var restarts = 0
    private var pauseWork: DispatchWorkItem?
    /// 위치를 옮긴 직후에는 스크립트가 아직 옛 위치를 알려 줄 수 있어서 잠깐 무시한다.
    private var seekHoldUntil = Date.distantPast

    /// 읽기 모듈 위치. Xcode 가 실행 파일을 리소스로 두면 앱에 링크해 버려서, 압축해 넣고 여기서 푼다.
    private static let helper: (script: URL, library: URL)? = {
        guard let script = Bundle.main.url(forResource: "relax-now-playing", withExtension: "pl"),
              let packed = Bundle.main.url(forResource: "RelaxNowPlaying", withExtension: "lzfse"),
              let compressed = try? Data(contentsOf: packed),
              let library = try? (compressed as NSData).decompressed(using: .lzfse) as Data else { return nil }
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("com.jobokcoder.relax", isDirectory: true)
        let target = folder.appendingPathComponent("RelaxNowPlaying.dylib")
        if (try? Data(contentsOf: target)) != library {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: target)
            guard (try? library.write(to: target)) != nil else { return nil }
        }
        return (script, target)
    }()

    private static func helperProcess(_ function: String) -> Process? {
        guard let helper else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [helper.script.path, helper.library.path, function]
        return process
    }

    func start() {
        guard process == nil, let process = Self.helperProcess("relax_stream") else { return }
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            Task { @MainActor in self?.receive(data) }
        }
        process.terminationHandler = { [weak self] _ in
            Task { @MainActor in self?.restartLater() }
        }
        do {
            try process.run()
            self.process = process
        } catch {
            self.process = nil
        }
    }

    func stop() {
        process?.terminationHandler = nil
        process?.terminate()
        process = nil
    }

    /// 스크립트가 죽으면 조금 기다렸다 다시 띄운다(5번까지).
    private func restartLater() {
        process = nil
        guard restarts < 5 else { return }
        restarts += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(restarts) * 2) { [weak self] in self?.start() }
    }

    private func receive(_ data: Data) {
        guard !data.isEmpty else { return }
        buffer.append(data)
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<newline]
            buffer.removeSubrange(buffer.startIndex...newline)
            if let snapshot = try? JSONDecoder().decode(Snapshot.self, from: line) {
                apply(snapshot)
            }
        }
    }

    private struct Snapshot: Decodable {
        var playing: Bool?
        var bundle: String?
        var app: String?
        var title: String?
        var artist: String?
        var album: String?
        var duration: Double?
        var elapsed: Double?
        var rate: Double?
        var artwork: String?
        var trackChanged: Bool?
    }

    private func apply(_ snapshot: Snapshot) {
        restarts = 0
        guard let title = snapshot.title, !title.isEmpty else {
            if current != nil { current = nil }
            artwork = nil
            updateCollapsed()
            return
        }
        let playing = snapshot.playing ?? ((snapshot.rate ?? 0) > 0)
        let next = NowPlaying(
            bundleID: snapshot.bundle,
            appName: snapshot.app,
            title: title,
            artist: snapshot.artist ?? "",
            album: snapshot.album ?? "",
            isPlaying: playing,
            duration: snapshot.duration.flatMap { $0 > 0 ? $0 : nil },
            elapsed: snapshot.elapsed ?? 0,
            elapsedAt: Date()
        )
        // 표지는 곡이 바뀐 뒤 조금 늦게 오기도 해서, 올 때마다 바꾸고 곡이 바뀌면 일단 비운다.
        if let encoded = snapshot.artwork {
            artwork = Data(base64Encoded: encoded).flatMap { NSImage(data: $0) }
        } else if snapshot.trackChanged == true {
            artwork = nil
        }
        var merged = next
        if let current, current.title == next.title, current.isPlaying == next.isPlaying {
            // 옮긴 직후이거나, 앱이 계산한 위치와 1.5초 안쪽으로만 다르면 기준을 그대로 둔다.
            // (매번 기준을 바꾸면 막대가 앞뒤로 조금씩 흔들려 보인다)
            let drift = abs(current.position(at: next.elapsedAt) - next.elapsed)
            if Date() < seekHoldUntil || drift < 1.5 {
                merged.elapsed = current.elapsed
                merged.elapsedAt = current.elapsedAt
            }
        }
        if merged != current { current = merged }
        updateCollapsed()
    }

    /// 재생 중이면 접힌 노치에 보이고, 멈춘 뒤 1분이 지나면 뺀다.
    private func updateCollapsed() {
        pauseWork?.cancel()
        pauseWork = nil
        guard let current else {
            if showsInCollapsed { showsInCollapsed = false }
            return
        }
        if current.isPlaying {
            if !showsInCollapsed { showsInCollapsed = true }
            return
        }
        guard showsInCollapsed else { return }
        let work = DispatchWorkItem { [weak self] in self?.showsInCollapsed = false }
        pauseWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.pausedCollapsedTimeout, execute: work)
    }

    // MARK: 재생 제어

    enum Command: Int {
        case play = 0, pause = 1, toggle = 2, next = 4, previous = 5
    }

    func send(_ command: Command) {
        // 누른 즉시 보이게 먼저 바꿔 두고, 스크립트가 실제 상태를 다시 알려 준다.
        if var playing = current, command == .toggle || command == .play || command == .pause {
            let now = Date()
            playing.elapsed = playing.position(at: now)
            playing.elapsedAt = now
            playing.isPlaying = command == .toggle ? !playing.isPlaying : command == .play
            current = playing
            updateCollapsed()
        }
        guard let process = Self.helperProcess("relax_command") else { return }
        process.environment = ["RELAX_COMMAND": String(command.rawValue)]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
    }

    /// 곡 안의 위치(초)로 옮긴다. 누른 즉시 보이게 먼저 바꿔 둔다.
    func seek(to seconds: TimeInterval) {
        if var playing = current {
            playing.elapsed = max(0, seconds)
            playing.elapsedAt = Date()
            current = playing
        }
        seekHoldUntil = Date().addingTimeInterval(1.5)
        guard let process = Self.helperProcess("relax_seek") else { return }
        process.environment = ["RELAX_SEEK": String(format: "%.3f", seconds)]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
    }

    /// 재생 중인 앱(없으면 음악 앱)을 연다.
    func openPlayerApp() {
        let id = current?.bundleID ?? "com.apple.Music"
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    }

    #if DEBUG
    func debugSet(_ value: NowPlaying?) {
        current = value
        updateCollapsed()
    }
    #endif
}
