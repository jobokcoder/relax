import AppKit

/// 테두리 없는 투명 패널. 메뉴 막대 위에 뜨고, 포커스를 뺏지 않는다.
/// 마우스가 노치 영역 밖이면 `ignoresMouseEvents` 로 클릭을 아래 창에 넘긴다(NotchWindowController 가 조절).
final class NotchPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        // isFloatingPanel 은 level 을 .floating 으로 바꾸므로 반드시 level 보다 먼저 둔다.
        isFloatingPanel = true
        // 메뉴 막대(.mainMenu) · 상태 막대(.statusBar)보다 위
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isMovable = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
        animationBehavior = .none
        ignoresMouseEvents = true
    }

    // 나중에 메모 입력칸이 키보드를 받을 수 있게 한다(눌렀을 때만 key 가 됨).
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    // 메뉴 막대 영역으로 밀려 내려가지 않게 위치 보정을 끈다.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}
