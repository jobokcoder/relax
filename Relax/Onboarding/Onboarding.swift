import Foundation

/// 처음 설정 마법사의 단계 (시안 Setup.dc.html).
enum OnboardingStep: Int, CaseIterable, Identifiable {
    case hello, calendar, location, notices, login, done

    var id: Int { rawValue }
}

/// 처음 설정을 마쳤는지(닫았는지) 기억한다.
enum Onboarding {
    static let doneKey = "onboarding.done"

    static var isDone: Bool { UserDefaults.standard.bool(forKey: doneKey) }

    static func markDone() {
        UserDefaults.standard.set(true, forKey: doneKey)
    }

    /// 앱을 켤 때 마법사를 띄울지. 테스트 실행 · 화면 확인용 그림 저장 중에는 띄우지 않는다.
    static var shouldShowOnLaunch: Bool {
        if isDone { return false }
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return false }
        #if DEBUG
        if UserDefaults.standard.string(forKey: "RelaxDebugSnapshot") != nil { return false }
        #endif
        return true
    }
}

/// 마법사 한 번의 진행 상태. 화면이 다시 배치돼도 같은 단계에서 이어 가도록 NotchManager 가 들고 있다.
@MainActor
final class OnboardingFlow: ObservableObject {
    @Published private(set) var step: OnboardingStep
    /// '시스템 설정 열기'를 누르고 전체 디스크 접근 허용을 기다리는 중
    @Published var waitingForDiskAccess = false
    /// 로그인 시 실행 스위치(다음을 누를 때 적용). 기본은 켬.
    @Published var launchAtLogin = true

    init(step: OnboardingStep = .hello) {
        self.step = step
    }

    var isLast: Bool { step == .done }

    func next() {
        guard let following = OnboardingStep(rawValue: step.rawValue + 1) else { return }
        if step == .login, launchAtLogin != LoginItem.isEnabled {
            LoginItem.set(launchAtLogin)
        }
        waitingForDiskAccess = false
        step = following
    }
}
