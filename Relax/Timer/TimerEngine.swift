import AppKit
import Combine
import QuartzCore

/// 눈금자 화면 상태. 끄는 동안 매 프레임 바뀌므로 타이머 상태와 따로 둔다.
@MainActor
final class RulerState: ObservableObject {
    /// 핀이 가리키는 값(분, 소수). 0 ~ 90
    @Published var pos: Double
    /// 마우스만 올려 둔 위치(돋보기 초점). 없으면 핀이 초점.
    @Published var hoverX: CGFloat?
    @Published var isDragging = false
    /// 눈금을 지날 때마다 1씩 늘어난다(핀 위 알약 튐 신호).
    @Published var kickCount = 0

    init(pos: Double) { self.pos = pos }
}

/// 타이머 상태와 눈금자 물리(끌기 · 관성 · 스냅 · 휠). 수치는 캔버스 Timer.dc.html 을 그대로 옮겼다.
@MainActor
final class TimerEngine: ObservableObject {
    static let minMinutes = 1.0
    static let maxMinutes = 90.0
    /// 눈금 간격(pt). 1분에 하나.
    static let spacing = 13.0
    static let minutesKey = "timerMinutes"

    @Published private(set) var isEditing = false
    @Published private(set) var isRunning = false
    @Published private(set) var total: Int
    @Published private(set) var remain: Int
    /// 타이머가 끝나고 아직 누르지 않음 → 접힌 노치 "끝" 이름표
    @Published private(set) var doneAlert = false

    let ruler: RulerState
    private let feedback = TickFeedback()

    init() {
        let saved = UserDefaults.standard.integer(forKey: Self.minutesKey)
        let minutes = (1...90).contains(saved) ? saved : 25
        total = minutes * 60
        remain = minutes * 60
        ruler = RulerState(pos: Double(minutes))
    }

    // MARK: 화면에 보일 값

    var isDone: Bool { !isEditing && remain <= 0 }

    var statusTag: String {
        if isEditing { return "고르는 중" }
        if isDone { return "끝" }
        return isRunning ? "집중 중" : "준비"
    }

    /// 핀 위 알약 숫자(분)
    var pinMinutes: Int {
        isEditing ? Int(ruler.pos.rounded()) : max(0, Int((Double(remain) / 60).rounded(.up)))
    }

    /// 큰 남은 시간(초)
    var displaySeconds: Int {
        isEditing ? Int(ruler.pos.rounded()) * 60 : remain
    }

    /// 접힌 노치 눈금 12개 중 켜진 수
    var collapsedTicksOn: Int {
        guard total > 0 else { return 0 }
        return Int((Double(remain) / Double(total) * 12).rounded())
    }

    // MARK: 버튼

    /// 가운데 원 버튼: 진행 중이면 정지, 멈춘 상태면 시작
    func toggle() {
        if isDone { restartSameTime(); return }
        if isEditing {
            commit(minutes: Int(ruler.pos.rounded()), start: true)
            return
        }
        setRunning(!isRunning)
    }

    /// 빠른 시작: 눈금자가 그 값까지 굴러간 뒤 바로 시작
    func quickStart(minutes: Int) {
        edit()
        springTo(Double(minutes), start: true)
    }

    /// ←→ 키로 1분씩
    func step(_ delta: Int) {
        edit()
        springTo(ruler.pos.rounded() + Double(delta))
    }

    // 끝 화면 버튼
    func restartSameTime() {
        doneAlert = false
        remain = total
        ruler.pos = Double(total) / 60
        setRunning(true)
    }

    func addFiveMinutes() {
        doneAlert = false
        total = 5 * 60
        remain = 5 * 60
        ruler.pos = 5
        setRunning(true)
    }

    func dismissDone() {
        doneAlert = false
        remain = total
        ruler.pos = Double(total) / 60
        setRunning(false)
    }

    /// 접힌 노치의 "끝"을 눌렀을 때
    func acknowledgeDone() {
        doneAlert = false
    }

    // MARK: 눈금자 입력

    func hover(at x: CGFloat?) {
        if ruler.hoverX != x { ruler.hoverX = x }
    }

    private var lastX: CGFloat = 0
    private var lastTime: CFTimeInterval = 0
    private var velocity: Double = 0

    func beginDrag(at x: CGFloat) {
        stopPhysics()
        edit()
        ruler.isDragging = true
        lastX = x
        lastTime = CACurrentMediaTime()
        velocity = 0
    }

    /// 손가락이 움직인 만큼 값이 바뀐다: 변화 = −dx·gain/13, gain = 1 + min(2, |dx|/14)
    func drag(to x: CGFloat) {
        guard ruler.isDragging else { return }
        let now = CACurrentMediaTime()
        let dx = Double(x - lastX)
        let dtMs = max(1, (now - lastTime) * 1000)
        let gain = 1 + min(2, abs(dx) / 14)
        let d = -dx * gain / Self.spacing
        var p = ruler.pos + d
        // 양 끝은 고무줄처럼 버틴다(0.3배만 반영)
        if p < Self.minMinutes || p > Self.maxMinutes { p = ruler.pos + d * 0.3 }
        setPos(p)
        // 속도를 부드럽게 추적: v = 0.6·현재 + 0.4·이전 (단위: 16ms 한 프레임당 분)
        velocity = 0.6 * (d / dtMs * 16) + 0.4 * velocity
        lastX = x
        lastTime = now
    }

    func endDrag() {
        guard ruler.isDragging else { return }
        ruler.isDragging = false
        if (CACurrentMediaTime() - lastTime) * 1000 > 80 { velocity = 0 }
        fling()
    }

    private var wheelSnap: DispatchWorkItem?

    /// 트랙패드 두 손가락 스크롤 / 마우스 휠. 트랙패드 이벤트에는 OS 관성이 이미 들어 있다.
    func scroll(deltaX: CGFloat, deltaY: CGFloat, precise: Bool) {
        let raw = Double(abs(deltaX) > abs(deltaY) ? deltaX : deltaY)
        guard raw != 0 else { return }
        stopPhysics()
        edit()
        // 브라우저 wheel delta 와 같은 방향이 되도록 부호를 뒤집는다.
        let d = -raw
        if !precise {
            // 마우스 휠 한 칸 = 1분
            springTo(ruler.pos.rounded() + (d > 0 ? 1 : -1))
            return
        }
        let gain = 1 + min(2, abs(d) / 30)
        setPos(clamp(ruler.pos + d * gain / Self.spacing / 2))
        wheelSnap?.cancel()
        let snap = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.springTo(self.ruler.pos.rounded())
        }
        wheelSnap = snap
        // 이벤트가 0.13초 끊기면 가장 가까운 분으로 스냅
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.13, execute: snap)
    }

    #if DEBUG
    /// 화면 확인용: 몇 초짜리 타이머를 바로 시작한다.
    func debugStart(seconds: Int) {
        stopPhysics()
        isEditing = false
        doneAlert = false
        total = seconds
        remain = seconds
        ruler.pos = Double(seconds) / 60
        setRunning(true)
    }
    #endif

    // MARK: 상태 전환

    /// 눈금자를 만지면: 진행 중이었으면 일시정지하고 새 값을 고르는 상태로
    private func edit() {
        doneAlert = false
        guard !isEditing else { return }
        isEditing = true
        setRunning(false)
    }

    private func commit(minutes: Int, start: Bool) {
        stopPhysics()
        let m = Int(clamp(Double(minutes)))
        ruler.pos = Double(m)
        isEditing = false
        total = m * 60
        remain = m * 60
        UserDefaults.standard.set(m, forKey: Self.minutesKey)
        setRunning(start)
    }

    private func setPos(_ p: Double) {
        if p.rounded(.down) != ruler.pos.rounded(.down) {
            ruler.kickCount &+= 1
            feedback.tick()
        }
        ruler.pos = p
    }

    private func clamp(_ m: Double) -> Double {
        min(Self.maxMinutes, max(Self.minMinutes, m))
    }

    // MARK: 1초 시계

    private var endDate: Date?
    private var clock: Timer?

    private func setRunning(_ on: Bool) {
        isRunning = on
        clock?.invalidate()
        clock = nil
        guard on, remain > 0 else {
            endDate = nil
            if on { isRunning = false }
            return
        }
        endDate = Date().addingTimeInterval(Double(remain))
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.clockTick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        clock = timer
    }

    private func clockTick() {
        guard isRunning, !isEditing, let endDate else { return }
        let r = max(0, Int(endDate.timeIntervalSinceNow.rounded(.up)))
        if r != remain {
            remain = r
            // 진행 중에는 남은 시간에 맞춰 눈금자가 천천히 흘러간다.
            ruler.pos = Double(r) / 60
        }
        if r == 0 { finish() }
    }

    private func finish() {
        setRunning(false)
        doneAlert = true
        (NSSound(named: "Glass") ?? NSSound(named: "Ping"))?.play()
    }

    // MARK: 물리 (60fps 고정 간격으로 계산 — 캔버스 requestAnimationFrame 과 같은 손맛)

    private enum Physics {
        case idle
        case spring(target: Double, start: Bool, v: Double)
        case fling(v: Double)
    }

    private var physics: Physics = .idle
    private var frameTimer: Timer?
    private var lastFrame: CFTimeInterval = 0
    private var accumulator: Double = 0
    private let frameStep = 1.0 / 60.0

    /// 가장 가까운 분으로 스프링 스냅: v = v·0.7 + 거리·0.15
    private func springTo(_ target: Double, start: Bool = false) {
        physics = .spring(target: clamp(target), start: start, v: 0)
        startFrames()
    }

    /// 놓은 뒤 관성: 처음 속도에 1 + min(2.5, |v|·0.35)를 곱해 가속, 매 프레임 0.955씩 감속
    private func fling() {
        let v = velocity * (1 + min(2.5, abs(velocity) * 0.35))
        physics = .fling(v: v)
        startFrames()
    }

    private func stopPhysics() {
        wheelSnap?.cancel()
        wheelSnap = nil
        physics = .idle
        frameTimer?.invalidate()
        frameTimer = nil
    }

    private func startFrames() {
        guard frameTimer == nil else { return }
        lastFrame = CACurrentMediaTime()
        accumulator = 0
        let timer = Timer(timeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.frame() }
        }
        RunLoop.main.add(timer, forMode: .common)
        frameTimer = timer
    }

    private func frame() {
        let now = CACurrentMediaTime()
        accumulator += min(0.1, now - lastFrame)
        lastFrame = now
        while accumulator >= frameStep {
            accumulator -= frameStep
            stepPhysics()
            if case .idle = physics {
                frameTimer?.invalidate()
                frameTimer = nil
                return
            }
        }
    }

    private func stepPhysics() {
        switch physics {
        case .idle:
            return
        case let .spring(target, start, v0):
            let d = target - ruler.pos
            let v = v0 * 0.7 + d * 0.15
            if abs(d) < 0.004 && abs(v) < 0.004 {
                physics = .idle
                commit(minutes: Int(target), start: start)
                return
            }
            physics = .spring(target: target, start: start, v: v)
            setPos(ruler.pos + v)
        case let .fling(v0):
            var v = v0
            var p = ruler.pos + v
            v *= 0.955
            // 양 끝: 관성 중에는 속도를 반으로
            if p < Self.minMinutes || p > Self.maxMinutes {
                v *= 0.5
                p = ruler.pos + (p - ruler.pos) * 0.4
            }
            if abs(v) < 0.05 {
                setPos(p)
                springTo(p.rounded())
                return
            }
            physics = .fling(v: v)
            setPos(p)
        }
    }
}
