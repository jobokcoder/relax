import AppKit
import Combine
import SwiftUI

/// 펼친 패널의 탭
enum NotchTab: String, CaseIterable, Identifiable {
    case home, shelf, memo, timer, notices

    var id: String { rawValue }

    /// 왼쪽 탭 스위치에 보이는 탭. 알림은 카메라에 가려지지 않게 오른쪽 종 버튼으로 연다.
    static let switcherTabs: [NotchTab] = [.home, .shelf, .memo, .timer]

    var title: String {
        switch self {
        case .home: L("홈")
        case .shelf: L("보관함")
        case .memo: L("메모")
        case .timer: L("타이머")
        case .notices: L("알림")
        }
    }

    /// 탭별 펼친 패널 높이 (개발 지시문 2-3)
    var panelHeight: CGFloat {
        switch self {
        case .home, .shelf, .memo: 256
        // 알림의 가장 작은 높이(목록이 짧을 때). 길어지면 400까지 늘고 그 뒤로는 스크롤(NotchViewModel.noticesPanelHeight).
        case .notices: 256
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
    let shelf: ShelfStore
    let calendar: CalendarStore
    let music: NowPlayingService
    let slack: SlackWatcher

    /// 홈에서 날짜 카드를 눌러 달력을 보고 있는 상태 (3-4)
    @Published private(set) var showingCalendar = false
    static let calendarPanelHeight: CGFloat = 342

    /// 달력 일정 카드에서 일정 추가 폼이 열린 상태. 열린 동안은 마우스가 나가도 접지 않고,
    /// 글을 받도록 패널을 key 로 만든다(NotchWindowController). 닫히면 원래대로.
    @Published var isAddingEvent = false {
        didSet {
            guard oldValue != isAddingEvent, !isAddingEvent, isExpanded, !isHovering else { return }
            schedule(&collapseWork, after: collapseDelay) { [weak self] in self?.collapse() }
        }
    }

    /// 윗줄 톱니바퀴로 연 설정 화면 (3-9). 높이 332.
    enum SettingsPage { case main, apps, more }
    @Published private(set) var settingsPage: SettingsPage?
    static let settingsPanelHeight: CGFloat = 332

    /// 처음 설정 마법사(시안 Setup.dc.html). 있는 동안은 마우스가 나가거나 밖을 눌러도 접지 않는다.
    @Published private(set) var onboarding: OnboardingFlow?
    static let onboardingPanelHeight: CGFloat = 298
    /// 마법사를 닫을 때(✕ · 마지막 단계) 부른다. NotchManager 가 들고 있던 진행 상태를 비운다.
    var onOnboardingFinished: (() -> Void)?

    /// 파일을 끌고 노치 근처에 와서 '끌어다 놓기' 패널이 열린 상태 (3-7)
    @Published private(set) var isDropping = false
    /// 막 놓은 칸("보관함에 넣었어요" 등을 잠깐 보여 줌)
    @Published private(set) var dropDone: DropZone?

    @Published private(set) var isExpanded = false
    /// 접힌 노치에 지금 보이는 것
    @Published private(set) var activity: CollapsedActivity = .none
    /// 알림이 나타날 때 아래로 살짝 튀는 만큼(pt)
    @Published private(set) var nudge: CGFloat = 0
    private var timerObserver: AnyCancellable?
    private var calendarObserver: AnyCancellable?
    private var musicObserver: AnyCancellable?
    private var slackObserver: AnyCancellable?
    private var settingsObserver: AnyCancellable?
    private var noticeObserver: AnyCancellable?
    /// 가상 노치에서 마우스가 올라와 6 → 32 로 커진 상태
    @Published private(set) var isPeeking = false
    @Published var tab: NotchTab {
        didSet { UserDefaults.standard.set(tab.rawValue, forKey: Self.lastTabKey) }
    }

    private var isHovering = false
    private var expandWork: DispatchWorkItem?
    private var collapseWork: DispatchWorkItem?

    /// 벗어나 있어야 접는 시간 (개발 지시문 3-2). 펼치는 시간은 설정의 여는 방식(NotchOpenMode)을 따른다.
    private let collapseDelay: TimeInterval = 0.4

    init(geometry: NotchGeometry, timer: TimerEngine, shelf: ShelfStore, calendar: CalendarStore, music: NowPlayingService, slack: SlackWatcher) {
        self.geometry = geometry
        self.timer = timer
        self.shelf = shelf
        self.calendar = calendar
        self.music = music
        self.slack = slack
        let saved = UserDefaults.standard.string(forKey: Self.lastTabKey)
        tab = saved.flatMap(NotchTab.init(rawValue:)) ?? .home
        activity = CollapsedPriority.resolve(currentInputs)
        // objectWillChange 는 값이 바뀌기 직전에 오므로 다음 차례에 읽는다.
        timerObserver = timer.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshActivity() }
        slackObserver = slack.$showing
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshActivity() }
        musicObserver = music.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshActivity() }
        calendarObserver = calendar.$soonEvent
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshActivity() }
        noticeObserver = slack.$history
            .map(\.count)
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] count in
                guard let self else { return }
                // 알림 탭이 열려 있으면 높이가 스프링으로 따라 움직인다.
                withAnimation(self.isExpanded && self.tab == .notices ? Motion.expand : nil) { self.noticeCount = count }
            }
        // 설정에서 알림 종류 스위치를 바꾸면 접힌 노치에 바로 반영한다.
        settingsObserver = NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshActivity() }
    }

    // MARK: 접힌 노치 상태

    private var currentInputs: CollapsedInputs {
        // 설정에서 끈 종류는 접힌 노치에 보이지 않는다.
        let showTimer = CollapsedNoticeSetting.timer.isOn
        return CollapsedInputs(
            timerDone: showTimer && timer.doneAlert,
            eventSoon: CollapsedNoticeSetting.eventSoon.isOn && calendar.soonEvent != nil,
            timerRunning: showTimer && timer.isRunning,
            slackMessage: CollapsedNoticeSetting.notices.isOn && slack.showing != nil,
            musicPlaying: CollapsedNoticeSetting.music.isOn && music.showsInCollapsed ? music.current?.isPlaying : nil
        )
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
        case .slack:
            // Slack 알림을 누르면 펼치지 않고 Slack 앱을 연다.
            slack.openSlack()
            return
        case .music:
            tab = .home
        case .eventSoon:
            // 일정 알림을 누르면 달력으로 바로 간다.
            tab = .home
            showingCalendar = true
        default:
            break
        }
        expand()
    }

    /// 펼친 패널 높이: 타이머가 끝난 화면은 232
    var panelHeight: CGFloat {
        if onboarding != nil { return Self.onboardingPanelHeight }
        if isDropping { return 226 }
        if settingsPage != nil { return Self.settingsPanelHeight }
        if tab == .home && showingCalendar { return Self.calendarPanelHeight }
        if tab == .memo { return memoPanelHeight }
        if tab == .notices { return Self.noticesPanelHeight(count: noticeCount) }
        return tab == .timer && timer.isDone ? 232 : tab.panelHeight
    }

    /// 알림 탭 목록 개수(알림이 오고 지워질 때 패널 높이를 다시 잰다)
    @Published private(set) var noticeCount = 0
    /// 알림 탭 최대 높이(사용자가 정함 2026-12-07). 그 뒤로는 목록이 스크롤된다.
    nonisolated static let noticesMaxPanelHeight: CGFloat = 400

    /// 알림 개수에 맞춘 높이: 줄 수(2칸) × 46 + 줄 사이 8, 최소 256 · 최대 400.
    /// 윗줄 46 + 아래 여백 16 + 카드 안쪽 위아래 24 + 머리 30 + 머리 아래 8 + 목록 아래 여유 4
    nonisolated static func noticesPanelHeight(count: Int) -> CGFloat {
        let rows = CGFloat((count + 1) / 2)
        let list = rows > 0 ? rows * 46 + (rows - 1) * 8 : 0
        let needed = Metrics.topRowHeight + Metrics.inset + 24 + 30 + 8 + list + 4
        return min(noticesMaxPanelHeight, max(NotchTab.notices.panelHeight, needed.rounded()))
    }

    /// 메모 쓰기 영역의 글 높이. 길어지면 패널이 아래로 같이 늘어난다.
    @Published private(set) var memoTextHeight: CGFloat = 0
    /// 메모 탭 최대 높이(사용자가 정함). 그 뒤로는 쓰기 영역이 스크롤된다.
    static let memoMaxPanelHeight: CGFloat = 430

    /// 윗줄 46 + 아래 여백 16 + 카드 안쪽 여백 28 + 쓰기 영역 위 4 + 글 + 한 줄 여유 24
    private var memoPanelHeight: CGFloat {
        let needed = Metrics.topRowHeight + Metrics.inset + 28 + 4 + memoTextHeight + 24
        return min(Self.memoMaxPanelHeight, max(NotchTab.memo.panelHeight, needed.rounded()))
    }

    func setMemoTextHeight(_ height: CGFloat) {
        guard abs(height - memoTextHeight) >= 1 else { return }
        // 줄이 늘 때마다 출렁이지 않게 짧고 차분하게 늘린다.
        withAnimation(Motion.reduceMotion ? nil : .easeOut(duration: 0.15)) { memoTextHeight = height }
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
        switch activity {
        case .eventSoon: max(72, collapsedHeight)
        case .slack: max(SlackDisplayStyle.current.collapsedHeight ?? 0, collapsedHeight)
        default: collapsedHeight
        }
    }

    /// 아래로 내려온 두 줄 이상 알림인지
    var isTallCollapsed: Bool { collapsedContentHeight > collapsedHeight }

    var shapeHeight: CGFloat {
        if isExpanded { return panelHeight }
        return (isResting ? Metrics.virtualRestHeight : collapsedContentHeight) + nudge
    }

    var bottomRadius: CGFloat {
        if isExpanded { return Metrics.expandedBottomRadius }
        if isResting { return Metrics.virtualRestRadius }
        return isTallCollapsed ? 26 : Metrics.collapsedBottomRadius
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
        // 끌어다 놓는 중에는 펼침 · 접힘을 fileDragMoved 가 맡는다.
        if isDropping { return inside }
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
        // 여는 방식이 '누르면'이면 올려도 펼치지 않는다(노치를 누르면 tapCollapsed 가 펼친다).
        guard let delay = NotchOpenMode.saved.hoverDelay else { return }
        schedule(&expandWork, after: delay) { [weak self] in self?.expand() }
    }

    private func mouseExited() {
        cancel(&expandWork)
        if isExpanded && (isAddingEvent || onboarding != nil) { return }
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
        // 설정에서 캘린더 권한을 켜고 돌아왔을 수 있다.
        calendar.recheckAccess()
        withAnimation(Motion.expand) { isExpanded = true }
    }

    func collapse() {
        cancel(&collapseWork)
        guard isExpanded else { return }
        withAnimation(Motion.collapse) {
            isExpanded = false
            isPeeking = false
        }
        // 다음에 펼치면 홈 카드부터 보여 준다.
        showingCalendar = false
        settingsPage = nil
        isAddingEvent = false
    }

    func openCalendar() {
        withAnimation(Motion.expand) { showingCalendar = true }
    }

    func closeCalendar() {
        isAddingEvent = false
        withAnimation(Motion.expand) { showingCalendar = false }
    }

    func openSettings(_ page: SettingsPage = .main) {
        withAnimation(Motion.expand) { settingsPage = page }
    }

    /// 알림 앱 · 더 보기 화면이면 설정으로, 설정이면 탭으로 돌아간다.
    func settingsBack() {
        withAnimation(Motion.expand) { settingsPage = settingsPage == .main ? nil : .main }
    }

    /// 단축키: 접혀 있으면 펼치고, 펼쳐 있으면 접는다.
    func toggleFromShortcut() {
        if isExpanded {
            collapse()
        } else {
            expand()
        }
    }

    /// 펼친 패널 밖을 눌렀을 때(단축키로 열고 다른 곳을 누른 경우 등) 접는다. 일정 추가 중이면 그대로 둔다.
    func clickedOutside(at point: CGPoint) {
        guard isExpanded, !isAddingEvent, !isDropping, onboarding == nil, !hitRect.contains(point) else { return }
        collapse()
    }

    func select(_ newTab: NotchTab) {
        guard newTab != tab else { return }
        withAnimation(Motion.expand) {
            tab = newTab
            showingCalendar = false
        }
    }

    // MARK: 처음 설정 마법사

    /// 마법사를 펼쳐 보여 준다(첫 실행 · 설정 › 더 보기의 '처음 설정 다시 보기').
    func startOnboarding(_ flow: OnboardingFlow) {
        cancel(&expandWork)
        cancel(&collapseWork)
        showingCalendar = false
        isAddingEvent = false
        withAnimation(Motion.expand) {
            settingsPage = nil
            onboarding = flow
            isExpanded = true
        }
    }

    /// ✕ 또는 'Relax 쓰기': 다시 띄우지 않게 기억하고 접는다.
    func finishOnboarding() {
        Onboarding.markDone()
        onOnboardingFinished?()
        withAnimation(Motion.collapse) {
            onboarding = nil
            isExpanded = false
            isPeeking = false
        }
        isHovering = false
        updateHover(at: NSEvent.mouseLocation)
    }

    // MARK: 파일 끌어다 놓기 (3-7)

    /// 파일을 끌고 이 안에 오면 패널을 연다: 노치 아래로 넉넉하게
    private var dropTriggerRect: CGRect {
        let width: CGFloat = 520
        let height: CGFloat = 90
        return CGRect(x: geometry.centerX - width / 2, y: geometry.topY - height, width: width, height: height + 2)
    }

    /// 열린 뒤에는 패널과 그 둘레 40pt 안에 있는 동안 유지한다.
    private var dropKeepRect: CGRect {
        hitRect.insetBy(dx: -40, dy: -40)
    }

    /// 파일을 끄는 중 마우스가 움직였다. 패널이 마우스를 받아야 하면 true.
    func fileDragMoved(to point: CGPoint) -> Bool {
        // 처음 설정 중에는 끌어다 놓기 패널을 열지 않는다.
        if onboarding != nil { return false }
        if isDropping {
            if dropDone == nil && !dropKeepRect.contains(point) { endDropping() }
        } else if dropTriggerRect.contains(point) {
            cancel(&expandWork)
            cancel(&collapseWork)
            dropDone = nil
            withAnimation(Motion.expand) {
                isDropping = true
                isExpanded = true
            }
        }
        return isDropping && hitRect.contains(point)
    }

    /// 마우스 버튼을 놓았다. 칸에 놓았으면 drop 이 이어서 처리하고, 아니면 닫는다.
    func fileDragEnded() {
        guard isDropping else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, self.isDropping, self.dropDone == nil else { return }
            self.endDropping()
        }
    }

    func drop(_ providers: [NSItemProvider], on zone: DropZone) {
        dropDone = zone
        let shelf = shelf
        Task { @MainActor in
            let urls = await ShelfStore.fileURLs(from: providers)
            switch zone {
            case .shelf:
                await shelf.add(urls)
                try? await Task.sleep(nanoseconds: 900_000_000)
                // 넣은 뒤에는 보관함 탭을 보여 준다.
                tab = .shelf
                endDropping(stayOpen: true)
            case .airDrop:
                if let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: urls) {
                    NSApp.activate(ignoringOtherApps: true)
                    service.perform(withItems: urls)
                }
                try? await Task.sleep(nanoseconds: 700_000_000)
                endDropping()
            }
        }
    }

    #if DEBUG
    /// 화면 확인용: 끌어다 놓기 패널을 바로 연다.
    func debugShowDrop() {
        isDropping = true
        isExpanded = true
    }
    #endif

    private func endDropping(stayOpen: Bool = false) {
        withAnimation(stayOpen ? Motion.expand : Motion.collapse) {
            isDropping = false
            dropDone = nil
            if !stayOpen {
                isExpanded = false
                isPeeking = false
            }
        }
        // 마우스가 패널 밖에 있으면 평소처럼 잠시 뒤 접히게 한다.
        isHovering = stayOpen
        updateHover(at: NSEvent.mouseLocation)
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
