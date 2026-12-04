import AppKit
import Combine
import QuartzCore

/// 눈금자 화면 상태. 끄는 동안 매 프레임 바뀌므로 타이머 상태와 따로 둔다.
@MainActor
final class RulerState: ObservableObject {
    /// 핀이 가리키는 값(분, 소수). 1 ~ 90 밖으로 나가지 않는다.
    @Published var pos: Double
    /// 마우스만 올려 둔 위치(돋보기 초점). 없으면 핀이 초점.
    @Published var hoverX: CGFloat?
    @Published var isDragging = false
    /// 눈금을 지날 때마다 1씩 늘어난다(핀 위 알약 튐 신호).
    @Published var kickCount = 0

    init(pos: Double) { self.pos = pos }
}

/// 타이머 상태와 눈금자 물리(끌기 · 관성 · 스냅 · 휠). 수치는 캔버스 Timer.dc.html 을 따른다.
///
/// 캔버스와 다른 점(사용자 요청):
/// - 양 끝(1분 · 90분)은 고무줄 대신 진동과 함께 턱 멈춘다. 값이 범위 밖으로 나가지 않는다.
/// - 천천히 맞추고 놓으면 초 단위로 남고, 휙 던지면 분 단위로 스냅한다.
@MainActor
final class TimerEngine: ObservableObject {
    static let minMinutes = 1.0
    static let maxMinutes = 90.0
    /// 눈금 간격(pt). 1분에 하나.
    static let spacing = 13.0
    static let secondsKey = "timerSeconds"
    /// 놓을 때 이보다 빠르면(분/프레임) 관성으로 굴러가 분 단위로 스냅한다.
    static let flingThreshold = 0.12

    @Published private(set) var isEditing = false
    @Published private(set) var isRunning = false
    /// 고른 시간(초)
    @Published private(set) var total: Int
    /// 남은 시간(초)
    @Published private(set) var remain: Int
    /// 타이머가 끝나고 아직 누르지 않음 → 접힌 노치 "끝" 이름표
    @Published private(set) var doneAlert = false

    let ruler: RulerState
    private let feedback = TickFeedback()

    init() {
        let saved = UserDefaults.standard.integer(forKey: Self.secondsKey)
        let seconds = (60...5400).contains(saved) ? saved : 25 * 60
        total = seconds
        remain = seconds
        ruler = RulerState(pos: Double(seconds) / 60)
    }

    // MARK: 화면에 보일 값

    var isDone: Bool { !isEditing && remain <= 0 }

    var statusTag: String {
        if isEditing { return "고르는 중" }
        if isDone { return "끝" }
        return isRunning ? "집중 중" : "준비"
    }

    /// 핀 위 알약이 가리키는 초
    var pinSeconds: Int {
        if isEditing { return Self.seconds(atMinutes: ruler.pos) }
        // 진행 중에는 분 단위(올림)로만 보여 준다.
        if isRunning { return max(0, Int((Double(remain) / 60).rounded(.up))) * 60 }
        return max(0, remain)
    }

    /// 핀 위 알약 글자: "18분" 또는 "2분 30초"
    var pinLabel: String { Self.label(seconds: pinSeconds) }

    /// 큰 남은 시간(초)
    var displaySeconds: Int {
        isEditing ? Self.seconds(atMinutes: ruler.pos) : remain
    }

    /// 접힌 노치 눈금 12개 중 켜진 수
    var collapsedTicksOn: Int {
        guard total > 0 else { return 0 }
        return Int((Double(remain) / Double(total) * 12).rounded())
    }

    static func label(seconds: Int) -> String {
        let m = seconds / 60, s = seconds % 60
        return s == 0 ? "\(m)분" : "\(m)분 \(s)초"
    }

    static func seconds(atMinutes minutes: Double) -> Int {
        Int((minutes * 60).rounded())
    }

    // MARK: 버튼

    /// 가운데 원 버튼: 진행 중이면 정지, 멈춘 상태면 시작
    func toggle() {
        if isDone { restartSameTime(); return }
        if isEditing {
            commit(seconds: Self.seconds(atMinutes: ruler.pos), start: true)
            return
        }
        setRunning(!isRunning)
    }

    /// 빠른 시작: 눈금자가 그 값까지 굴러간 뒤 바로 시작
    func quickStart(minutes: Int) {
        edit()
        springTo(Double(minutes), start: true)
    }

    /// ←→ 키로 1분씩(초가 있으면 먼저 가까운 분으로)
    func step(minutes delta: Int) {
        edit()
        let current = ruler.pos
        let target = delta > 0 ? (current + 0.001).rounded(.down) + 1 : (current - 0.001).rounded(.up) - 1
        springTo(target)
    }

    /// ⌥←→ 키로 1초씩
    func step(seconds delta: Int) {
        edit()
        let current = Self.seconds(atMinutes: ruler.pos)
        springTo(Double(current + delta) / 60)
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
        setPos(ruler.pos + d)
        // 속도를 부드럽게 추적: v = 0.6·현재 + 0.4·이전 (단위: 16ms 한 프레임당 분)
        velocity = 0.6 * (d / dtMs * 16) + 0.4 * velocity
        lastX = x
        lastTime = now
    }

    func endDrag() {
        guard ruler.isDragging else { return }
        ruler.isDragging = false
        if (CACurrentMediaTime() - lastTime) * 1000 > 80 { velocity = 0 }
        if abs(velocity) < Self.flingThreshold {
            // 천천히 맞추고 놓음 → 초 단위로 그 자리에
            snapToSecond()
        } else {
            fling()
        }
    }

    private var wheelSnap: DispatchWorkItem?
    /// 이번 스크롤 제스처에 OS 관성(손가락을 튕김)이 있었는지
    private var scrollHadMomentum = false

    /// 트랙패드 두 손가락 스크롤 / 마우스 휠. 트랙패드 이벤트에는 OS 관성이 이미 들어 있다.
    func scroll(deltaX: CGFloat, deltaY: CGFloat, precise: Bool, phase: NSEvent.Phase = [], momentumPhase: NSEvent.Phase = []) {
        if phase.contains(.began) { scrollHadMomentum = false }
        if !momentumPhase.isEmpty { scrollHadMomentum = true }
        let raw = Double(abs(deltaX) > abs(deltaY) ? deltaX : deltaY)
        guard raw != 0 else { return }
        stopPhysics()
        edit()
        // 브라우저 wheel delta 와 같은 방향이 되도록 부호를 뒤집는다.
        let d = -raw
        if !precise {
            // 마우스 휠 한 칸 = 1분
            step(minutes: d > 0 ? 1 : -1)
            return
        }
        let gain = 1 + min(2, abs(d) / 30)
        setPos(ruler.pos + d * gain / Self.spacing / 2)
        wheelSnap?.cancel()
        let snap = DispatchWorkItem { [weak self] in
            guard let self else { return }
            // 튕겨서 굴렸으면 분 단위, 손가락으로 천천히 맞췄으면 초 단위
            if self.scrollHadMomentum {
                self.springTo(self.ruler.pos.rounded())
            } else {
                self.snapToSecond()
            }
        }
        wheelSnap = snap
        // 이벤트가 0.13초 끊기면 스냅
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.13, execute: snap)
    }

    // MARK: 상태 전환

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

    /// 눈금자를 만지면: 진행 중이었으면 일시정지하고 새 값을 고르는 상태로
    private func edit() {
        doneAlert = false
        guard !isEditing else { return }
        isEditing = true
        setRunning(false)
    }

    private func commit(seconds: Int, start: Bool) {
        stopPhysics()
        let s = min(Int(Self.maxMinutes) * 60, max(Int(Self.minMinutes) * 60, seconds))
        ruler.pos = Double(s) / 60
        isEditing = false
        total = s
        remain = s
        UserDefaults.standard.set(s, forKey: Self.secondsKey)
        setRunning(start)
    }

    private func snapToSecond() {
        springTo(Double(Self.seconds(atMinutes: ruler.pos)) / 60)
    }

    /// 값을 옮긴다. 범위(1~90분) 밖으로는 나가지 않고, 끝에 닿으면 진동으로 턱.
    @discardableResult
    private func setPos(_ proposed: Double) -> Bool {
        let p = clamp(proposed)
        let hitEdge = p != proposed
        if hitEdge {
            if !isAtEdge { feedback.edge() }
            isAtEdge = true
        } else if p > Self.minMinutes && p < Self.maxMinutes {
            isAtEdge = false
        }
        if p.rounded(.down) != ruler.pos.rounded(.down) {
            ruler.kickCount &+= 1
            feedback.tick()
        }
        ruler.pos = p
        return hitEdge
    }

    private var isAtEdge = false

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

    /// 스프링 스냅: v = v·0.7 + 거리·0.15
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
                commit(seconds: Self.seconds(atMinutes: target), start: start)
                return
            }
            physics = .spring(target: target, start: start, v: v)
            setPos(ruler.pos + v)
        case let .fling(v0):
            // 양 끝에 닿으면 미끄러지지 않고 그 눈금에서 턱 멈춘다.
            if setPos(ruler.pos + v0) {
                physics = .idle
                commit(seconds: Self.seconds(atMinutes: ruler.pos), start: false)
                return
            }
            let v = v0 * 0.955
            if abs(v) < 0.05 {
                springTo(ruler.pos.rounded())
                return
            }
            physics = .fling(v: v)
        }
    }
}
