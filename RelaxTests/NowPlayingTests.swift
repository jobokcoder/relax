import XCTest
@testable import Relax

final class NowPlayingTests: XCTestCase {
    private func song(playing: Bool, elapsed: TimeInterval, duration: TimeInterval? = 200) -> NowPlaying {
        NowPlaying(bundleID: "com.apple.Music", appName: "음악", title: "곡", artist: "가수", album: "",
                   isPlaying: playing, duration: duration, elapsed: elapsed, elapsedAt: Date(timeIntervalSince1970: 1000))
    }

    func testPositionFlowsOnlyWhilePlaying() {
        let later = Date(timeIntervalSince1970: 1010)
        XCTAssertEqual(song(playing: true, elapsed: 50).position(at: later), 60)
        XCTAssertEqual(song(playing: false, elapsed: 50).position(at: later), 50)
    }

    func testPositionStopsAtDurationAndProgress() {
        let later = Date(timeIntervalSince1970: 2000)
        XCTAssertEqual(song(playing: true, elapsed: 50).position(at: later), 200)
        XCTAssertEqual(song(playing: false, elapsed: 100).progress(at: later), 0.5)
        XCTAssertNil(song(playing: true, elapsed: 10, duration: nil).progress(at: later))
    }

    func testMusicPriorityIsBelowSlackAndTimer() {
        XCTAssertEqual(CollapsedPriority.resolve(CollapsedInputs(timerRunning: true, musicPlaying: true)), .timerRunning)
        XCTAssertEqual(CollapsedPriority.resolve(CollapsedInputs(musicPlaying: false)), .music(playing: false))
    }
}
