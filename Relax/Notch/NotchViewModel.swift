import AppKit
import Combine
import SwiftUI

/// 펼친 패널의 탭
enum NotchTab: String, CaseIterable, Identifiable {
    case home, shelf, timer

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "홈"
        case .shelf: "보관함"
        case .timer: "타이머"
        }
    }

    /// 탭별 펼친 패널 높이 (개발 지시문 2-3)
    var panelHeight: CGFloat {
        switch self {
        case .home, .shelf: 256
        case .timer: 254
        }
    }
}

/// 화면 하나에 붙은 노치의 상태: 접힘 / (가상 노치) 살짝 커짐 / 펼침.
@MainActor
final class NotchViewModel: ObservableObject {
    static let lastTabKey = "lastTab"

    let geometry: NotchGeometry
    let timer: TimerEngine

    @Published private(set) var isExpanded = false
    /// 접힌 노치에 지금 보이는 것
    @Published private(set) var activity: CollapsedActivity = .none
    /// 알림이 나타날 때 아래로 살짝 튀는 만큼(pt)
    @Published private(set) var nudge: CGFloat = 0
    private var timerObserver: AnyCancellable?
    /// 가상 노치에서 마우스가 올라와 6 → 32 로 커진 상태
    @Published private(set) var isPeeking = false
    @Published var tab: NotchTab {
        didSet { UserDefaults.standard.set(tab.rawValue, forKey: Self.lastTabKey) }
    }

    private var isHovering = false
    private var expandWork: DispatchWorkItem?
    private var collapseWork: DispatchWorkItem?

    /// 마우스가 머물러야 펼치는 시간 / 벗어나 있어야 접는 시간 (개발 지시문 3-2)
    private let expandDelay: TimeInterval = 0.15
    private let collapseDelay: TimeInterval = 0.4

    init(geometry: NotchGeometry, timer: TimerEngine) {
        self.geometry = geometry
        self.timer = timer
        let saved = UserDefaults.standard.string(forKey: Self.lastTabKey)
        tab = saved.flatMap(NotchTab.init(rawValue:)) ?? .home
        activity = CollapsedPriority.resolve(currentInputs)
        // objectWillChange 는 값이 바뀌기 직전에 오므로 다음 차례에 읽는다.
        timerObserver = timer.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshActivity() }
    }

    // MARK: 접힌 노치 상태

    private var currentInputs: CollapsedInputs {
        // 일정 · Slack · 음악은 4~6단계에서 연결한다.
        CollapsedInputs(timerDone: timer.doneAlert, timerRunning: timer.isRunning)
    }

    func refreshActivity() {
        let next = CollapsedPriority.resolve(currentInputs)
        guard next != activity else { return }
        let previous = activity
        withAnimation(Motion.expand) { activity = next }
        if next == .timerDone {
            bounce(by: 8) // 32 → 40 → 32
        } else if previous == .none && next != .none {
            bounce(by: 4)
        }
    }

    /// 아래로 한 번 툭 튀는 스프링
    private func bounce(by amount: CGFloat) {
        guard !Motion.reduceMotion, !isExpanded else { return }
        withAnimation(.spring(response: 0.18, dampingFraction: 0.8)) { nudge = amount }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { [weak self] in
            withAnimation(.spring(response: 0.45, dampingFraction: 0.45)) { self?.nudge = 0 }
        }
    }

    /// 접힌 노치를 눌렀을 때: 타이머 상태면 타이머 탭을 연다.
    func tapCollapsed() {
        switch activity {
        case .timerDone, .timerRunning:
            timer.acknowledgeDone()
            tab = .timer
        default:
            break
        }
        expand()
    }

    /// 펼친 패널 높이: 타이머가 끝난 화면은 232
    var panelHeight: CGFloat {
        tab == .timer && timer.isDone ? 232 : tab.panelHeight
    }

    // MARK: 모양

    /// 실제 노치 화면에서는 접힌 섬이 카메라 노치를 덮도록 노치 높이와 32 중 큰 값을 쓴다.
    var collapsedHeight: CGFloat {
        geometry.isVirtual ? Metrics.collapsedHeight : max(Metrics.collapsedHeight, geometry.cameraHeight)
    }

    /// 가상 노치가 6pt 턱만 보이는 상태(알림도 없고 마우스도 없음)
    private var isResting: Bool { geometry.isVirtual && !isPeeking && !isExpanded && activity == .none }

    var shapeWidth: CGFloat { isExpanded ? Metrics.expandedWidth : Metrics.collapsedWidth }

    /// 알림이 있을 때 접힌 노치 높이(글이 많은 상태만 72 까지)
    var collapsedContentHeight: CGFloat {
        activity.isTwoLine ? max(72, collapsedHeight) : collapsedHeight
    }

    var shapeHeight: CGFloat {
        if isExpanded { return panelHeight }
        return (isResting ? Metrics.virtualRestHeight : collapsedContentHeight) + nudge
    }

    var bottomRadius: CGFloat {
        if isExpanded { return Metrics.expandedBottomRadius }
        if isResting { return Metrics.virtualRestRadius }
        return activity.isTwoLine ? 26 : Metrics.collapsedBottomRadius
    }

    var shoulderRadius: CGFloat {
        if isExpanded { return Metrics.expandedShoulder }
        return isResting ? Metrics.virtualRestRadius : Metrics.collapsedShoulder
    }

    // MARK: 마우스

    /// 지금 모양에서 마우스를 받아야 하는 영역(전역 화면 좌표). 어깨까지 포함한다.
    var hitRect: CGRect {
        let width = shapeWidth + shoulderRadius * 2
        // 쉬는 가상 노치(6pt)는 너무 얇아서 조금 넉넉하게 잡는다.
        let height = max(shapeHeight, 8)
        // 화면 맨 위 픽셀도 안쪽으로 치도록 위로 2pt 더 잡는다.
        return CGRect(x: geometry.centerX - width / 2, y: geometry.topY - height, width: width, height: height + 2)
    }

    /// 예약된 펼침 · 접힘이 있거나 펼쳐져 있으면 마우스를 계속 지켜봐야 한다.
    var needsTracking: Bool {
        isExpanded || isPeeking || expandWork != nil || collapseWork != nil
    }

    /// 마우스 위치를 받아 펼침 · 접힘을 예약한다. 영역 안이면 true.
    @discardableResult
    func updateHover(at point: CGPoint) -> Bool {
        let inside = hitRect.contains(point)
        guard inside != isHovering else { return inside }
        isHovering = inside
        inside ? mouseEntered() : mouseExited()
        return inside
    }

    private func mouseEntered() {
        cancel(&collapseWork)
        guard !isExpanded else { return }
        if geometry.isVirtual && !isPeeking {
            withAnimation(Motion.expand) { isPeeking = true }
        }
        schedule(&expandWork, after: expandDelay) { [weak self] in self?.expand() }
    }

    private func mouseExited() {
        cancel(&expandWork)
        if isExpanded {
            schedule(&collapseWork, after: collapseDelay) { [weak self] in self?.collapse() }
        } else if isPeeking {
            withAnimation(Motion.collapse) { isPeeking = false }
        }
    }

    // MARK: 펼치기 · 접기

    func expand() {
        cancel(&expandWork)
        guard !isExpanded else { return }
        withAnimation(Motion.expand) { isExpanded = true }
    }

    func collapse() {
        cancel(&collapseWork)
        guard isExpanded else { return }
        withAnimation(Motion.collapse) {
            isExpanded = false
            isPeeking = false
        }
    }

    func select(_ newTab: NotchTab) {
        guard newTab != tab else { return }
        withAnimation(Motion.expand) { tab = newTab }
    }

    // MARK: 예약 도우미

    private func schedule(_ slot: inout DispatchWorkItem?, after delay: TimeInterval, _ block: @escaping () -> Void) {
        slot?.cancel()
        let item = DispatchWorkItem(block: block)
        slot = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func cancel(_ slot: inout DispatchWorkItem?) {
        slot?.cancel()
        slot = nil
    }
}
