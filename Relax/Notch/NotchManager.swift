import AppKit
import Combine
import SwiftUI

/// 노치 없는 화면에서 어떻게 할지 (설정 3-9 · 3-12). 설정 화면은 7단계에서 만든다.
enum ExternalNotchMode: String {
    case virtual, hidden
    static let storageKey = "externalNotchMode"

    static var current: ExternalNotchMode {
        UserDefaults.standard.string(forKey: storageKey).flatMap(Self.init(rawValue:)) ?? .virtual
    }
}

/// 화면 하나에 노치 패널 창 하나.
@MainActor
final class NotchWindowController {
    let model: NotchViewModel
    private let panel: NotchPanel

    init(geometry: NotchGeometry, timer: TimerEngine, shelf: ShelfStore, calendar: CalendarStore, music: NowPlayingService, slack: SlackWatcher) {
        model = NotchViewModel(geometry: geometry, timer: timer, shelf: shelf, calendar: calendar, music: music, slack: slack)

        let size = CGSize(width: Metrics.windowWidth, height: Metrics.windowHeight)
        let frame = NSRect(
            x: (geometry.centerX - size.width / 2).rounded(),
            y: geometry.topY - size.height,
            width: size.width,
            height: size.height
        )
        panel = NotchPanel(contentRect: frame)

        let host = NSHostingView(rootView: NotchRootView(model: model))
        host.sizingOptions = []
        host.frame = NSRect(origin: .zero, size: size)
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        panel.setFrame(frame, display: true)
        panel.acceptsMouseMovedEvents = true
        panel.orderFrontRegardless()

        // 눈금자를 눌러 키보드를 받던 패널이 접히면, 키보드를 원래 앱에 돌려준다.
        expandObserver = model.$isExpanded
            .removeDuplicates()
            .filter { !$0 }
            .sink { [weak self] _ in
                guard let self, self.panel.isKeyWindow else { return }
                self.panel.orderOut(nil)
                self.panel.orderFrontRegardless()
            }
        // 일정 추가 폼: 열리면 글을 받도록 key 로, 닫히면 키보드를 원래 앱에 돌려준다.
        addingObserver = model.$isAddingEvent
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] adding in
                guard let self else { return }
                if adding {
                    self.panel.makeKey()
                } else if self.panel.isKeyWindow {
                    self.panel.orderOut(nil)
                    self.panel.orderFrontRegardless()
                }
            }
    }

    private var expandObserver: AnyCancellable?
    private var addingObserver: AnyCancellable?

    /// 마우스 위치를 넘겨 받는다. 계속 지켜봐야 하면 true.
    func handleMouse(at point: CGPoint) -> Bool {
        let inside = model.updateHover(at: point)
        if panel.ignoresMouseEvents == inside {
            panel.ignoresMouseEvents = !inside
        }
        return inside || model.needsTracking
    }

    /// 파일을 끄는 중. 계속 지켜봐야 하면 true.
    func handleFileDrag(at point: CGPoint) -> Bool {
        let inside = model.fileDragMoved(to: point)
        if panel.ignoresMouseEvents == inside {
            panel.ignoresMouseEvents = !inside
        }
        return true
    }

    func close() {
        panel.orderOut(nil)
        panel.close()
    }
}

/// 화면마다 노치 창을 만들고, 마우스를 지켜보고, 화면 연결 변화에 다시 배치한다.
@MainActor
final class NotchManager {
    private var controllers: [NotchWindowController] = []
    /// 타이머는 화면이 여러 개여도 하나다.
    private let timer = TimerEngine()
    /// 보관함도 하나다.
    private let shelf = ShelfStore()
    /// 캘린더도 하나다.
    private let calendar = CalendarStore()
    /// 지금 재생 중인 음악도 하나다.
    private let music = NowPlayingService()
    /// Slack 알림(맥 알림 기록 읽기)도 하나다.
    private let slack = SlackWatcher()
    /// 파일 끌기 감지: 버튼을 누를 때의 끌기 클립보드 번호와 비교한다.
    private let dragPasteboard = NSPasteboard(name: .drag)
    private var dragStartCount = 0
    private var isFileDragging = false
    private var monitors: [Any] = []
    private var pollTimer: Timer?
    private var screenObserver: NSObjectProtocol?
    private var defaultsObserver: NSObjectProtocol?
    private var lastMode = ExternalNotchMode.current
    private var lastShortcut = NotchShortcut.off
    private var lastKeepWindow = NoticeKeepWindow.saved
    /// 진행 중인 처음 설정. 화면 연결이 바뀌어 창을 다시 만들어도 같은 단계에서 이어 간다.
    private var onboarding: OnboardingFlow?

    func start() {
        shelf.startWatchingClipboard()
        calendar.start()
        music.start()
        slack.start()
        dragStartCount = dragPasteboard.changeCount
        rebuild()
        // 노치를 열고 닫는 단축키(설정 › 더 보기). 바뀌면 defaultsObserver 가 다시 건다.
        HotKeyCenter.shared.onPress = { [weak self] in self?.toggleFromShortcut() }
        HotKeyCenter.shared.apply()
        lastShortcut = NotchShortcut.saved
        // 처음 켜면 노치가 내려와 권한을 한 단계씩 받는다.
        if Onboarding.shouldShowOnLaunch {
            onboarding = OnboardingFlow()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.showOnboarding() }
        }
        #if DEBUG
        // 화면 확인용: `-RelaxDebugTimerSeconds 8` 로 실행하면 8초 타이머를 바로 시작한다.
        let debugSeconds = UserDefaults.standard.integer(forKey: "RelaxDebugTimerSeconds")
        if debugSeconds > 0 { timer.debugStart(seconds: debugSeconds) }
        #endif

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuild() }
        }

        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if NotchShortcut.saved != self.lastShortcut {
                    self.lastShortcut = NotchShortcut.saved
                    HotKeyCenter.shared.apply()
                }
                if NoticeKeepWindow.saved != self.lastKeepWindow {
                    self.lastKeepWindow = NoticeKeepWindow.saved
                    self.slack.trimHistory()
                }
                guard ExternalNotchMode.current != self.lastMode else { return }
                self.rebuild()
            }
        }

        // 다른 앱 위에서 움직일 때는 전역 감시, 우리 패널 위에서는 로컬 감시로 받는다.
        // 마우스 이동 전역 감시는 손쉬운 사용 권한이 필요 없다.
        // 버튼 누름 · 뗌도 받아서 파일 끌기의 시작과 끝을 안다.
        let mask: NSEvent.EventTypeMask = [
            .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .leftMouseDown, .leftMouseUp,
        ]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            let type = event.type
            MainActor.assumeIsolated { self?.mouseEvent(type) }
        }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            let type = event.type
            MainActor.assumeIsolated { self?.mouseEvent(type) }
            return event
        }) {
            monitors.append(local)
        }
    }

    private func rebuild() {
        lastMode = ExternalNotchMode.current
        controllers.forEach { $0.close() }
        controllers = NSScreen.screens.compactMap { screen in
            let geometry = NotchGeometry.detect(on: screen)
            if geometry.isVirtual && lastMode == .hidden { return nil }
            return NotchWindowController(geometry: geometry, timer: timer, shelf: shelf, calendar: calendar, music: music, slack: slack)
        }
        // 처음 설정 중에 화면이 바뀌었으면 새 창에서 이어 보여 준다.
        if onboarding != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.showOnboarding() }
        }
        #if DEBUG
        // `-RelaxDebugOnboarding <0~5>`: 마쳤어도 처음 설정을 그 단계로 연다.
        if UserDefaults.standard.object(forKey: "RelaxDebugOnboarding") != nil {
            let step = OnboardingStep(rawValue: UserDefaults.standard.integer(forKey: "RelaxDebugOnboarding")) ?? .hello
            onboarding = OnboardingFlow(step: step)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.showOnboarding() }
        }
        // 성능 확인용: `-RelaxDebugMusic YES` 면 재생 중인 가짜 곡을 넣어 접힌 노치 음악 막대를 띄운다(소리 없음).
        if UserDefaults.standard.bool(forKey: "RelaxDebugMusic") {
            let music = self.music
            let fake = NowPlaying(bundleID: "com.apple.Music", appName: "Music", title: "Debug", artist: "Relax", album: "",
                                  isPlaying: true, duration: 600, elapsed: 0, elapsedAt: Date())
            music.debugSet(fake)
            Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
                MainActor.assumeIsolated { if music.current?.title != "Debug" { music.debugSet(fake) } }
            }
        }
        // 화면 확인용: `-RelaxDebugExpanded YES` 로 실행하면 펼친 상태로 시작한다.
        if UserDefaults.standard.bool(forKey: "RelaxDebugExpanded") {
            // `-RelaxDebugTab shelf`: 그 탭으로 펼친다.
            if let tab = UserDefaults.standard.string(forKey: "RelaxDebugTab").flatMap(NotchTab.init(rawValue:)) {
                controllers.forEach { $0.model.tab = tab }
            }
            // `-RelaxDebugClips YES`: 복사 기록 예시(글 · 파일)를 메모리에만 넣는다.
            if UserDefaults.standard.bool(forKey: "RelaxDebugClips") {
                shelf.addClip(.files([URL(fileURLWithPath: "/Applications/Safari.app")]))
                shelf.addClip("회의록 초안: 다음 주 화요일까지 정리해서 공유")
            }
            controllers.forEach { $0.model.expand() }
        }
        // `-RelaxDebugDropping YES`: 끌어다 놓기 패널로 시작
        if UserDefaults.standard.bool(forKey: "RelaxDebugDropping") {
            controllers.forEach { $0.model.debugShowDrop() }
        }
        // `-RelaxDebugSlack YES`: 가짜 알림을 5초 동안 띄운다(`-RelaxDebugNoticeApp <번들 ID>` 로 앱을 고름, 기본 Slack)
        if UserDefaults.standard.bool(forKey: "RelaxDebugSlack") {
            slack.debugShow(SlackMessage(
                id: 1, sender: "김민지", text: "회의 자료 올려 두었어요, 확인 부탁드려요. 내일 오전 10시 회의 전까지 봐 주시면 돼요", date: Date(),
                bundleID: UserDefaults.standard.string(forKey: "RelaxDebugNoticeApp") ?? SlackWatcher.slackBundleID,
                body: "회의 자료 올려 두었어요, 확인 부탁드려요. 내일 오전 10시 회의 전까지 봐 주시면 돼요"
            ))
        }
        // `-RelaxDebugSettings main|apps|more`: 설정 화면으로 시작
        if let page = UserDefaults.standard.string(forKey: "RelaxDebugSettings") {
            let target: NotchViewModel.SettingsPage = page == "apps" ? .apps : page == "more" ? .more : .main
            controllers.forEach { $0.model.expand(); $0.model.openSettings(target) }
        }
        // `-RelaxDebugSnapshot <폴더>`: 화면이 꺼져 있어도 패널을 그림으로 저장하고 끝낸다(번역 확인용).
        if let folder = UserDefaults.standard.string(forKey: "RelaxDebugSnapshot"), let model = controllers.first?.model {
            Task { await DebugSnapshots.run(model: model, slack: slack, to: URL(fileURLWithPath: folder)) }
        }
        // `-RelaxDebugCalendar YES`: 달력 화면으로 시작
        if UserDefaults.standard.bool(forKey: "RelaxDebugCalendar") {
            controllers.forEach { $0.model.expand(); $0.model.openCalendar() }
            // `-RelaxDebugAddEvent "<제목>"`: 일정 추가 폼까지 연다(`-RelaxDebugAddEventSave YES` 면 저장 후 4초 뒤 지움)
            // `-RelaxDebugDragRange 4` 이면 폼은 달력 드래그 흉내가 연다(CalendarPanelView).
            if UserDefaults.standard.string(forKey: "RelaxDebugAddEvent") != nil,
               UserDefaults.standard.integer(forKey: "RelaxDebugDragRange") < 2 {
                let models = controllers.map(\.model)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { models.forEach { $0.isAddingEvent = true } }
            }
        }
        #endif
        mouseChanged()
    }

    /// 처음 설정은 화면 하나에만 띄운다: 실제 노치가 있는 화면, 없으면 주 화면.
    private func showOnboarding() {
        guard let flow = onboarding else { return }
        let main = NSScreen.main?.frame
        let target = controllers.first { !$0.model.geometry.isVirtual }
            ?? controllers.first { controller in
                let geometry = controller.model.geometry
                return main?.contains(CGPoint(x: geometry.centerX, y: geometry.topY - 1)) == true
            }
            ?? controllers.first
        guard let target, target.model.onboarding == nil else { return }
        target.model.onOnboardingFinished = { [weak self] in self?.onboarding = nil }
        target.model.startOnboarding(flow)
        mouseChanged()
    }

    private func mouseEvent(_ type: NSEvent.EventType) {
        switch type {
        case .leftMouseDown:
            dragStartCount = dragPasteboard.changeCount
            let point = NSEvent.mouseLocation
            controllers.forEach { $0.model.clickedOutside(at: point) }
        case .leftMouseUp:
            if isFileDragging { endFileDrag() }
            ShelfStore.isDraggingOut = false
        default:
            break
        }
        mouseChanged()
    }

    /// 끌기 클립보드가 바뀌었고 파일이 들어 있으면 파일을 끄는 중이다(우리 보관함에서 꺼내는 건 빼고).
    private func detectFileDrag() {
        guard !isFileDragging, !ShelfStore.isDraggingOut,
              NSEvent.pressedMouseButtons & 1 == 1,
              dragPasteboard.changeCount != dragStartCount else { return }
        dragStartCount = dragPasteboard.changeCount
        if dragPasteboard.types?.contains(.fileURL) == true {
            isFileDragging = true
        }
    }

    private func endFileDrag() {
        isFileDragging = false
        controllers.forEach { $0.model.fileDragEnded() }
    }

    /// 단축키: 마우스가 있는 화면의 노치를 열고 닫는다(없으면 첫 화면).
    private func toggleFromShortcut() {
        let point = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) }
        let target = controllers.first { controller in
            guard let screen else { return false }
            let geometry = controller.model.geometry
            return screen.frame.contains(CGPoint(x: geometry.centerX, y: geometry.topY - 1))
        } ?? controllers.first
        // 다른 화면에 펼쳐 둔 노치는 접는다.
        controllers.filter { $0 !== target }.forEach { $0.model.collapse() }
        target?.model.toggleFromShortcut()
        mouseChanged()
    }

    private func mouseChanged() {
        let point = NSEvent.mouseLocation
        detectFileDrag()
        if isFileDragging {
            // 뗌 이벤트를 놓쳤을 때를 대비해 버튼 상태도 본다.
            if NSEvent.pressedMouseButtons & 1 == 0 {
                endFileDrag()
            } else {
                controllers.forEach { _ = $0.handleFileDrag(at: point) }
                startPolling()
                return
            }
        }
        var keepWatching = NSEvent.pressedMouseButtons & 1 == 1
        for controller in controllers where controller.handleMouse(at: point) {
            keepWatching = true
        }
        keepWatching ? startPolling() : stopPolling()
    }

    /// 패널 위에 있을 때는 이벤트가 우리 앱에 안 올 수도 있어서(비활성 앱) 잠깐 동안만 위치를 직접 읽는다.
    private func startPolling() {
        guard pollTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.mouseChanged() }
        }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    private func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }
}
