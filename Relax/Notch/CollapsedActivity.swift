import Foundation

/// 접힌 노치에 한 번에 하나만 보이는 것 (개발 지시문 3-1)
enum CollapsedActivity: Equatable {
    case none
    case music(playing: Bool)
    case slack
    case timerRunning
    case eventSoon
    case timerDone

    /// 글이 많아 아래로 72pt 까지 내려오는 상태
    var isTwoLine: Bool {
        self == .eventSoon || self == .slack
    }
}

/// 접힌 노치 우선순위 판단에 쓰는 입력
struct CollapsedInputs: Equatable {
    var timerDone = false
    var eventSoon = false
    var timerRunning = false
    var slackMessage = false
    /// nil = 재생 중인 음악 없음, false = 일시정지
    var musicPlaying: Bool?
}

/// 우선순위: 타이머 끝 > 일정 10분 전 > 타이머 진행 중 > Slack > 음악 > 없음
enum CollapsedPriority {
    static func resolve(_ inputs: CollapsedInputs) -> CollapsedActivity {
        if inputs.timerDone { return .timerDone }
        if inputs.eventSoon { return .eventSoon }
        if inputs.timerRunning { return .timerRunning }
        if inputs.slackMessage { return .slack }
        if let playing = inputs.musicPlaying { return .music(playing: playing) }
        return .none
    }
}
