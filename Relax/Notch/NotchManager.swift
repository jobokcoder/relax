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

    init(geometry: NotchGeometry, timer: TimerEngine) {
        model = NotchViewModel(geometry: geometry, timer: timer)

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
    }

    private var expandObserver: AnyCancellable?

    /// 마우스 위치를 넘겨 받는다. 계속 지켜봐야 하면 true.
    func handleMouse(at point: CGPoint) -> Bool {
        let inside = model.updateHover(at: point)
        if panel.ignoresMouseEvents == inside {
            panel.ignoresMouseEvents = !inside
        }
        return inside || model.needsTracking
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
    private var monitors: [Any] = []
    private var pollTimer: Timer?
    private var screenObserver: NSObjectProtocol?
    private var defaultsObserver: NSObjectProtocol?
    private var lastMode = ExternalNotchMode.current

    func start() {
        rebuild()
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
                guard let self, ExternalNotchMode.current != self.lastMode else { return }
                self.rebuild()
            }
        }

        // 다른 앱 위에서 움직일 때는 전역 감시, 우리 패널 위에서는 로컬 감시로 받는다.
        // 마우스 이동 전역 감시는 손쉬운 사용 권한이 필요 없다.
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.mouseChanged() }
        }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.mouseChanged() }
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
            return NotchWindowController(geometry: geometry, timer: timer)
        }
        #if DEBUG
        // 화면 확인용: `-RelaxDebugExpanded YES` 로 실행하면 펼친 상태로 시작한다.
        if UserDefaults.standard.bool(forKey: "RelaxDebugExpanded") {
            controllers.forEach { $0.model.expand() }
        }
        #endif
        mouseChanged()
    }

    private func mouseChanged() {
        let point = NSEvent.mouseLocation
        var keepWatching = false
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
