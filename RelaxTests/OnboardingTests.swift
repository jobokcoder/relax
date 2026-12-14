import XCTest
@testable import Relax

/// 처음 설정 마법사: 단계 순서 · 마지막에서 멈춤 · 기다림 표시 초기화
@MainActor
final class OnboardingTests: XCTestCase {
    func testStepsAdvanceInOrderAndStopAtDone() {
        let flow = OnboardingFlow()
        // 로그인 항목을 실제로 바꾸지 않게 지금 상태와 맞춘다.
        flow.launchAtLogin = LoginItem.isEnabled
        var seen = [flow.step]
        for _ in 0..<10 {
            flow.next()
            if seen.last != flow.step { seen.append(flow.step) }
        }
        XCTAssertEqual(seen, OnboardingStep.allCases)
        XCTAssertTrue(flow.isLast)
    }

    func testWaitingForDiskAccessResetsOnNext() {
        let flow = OnboardingFlow(step: .notices)
        flow.waitingForDiskAccess = true
        flow.next()
        XCTAssertEqual(flow.step, .login)
        XCTAssertFalse(flow.waitingForDiskAccess)
    }

    func testNotShownWhileTesting() {
        XCTAssertFalse(Onboarding.shouldShowOnLaunch)
    }
}
