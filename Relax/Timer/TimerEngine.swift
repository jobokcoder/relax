import AppKit
import Combine
import QuartzCore

/// 눈금자 화면 상태. 끄는 동안 매 프레임 바뀌므로 타이머 상태와 따로 둔다.
@MainActor
final class RulerState: ObservableObject {
    /// 핀이 가리키는 값(분, 소수). 1초 ~ 30분 밖으로 나가지 않는다.
    @Published var pos: Double
    @Published var isDragging = false
    /// 끌기 · 관성 · 스냅 · 스크롤로 값이 움직이는 중
    @Published var isMoving = false
    /// 천천히 맞추는 정밀 모드(알약에 초까지 보여 줌)
    @Published var isFine = false

    init(pos: Double) { self.pos = pos }
}

/// 타이머 상태와 눈금자 물리(끌기 · 관성 · 스냅 · 휠). 수치는 캔버스 Timer.dc.html 을 따른다.
///
/// 캔버스와 다른 점(사용자 요청):
/// - 범위는 1초 ~ 30분(사용자 요청, 지시문은 90분). 양 끝은 고무줄 대신 진동과 함께 턱 멈추고, 값이 범위 밖으로 나가지 않는다.
/// - 마우스를 따라 눈금이 커지는 돋보기 효과는 뺐다(눈금 높이 고정).
/// - 천천히 맞추고 놓으면 초 단위로 남고, 휙 던지면 분 단위로 스냅한다.
/// - 관성은 처음 속도를 낮추고 마찰을 줄여 더 오래 미끄러진다.
///   미끄러지는 중에 같은 방향으로 다시 던지면 속도가 더해져 점점 빨라진다.
@MainActor
final class TimerEngine: ObservableObject {
    /// 최소 1초
    static let minSeconds = 1
    static let maxSeconds = 30 * 60
    static let minMinutes = Double(minSeconds) / 60
    static let maxMinutes = Double(maxSeconds) / 60
    /// 눈금 간격(pt). 1분에 하나. 캔버스는 13, 30분 범위를 길게 늘어뜨리고 차분하게 움직이도록 40(사용자 요청).
    static let spacing = 40.0
    static let secondsKey = "timerSeconds"
    /// 놓을 때 손가락 속도가 이보다 빠르면(분/프레임, 1분=40pt) 관성으로 굴러가 분 단위로 스냅한다.
    /// 0.033 ≈ 초당 80pt
    static let flingThreshold = 0.033

    // 끌기 감도 (손가락 속도 pt/초 → 배율)
    /// 이보다 천천히 끌면 정밀 모드(1pt ≈ 0.9초)
    static let fineSpeed = 60.0
    static let fineGain = 0.6
    /// 이 속도에서 배율 1(1pt ≈ 1.5초, 200pt ≈ 5분)
    static let normalSpeed = 250.0
    /// 빠르게 끌 때 최대 배율(거의 가속하지 않음 — 차분하게)
    static let maxDragGain = 1.2

    // 관성(미끄러짐) 조절값 — 관성은 끌기 배율과 상관없이 손가락의 실제 속도로만 계산한다.
    /// 놓을 때 손가락 속도에 곱하는 배율
    static let flingScale = 0.75
    /// 매 프레임 남는 속도 비율(캔버스 0.955). 클수록 오래 미끄러진다.
    static let flingFriction = 0.975
    /// 이보다 느려지면 가장 가까운 분으로 스냅
    static let flingStopSpeed = 0.015
    /// 관성 최고 속도(분/프레임). 연달아 던져도 이 이상은 안 빨라진다.
    static let flingMaxSpeed = 0.6
    /// 이 시간 안에 같은 방향으로 다시 던지면 남은 속도를 더한다(초)
    static let flingCarryWindow = 0.6
    /// 트랙패드로 튕겼을 때 OS 가 이어 보내는 관성 스크롤에 곱하는 배율
    static let scrollMomentumScale = 0.6
    /// 자석 스냅: 끄는 중 정각 분 근처(보통 ±7초, 천천히 끌 때 ±3초)에 들어오면 그 분에 "뚝" 붙는다.
    static let magnetRadius = 0.12
    static let fineMagnetRadius = 0.05

    /// 반경 안이면 정각 분, 밖이면 손가락 그대로. 경계에서 툭 넘어가고 툭 떨어진다.
    static func magnet(_ raw: Double, radius: Double) -> Double {
        let minute = raw.rounded()
        guard minute >= 1, abs(raw - minute) < radius else { return raw }
        return minute
    }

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
        let seconds = (Self.minSeconds...Self.maxSeconds).contains(saved) ? saved : 25 * 60
        total = seconds
        remain = seconds
        ruler = RulerState(pos: Double(seconds) / 60)
    }

    // MARK: 화면에 보일 값

    var isDone: Bool { !isEditing && remain <= 0 }

    var statusTag: String {
        if isEditing { return L("고르는 중") }
        if isDone { return L("끝") }
        return isRunning ? L("집중 중") : L("준비")
    }

    /// 핀 위 알약이 가리키는 초
    var pinSeconds: Int {
        if isEditing {
            // 빠르게 움직이는 동안은 분만 보여 준다(글자 폭이 매 프레임 바뀌어 떨리지 않게).
            // 천천히 맞추는 정밀 모드와 1분 아래에서는 초까지 보여 준다.
            if ruler.isMoving && !ruler.isFine && ruler.pos >= 1 { return Int(ruler.pos.rounded()) * 60 }
            return Self.seconds(atMinutes: ruler.pos)
        }
        // 진행 중에는 분 단위(올림)로만 보여 준다. 1분 아래는 초로.
        if isRunning && remain >= 60 { return Int((Double(remain) / 60).rounded(.up)) * 60 }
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
        if m == 0 { return L("\(s)초") }
        return s == 0 ? L("\(m)분") : L("\(m)분 \(s)초")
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

    private var lastX: CGFloat = 0
    private var lastTime: CFTimeInterval = 0
    private var velocity: Double = 0
    /// 부드럽게 만든 손가락 속도(pt/초)
    private var dragSpeed: Double = 0

    /// 미끄러지던 속도(다시 던지면 더해짐)
    private var carryVelocity: Double = 0
    private var carryTime: CFTimeInterval = 0

    func beginDrag(at x: CGFloat, time: CFTimeInterval = CACurrentMediaTime()) {
        if case let .fling(v) = physics {
            carryVelocity = v
            carryTime = time
        } else {
            carryVelocity = 0
        }
        stopPhysics()
        edit()
        ruler.isDragging = true
        ruler.isMoving = true
        lastX = x
        lastTime = time
        velocity = 0
        dragSpeed = 0
        ruler.isFine = false
        targetAtEdge = ruler.pos <= Self.minMinutes || ruler.pos >= Self.maxMinutes
        rawDragTarget = ruler.pos
        snappedMinute = ruler.pos == ruler.pos.rounded() ? ruler.pos : nil
    }

    /// 끌기 배율: 천천히 끌면 0.6(정밀), 보통 1, 빠르면 최대 1.2
    static func dragGain(speed: Double) -> Double {
        if speed <= fineSpeed { return fineGain }
        if speed <= normalSpeed {
            return fineGain + (1 - fineGain) * (speed - fineSpeed) / (normalSpeed - fineSpeed)
        }
        return min(maxDragGain, 1 + (speed - normalSpeed) / 500)
    }

    /// 손가락이 움직인 만큼 값이 바뀐다: 변화 = −dx·배율/40. 눈금자는 그 자리를 짧게 따라온다.
    func drag(to x: CGFloat, time: CFTimeInterval = CACurrentMediaTime()) {
        guard ruler.isDragging else { return }
        let dx = Double(x - lastX)
        let dt = max(0.001, time - lastTime)
        // 속도는 천천히 따라가게(들쭉날쭉한 배율 변화 방지)
        dragSpeed = 0.3 * (abs(dx) / dt) + 0.7 * dragSpeed
        // 정밀 모드 표시(알약에 초까지). 들락날락하지 않게 두 경계를 둔다.
        if dragSpeed < Self.fineSpeed * 2 {
            if !ruler.isFine { ruler.isFine = true }
        } else if dragSpeed > Self.normalSpeed, ruler.isFine {
            ruler.isFine = false
        }
        let d = -dx * Self.dragGain(speed: dragSpeed) / Self.spacing
        moveDragTarget(by: d)
        // 관성용 속도는 배율 없이 손가락 속도로만: v = 0.6·현재 + 0.4·이전 (분/16ms)
        let fingerV = -dx / Self.spacing / (dt * 1000) * 16
        velocity = 0.6 * fingerV + 0.4 * velocity
        lastX = x
        lastTime = time
    }

    func endDrag(time: CFTimeInterval = CACurrentMediaTime()) {
        guard ruler.isDragging else { return }
        ruler.isDragging = false
        ruler.isFine = false
        if (time - lastTime) * 1000 > 80 { velocity = 0 }
        if abs(velocity) < Self.flingThreshold {
            // 천천히 맞추고 놓음 → 손가락이 가리키던 초로 부드럽게
            springTo(Double(Self.seconds(atMinutes: targetPosition)) / 60)
        } else {
            fling()
        }
    }

    private var wheelSnap: DispatchWorkItem?
    /// 이번 스크롤 제스처에 OS 관성(손가락을 튕김)이 있었는지
    private var scrollHadMomentum = false
    /// 같은 방향으로 연달아 민 횟수(0~3). 많을수록 빨라진다.
    private var scrollStreak = 0
    private var scrollNewGesture = true
    private var lastScrollDirection: Double = 0
    private var lastScrollTime: CFTimeInterval = 0

    /// 트랙패드 두 손가락 스크롤 / 마우스 휠. 트랙패드 이벤트에는 OS 관성이 이미 들어 있다.
    func scroll(deltaX: CGFloat, deltaY: CGFloat, precise: Bool, phase: NSEvent.Phase = [], momentumPhase: NSEvent.Phase = []) {
        if phase.contains(.began) {
            scrollHadMomentum = false
            scrollNewGesture = true
        }
        if !momentumPhase.isEmpty { scrollHadMomentum = true }
        let raw = Double(abs(deltaX) > abs(deltaY) ? deltaX : deltaY)
        guard raw != 0 else { return }
        stopPhysics()
        edit()
        ruler.isMoving = true
        // 브라우저 wheel delta 와 같은 방향이 되도록 부호를 뒤집는다.
        let d = -raw
        if !precise {
            // 마우스 휠 한 칸 = 1분
            step(minutes: d > 0 ? 1 : -1)
            return
        }
        // 같은 방향으로 연달아 밀면(0.6초 안) 점점 빨라진다.
        let now = CACurrentMediaTime()
        let direction: Double = d > 0 ? 1 : -1
        if scrollNewGesture {
            let continues = direction == lastScrollDirection && now - lastScrollTime < Self.flingCarryWindow
            scrollStreak = continues ? min(3, scrollStreak + 1) : 0
            scrollNewGesture = false
        }
        lastScrollDirection = direction
        lastScrollTime = now
        let streakBoost = 1 + 0.2 * Double(scrollStreak)
        let delta: Double
        if !momentumPhase.isEmpty {
            // 튕긴 뒤 OS 가 이어 보내는 관성: 느리게
            delta = d * Self.scrollMomentumScale * streakBoost
        } else {
            // 손가락으로 미는 중: 천천히 밀면 정밀, 빠르면 보통
            let size = abs(d)
            let gain = size <= 2 ? 0.8 : size <= 8 ? 0.8 + 0.2 * (size - 2) / 6 : 1 + min(0.2, (size - 8) / 60)
            ruler.isFine = size <= 3
            delta = d * gain * streakBoost
        }
        setPos(ruler.pos + delta / Self.spacing / 2)
        wheelSnap?.cancel()
        let snap = DispatchWorkItem { [weak self] in
            guard let self else { return }
            // 튕겨서 굴렸으면 분 단위, 손가락으로 천천히 맞췄으면 초 단위
            if self.scrollHadMomentum {
                self.springTo(self.nearestWholeMinute())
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
        let s = min(Self.maxSeconds, max(Self.minSeconds, seconds))
        ruler.pos = Double(s) / 60
        isEditing = false
        ruler.isMoving = false
        ruler.isFine = false
        total = s
        remain = s
        UserDefaults.standard.set(s, forKey: Self.secondsKey)
        setRunning(start)
    }

    /// 던져서 멈출 때의 분 스냅. 0분이 되지 않게 최소 1분.
    private func nearestWholeMinute() -> Double {
        max(1, ruler.pos.rounded())
    }

    private func snapToSecond() {
        springTo(Double(Self.seconds(atMinutes: ruler.pos)) / 60)
    }

    /// 값을 옮긴다. 범위(1초~30분) 밖으로는 나가지 않고, 끝에 닿으면 진동으로 턱.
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
            feedback.tick()
        }
        ruler.pos = p
        return hitEdge
    }

    private var isAtEdge = false
    private var targetAtEdge = false

    /// 끄는 동안 눈금자가 가야 할 자리. 화면의 눈금자는 이 자리를 짧게(0.1초 남짓) 따라온다.
    var targetPosition: Double {
        if case let .follow(target) = physics { return target }
        return ruler.pos
    }

    /// 끄는 중 손가락이 가리키는 값(자석 적용 전)
    private var rawDragTarget: Double = 0
    /// 지금 붙어 있는 정각 분
    private var snappedMinute: Double?

    private func moveDragTarget(by d: Double) {
        let proposed = rawDragTarget + d
        rawDragTarget = clamp(proposed)
        let target = clamp(Self.magnet(rawDragTarget, radius: ruler.isFine ? Self.fineMagnetRadius : Self.magnetRadius))
        if rawDragTarget != proposed {
            if !targetAtEdge { feedback.edge() }
            targetAtEdge = true
        } else if target > Self.minMinutes && target < Self.maxMinutes {
            targetAtEdge = false
        }
        isAtEdge = targetAtEdge
        // 정각 분에 새로 붙는 순간 한 번 "뚝"
        let snapped: Double? = target == target.rounded() && target >= 1 ? target : nil
        if let snapped, snapped != snappedMinute { feedback.snap() }
        snappedMinute = snapped
        physics = .follow(target: target)
        startFrames()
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
        timer.tolerance = 0.05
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
        /// 끄는 중: 매 프레임 남은 거리의 25%씩 다가간다(0.1초 남짓이면 거의 도착).
        case follow(target: Double)
    }

    private var physics: Physics = .idle
    private var frameTimer: FrameTicker?
    private var lastFrame: CFTimeInterval = 0
    private var accumulator: Double = 0
    private let frameStep = 1.0 / 60.0

    /// 스프링 스냅: v = v·0.7 + 거리·0.15
    private func springTo(_ target: Double, start: Bool = false) {
        ruler.isMoving = true
        physics = .spring(target: clamp(target), start: start, v: 0)
        startFrames()
    }

    /// 놓은 뒤 관성. 미끄러지던 중 같은 방향으로 다시 던졌으면 남은 속도를 더한다.
    private func fling() {
        var v = velocity * Self.flingScale
        let sameDirection = carryVelocity != 0 && (carryVelocity > 0) == (v > 0)
        if sameDirection && CACurrentMediaTime() - carryTime < Self.flingCarryWindow {
            v += carryVelocity
        }
        carryVelocity = 0
        v = max(-Self.flingMaxSpeed, min(Self.flingMaxSpeed, v))
        ruler.isMoving = true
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
        frameTimer = FrameTicker { [weak self] in self?.frame() }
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
            let v = v0 * Self.flingFriction
            if abs(v) < Self.flingStopSpeed {
                springTo(nearestWholeMinute())
                return
            }
            physics = .fling(v: v)
        case let .follow(target):
            let d = target - ruler.pos
            if abs(d) < 0.002 {
                setPos(target)
                // 다 따라왔으면 프레임을 쉰다. 다시 끌면 다시 돈다.
                physics = .idle
                return
            }
            // 정각에 붙을 때는 빠르게 끌려가서 "뚝" 하는 느낌
            let pull = target == target.rounded() ? 0.45 : 0.25
            setPos(ruler.pos + d * pull)
        }
    }
}

/// 화면이 새로 그려지는 박자(60 · 120Hz)에 맞춰 부르는 반복 호출. 눈금자 관성 · 스프링에 쓴다.
/// 고정 간격 타이머보다 프레임과 어긋나지 않아 덜 끊기고, 화면이 쉬면 같이 쉰다.
@MainActor
final class FrameTicker: NSObject {
    private let tick: () -> Void
    private var link: CADisplayLink?
    private var fallback: Timer?

    init(_ tick: @escaping () -> Void) {
        self.tick = tick
        super.init()
        if let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main {
            let link = screen.displayLink(target: self, selector: #selector(step))
            link.add(to: .main, forMode: .common)
            self.link = link
        } else {
            let timer = Timer(timeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
            RunLoop.main.add(timer, forMode: .common)
            fallback = timer
        }
    }

    @objc private func step() { tick() }

    func invalidate() {
        link?.invalidate()
        link = nil
        fallback?.invalidate()
        fallback = nil
    }
}
