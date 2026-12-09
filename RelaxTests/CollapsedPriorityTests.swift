import XCTest
@testable import Relax

/// 접힌 노치 우선순위 (개발 지시문 3-1): 타이머 끝 > 일정 10분 전 > 타이머 진행 중 > Slack > 음악 > 없음
final class CollapsedPriorityTests: XCTestCase {
    func testNothingMeansEmptyIsland() {
        XCTAssertEqual(CollapsedPriority.resolve(CollapsedInputs()), .none)
    }

    func testTimerDoneBeatsEverything() {
        let inputs = CollapsedInputs(timerDone: true, eventSoon: true, timerRunning: true, slackMessage: true, musicPlaying: true)
        XCTAssertEqual(CollapsedPriority.resolve(inputs), .timerDone)
    }

    func testEventSoonBeatsRunningTimer() {
        let inputs = CollapsedInputs(eventSoon: true, timerRunning: true, slackMessage: true, musicPlaying: true)
        XCTAssertEqual(CollapsedPriority.resolve(inputs), .eventSoon)
    }

    func testRunningTimerBeatsSlackAndMusic() {
        let inputs = CollapsedInputs(timerRunning: true, slackMessage: true, musicPlaying: true)
        XCTAssertEqual(CollapsedPriority.resolve(inputs), .timerRunning)
    }

    func testSlackBeatsMusic() {
        let inputs = CollapsedInputs(slackMessage: true, musicPlaying: true)
        XCTAssertEqual(CollapsedPriority.resolve(inputs), .slack)
    }

    func testMusicPlayingAndPaused() {
        XCTAssertEqual(CollapsedPriority.resolve(CollapsedInputs(musicPlaying: true)), .music(playing: true))
        XCTAssertEqual(CollapsedPriority.resolve(CollapsedInputs(musicPlaying: false)), .music(playing: false))
    }

    func testTwoLineStatesOnlyForEventAndSlack() {
        XCTAssertTrue(CollapsedActivity.eventSoon.isTwoLine)
        XCTAssertTrue(CollapsedActivity.slack.isTwoLine)
        XCTAssertFalse(CollapsedActivity.timerRunning.isTwoLine)
        XCTAssertFalse(CollapsedActivity.timerDone.isTwoLine)
        XCTAssertFalse(CollapsedActivity.music(playing: true).isTwoLine)
    }
}

@MainActor
final class TimerEngineTests: XCTestCase {
    func testStartsReadyAndToggles() {
        let engine = TimerEngine()
        XCTAssertFalse(engine.isRunning)
        XCTAssertEqual(engine.statusTag, "준비")

        engine.toggle()
        XCTAssertTrue(engine.isRunning)
        XCTAssertEqual(engine.statusTag, "집중 중")

        engine.toggle()
        XCTAssertFalse(engine.isRunning)
        XCTAssertEqual(engine.statusTag, "준비")
    }

    func testFiveMoreMinutesStartsFiveMinuteRun() {
        let engine = TimerEngine()
        engine.addFiveMinutes()
        XCTAssertTrue(engine.isRunning)
        XCTAssertEqual(engine.total, 300)
        XCTAssertEqual(engine.remain, 300)
        XCTAssertEqual(engine.pinSeconds, 300)
        XCTAssertEqual(engine.pinLabel, "5분")
        XCTAssertEqual(engine.collapsedTicksOn, 12)
        engine.toggle()
    }

    func testTouchingRulerWhileRunningPausesAndEdits() {
        let engine = TimerEngine()
        engine.toggle()
        XCTAssertTrue(engine.isRunning)

        engine.beginDrag(at: 100)
        XCTAssertFalse(engine.isRunning)
        XCTAssertTrue(engine.isEditing)
        XCTAssertEqual(engine.statusTag, "고르는 중")

        // 왼쪽으로 60pt 끌면 값이 1분 넘게 커진다
        let before = engine.ruler.pos
        engine.drag(to: 40)
        XCTAssertGreaterThan(engine.targetPosition, before + 1)
    }

    /// 범위 밖으로 끌어도 1초~30분 안에서 멈춘다(마이너스가 되지 않음).
    func testDragStopsAtEnds() {
        let engine = TimerEngine()
        engine.beginDrag(at: 0)
        for x in stride(from: 0, through: 4000, by: 40) { engine.drag(to: CGFloat(x)) }
        XCTAssertEqual(engine.targetPosition, TimerEngine.minMinutes)
        for x in stride(from: 4000, through: -4000, by: -40) { engine.drag(to: CGFloat(x)) }
        XCTAssertEqual(engine.targetPosition, TimerEngine.maxMinutes)
    }

    /// 끝 쪽으로 세게 던져도 관성이 끝에서 턱 멈추고 범위 안 값으로 확정된다.
    func testFlingStopsAtEdge() async throws {
        let engine = TimerEngine()
        engine.beginDrag(at: 0)
        // 오른쪽으로 빠르게 → 값이 작아지는 쪽(1분 끝)으로 던짐
        for i in 1...6 { engine.drag(to: CGFloat(i * 60)) }
        engine.endDrag()
        try await Task.sleep(nanoseconds: 3_000_000_000)
        XCTAssertFalse(engine.isEditing)
        XCTAssertGreaterThanOrEqual(engine.ruler.pos, TimerEngine.minMinutes)
        XCTAssertGreaterThanOrEqual(engine.total, 1)
        XCTAssertLessThanOrEqual(engine.total, TimerEngine.maxSeconds)
    }

    /// 천천히 끌면 1pt 에 1초 안팎으로 움직인다(정밀 모드).
    func testSlowDragIsFine() {
        let engine = TimerEngine()
        let start = engine.ruler.pos
        engine.beginDrag(at: 100, time: 0)
        // 초당 20pt 로 10pt 끌기
        for i in 1...10 { engine.drag(to: CGFloat(100 - i), time: Double(i) * 0.05) }
        let movedSeconds = (engine.targetPosition - start) * 60
        XCTAssertGreaterThan(movedSeconds, 6)
        XCTAssertLessThan(movedSeconds, 20)
        XCTAssertTrue(engine.ruler.isFine)
    }

    /// 빠르게 끌면 배율이 커지고, 상한을 넘지 않는다.
    func testDragGainCurve() {
        XCTAssertEqual(TimerEngine.dragGain(speed: 10), TimerEngine.fineGain)
        XCTAssertEqual(TimerEngine.dragGain(speed: TimerEngine.normalSpeed), 1, accuracy: 0.0001)
        XCTAssertEqual(TimerEngine.dragGain(speed: 100_000), TimerEngine.maxDragGain)
    }

    /// 200pt 를 보통 속도로 끌면 5분 안팎만 움직인다(차분하게).
    func testTwoHundredPointsIsAboutFiveMinutes() {
        let engine = TimerEngine()
        engine.beginDrag(at: 400, time: 0)
        // 초당 250pt 로 200pt
        for i in 1...40 { engine.drag(to: CGFloat(400 - i * 5), time: Double(i) * 0.02) }
        let moved = abs(engine.targetPosition - Double(engine.total) / 60)
        XCTAssertLessThan(moved, 6.5)
        XCTAssertGreaterThan(moved, 3)
    }

    /// 끄는 동안 눈금자는 손가락 자리로 순간이동하지 않고 짧게 따라와 도착한다.
    func testDragFollowsSmoothly() async throws {
        let engine = TimerEngine()
        engine.beginDrag(at: 400)
        engine.drag(to: 320)
        let target = engine.targetPosition
        XCTAssertNotEqual(engine.ruler.pos, target)
        try await Task.sleep(nanoseconds: 800_000_000)
        XCTAssertEqual(engine.ruler.pos, target, accuracy: 0.001)
        engine.endDrag()
    }

    /// 자석 스냅: 정각 분 반경 안이면 그 분에 붙고, 밖이면 그대로.
    func testMagnetSnap() {
        let r = TimerEngine.magnetRadius
        XCTAssertEqual(TimerEngine.magnet(10.05, radius: r), 10)
        XCTAssertEqual(TimerEngine.magnet(9.95, radius: r), 10)
        XCTAssertEqual(TimerEngine.magnet(10.5, radius: r), 10.5)
        XCTAssertEqual(TimerEngine.magnet(10 + r + 0.01, radius: r), 10 + r + 0.01)
        // 1분 아래(초 단위 구간)는 당기지 않는다
        XCTAssertEqual(TimerEngine.magnet(0.4, radius: r), 0.4)
    }

    func testSecondLabels() {
        XCTAssertEqual(TimerEngine.label(seconds: 1080), "18분")
        XCTAssertEqual(TimerEngine.label(seconds: 150), "2분 30초")
        XCTAssertEqual(TimerEngine.label(seconds: 1), "1초")
        XCTAssertEqual(TimerEngine.label(seconds: 45), "45초")
        XCTAssertEqual(TimerEngine.seconds(atMinutes: 2.5), 150)
    }
}

@MainActor
final class FocusModeTests: XCTestCase {
    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: FocusMode.storageKey)
    }

    /// 단축어가 성공하면 켜진 채로 남고, 같은 이름의 단축어를 부른다.
    func testToggleRunsShortcut() async throws {
        let focus = FocusMode()
        var called: [String] = []
        focus.runner = { called.append($0); return true }
        let start = focus.isOn
        focus.toggle()
        XCTAssertEqual(focus.isOn, !start)
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(called, [start ? FocusMode.offShortcut : FocusMode.onShortcut])
        XCTAssertEqual(focus.isOn, !start)
        XCTAssertFalse(focus.needsSetup)
    }

    /// 단축어가 없으면 원래대로 돌아가고 안내를 띄운다.
    func testMissingShortcutReverts() async throws {
        let focus = FocusMode()
        focus.runner = { _ in false }
        let start = focus.isOn
        focus.toggle()
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(focus.isOn, start)
        XCTAssertTrue(focus.needsSetup)
    }
}

@MainActor
final class ShelfStoreTests: XCTestCase {
    private var root: URL!

    override func setUp() {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("relax-test-\(UUID().uuidString)")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
    }

    /// 보관함에 넣기: 복사면 원본이 남고, 이동이면 원본이 보관함 폴더로 옮겨진다.
    func testShelfAddCopyOrMove() async throws {
        let store = ShelfStore(root: root)
        let outside = root.appendingPathComponent("outside", isDirectory: true)
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        let kept = outside.appendingPathComponent("복사.txt")
        let moved = outside.appendingPathComponent("이동.txt")
        FileManager.default.createFile(atPath: kept.path, contents: Data("a".utf8))
        FileManager.default.createFile(atPath: moved.path, contents: Data("b".utf8))

        let copied = await store.add([kept], mode: .copy)
        XCTAssertEqual(copied, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: kept.path))

        let movedCount = await store.add([moved], mode: .move)
        XCTAssertEqual(movedCount, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: moved.path))
        let inShelf = store.url(of: store.files[0])
        XCTAssertEqual(try String(contentsOf: inShelf, encoding: .utf8), "b")
        XCTAssertEqual(store.files.map(\.name), ["이동.txt", "복사.txt"])
    }

    /// 복사 기록은 최근 3개, 같은 글은 맨 위로 올리고 겹치지 않는다.
    func testClipsKeepRecentThreeWithoutDuplicates() {
        let store = ShelfStore(root: root)
        for text in ["a", "b", "c", "d"] { store.addClip(text) }
        XCTAssertEqual(store.clips.map(\.title), ["d", "c", "b"])
        store.addClip("b")
        XCTAssertEqual(store.clips.map(\.title), ["b", "d", "c"])
        store.addClip("   ")
        XCTAssertEqual(store.clips.count, 3)
    }

    /// 이미지 · 파일도 모으고, 클립보드에서는 파일 → 글 → 이미지 순서로 고른다.
    func testImageAndFileClips() {
        let pasteboard = NSPasteboard(name: .init("relax-test-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }

        let image = NSImage(size: NSSize(width: 4, height: 3), flipped: false) { rect in
            NSColor.orange.setFill(); rect.fill(); return true
        }
        pasteboard.clearContents()
        pasteboard.setData(image.tiffRepresentation!, forType: .tiff)
        guard case let .image(_, type, size)? = ShelfStore.content(of: pasteboard) else {
            return XCTFail("이미지를 못 읽음")
        }
        XCTAssertEqual(type, .tiff)
        XCTAssertEqual(size.width, 4)

        // 브라우저 '이미지 복사'처럼 그림 + 파일 이름 글이면 그림
        pasteboard.setString("photo.webp", forType: .string)
        guard case .image? = ShelfStore.content(of: pasteboard) else { return XCTFail("그림이어야 함") }

        // Word 처럼 서식 있는 글 + 그림이면 글
        pasteboard.setData(Data("{\\rtf1 글}".utf8), forType: .rtf)
        pasteboard.setString("글", forType: .string)
        XCTAssertEqual(ShelfStore.content(of: pasteboard), .text("글"))

        // 실제로 있는 파일만 파일로 본다.
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let url = root.appendingPathComponent("보고서.pdf")
        FileManager.default.createFile(atPath: url.path, contents: Data())
        pasteboard.clearContents()
        pasteboard.writeObjects([url as NSURL])
        XCTAssertEqual(ShelfStore.content(of: pasteboard), .files([url]))

        let store = ShelfStore(root: root)
        store.addClip(.files([url, root.appendingPathComponent("b.txt")]))
        XCTAssertEqual(store.clips.first?.title, "보고서.pdf 외 1개")
    }

    /// 비밀번호 관리자가 표시한 항목은 저장하지 않는다.
    func testConcealedClipsAreSkipped() {
        XCTAssertTrue(ShelfStore.shouldRecord(types: [.string]))
        XCTAssertFalse(ShelfStore.shouldRecord(types: [.string, .init("org.nspasteboard.ConcealedType")]))
        XCTAssertFalse(ShelfStore.shouldRecord(types: [.string, .init("org.nspasteboard.TransientType")]))
    }

    /// 메모는 맨 위에 쌓이고, 다시 열어도 남아 있다.
    func testMemosPersist() {
        let store = ShelfStore(root: root)
        store.addMemo("첫 메모")
        store.addMemo("둘째 메모")
        store.addMemo("  ")
        XCTAssertEqual(store.memos.map(\.text), ["둘째 메모", "첫 메모"])
        XCTAssertEqual(ShelfStore(root: root).memos.map(\.text), ["둘째 메모", "첫 메모"])
    }

    /// 메모장: 새 메모를 만들어 쓰면 저장되고, 첫 줄이 제목, 빈 메모는 치운다.
    func testMemoEditing() {
        let store = ShelfStore(root: root)
        let id = store.newMemo()
        XCTAssertEqual(store.memos.first?.title, "새 메모")
        store.updateMemo(id, text: "장보기\n우유\n달걀")
        XCTAssertEqual(store.memos.first?.title, "장보기")
        store.saveMemosNow()
        XCTAssertEqual(ShelfStore(root: root).memos.first?.text, "장보기\n우유\n달걀")

        let empty = store.newMemo()
        store.removeEmptyMemos(except: empty)
        XCTAssertEqual(store.memos.count, 2)
        store.removeEmptyMemos()
        XCTAssertEqual(store.memos.map(\.title), ["장보기"])
    }

    /// 파일은 복사본으로 보관되고, 원본을 지워도 남는다. 빼면 복사본도 지운다.
    func testFilesAreCopiedAndRemoved() async throws {
        let source = root.appendingPathComponent("원본.txt")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try "hello".write(to: source, atomically: true, encoding: .utf8)

        // 사용자 설정(이동)과 무관하게 복사로 시험한다.
        let store = ShelfStore(root: root)
        let added = await store.add([source], mode: .copy)
        XCTAssertEqual(added, 1)
        let file = try XCTUnwrap(store.files.first)
        XCTAssertEqual(file.name, "원본.txt")
        try FileManager.default.removeItem(at: source)
        XCTAssertEqual(try String(contentsOf: store.url(of: file), encoding: .utf8), "hello")
        XCTAssertEqual(ShelfStore(root: root).files, [file])

        store.remove(file)
        XCTAssertTrue(store.files.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.url(of: file).path))
    }
}

final class ShelfDragOutTests: XCTestCase {
    /// 복사 설정이면 꺼내도 남고, 이동 설정이면 빠진다(받는 쪽이 옮겼으면 목록만, 복사했으면 휴지통으로).
    func testDragOutAction() {
        XCTAssertEqual(ShelfStore.dragOutAction(mode: .copy, operation: .copy, fileStillThere: true), .keep)
        XCTAssertEqual(ShelfStore.dragOutAction(mode: .copy, operation: .move, fileStillThere: false), .keep)
        XCTAssertEqual(ShelfStore.dragOutAction(mode: .move, operation: [], fileStillThere: true), .keep)
        XCTAssertEqual(ShelfStore.dragOutAction(mode: .move, operation: .move, fileStillThere: false), .forget)
        XCTAssertEqual(ShelfStore.dragOutAction(mode: .move, operation: .copy, fileStillThere: true), .trashLater)
    }
}

@MainActor
final class ShelfRemoveClipTests: XCTestCase {
    /// X 로 복사 기록 한 줄만 지운다.
    func testRemoveClip() {
        let store = ShelfStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("relax-test-\(UUID().uuidString)"))
        store.addClip("a"); store.addClip("b")
        store.removeClip(store.clips[0])
        XCTAssertEqual(store.clips.map(\.title), ["a"])
    }
}
