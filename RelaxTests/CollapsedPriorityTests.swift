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
        XCTAssertEqual(engine.pinMinutes, 5)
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

        // 왼쪽으로 13pt 끌면 값이 커진다(gain 포함 1분 이상)
        let before = engine.ruler.pos
        engine.drag(to: 87)
        XCTAssertGreaterThan(engine.ruler.pos, before + 1)
    }
}
