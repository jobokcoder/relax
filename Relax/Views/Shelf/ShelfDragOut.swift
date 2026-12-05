import AppKit
import SwiftUI

/// 보관함 줄을 밖으로 끌어 꺼내기(AppKit 끌기 세션).
/// SwiftUI `onDrag` 는 받는 쪽이 옮겼는지 · 복사했는지 · 취소했는지 알려 주지 않아서,
/// 끌기를 시작할 때만 이 뷰가 세션을 열고 끝난 결과를 돌려준다. 클릭은 받지 않는다(누르기 · 오른쪽 클릭은 SwiftUI 그대로).
final class DragOutAnchorView: NSView, NSDraggingSource {
    var onEnded: ((NSDragOperation) -> Void)?
    /// 받는 쪽에 허락하는 동작: 이동 설정이면 옮기기도 허락(같은 디스크의 Finder 는 옮긴다)
    var allowed: NSDragOperation = .copy

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// 지금 끄는 마우스 이벤트로 세션을 연다. 열었으면 true.
    @discardableResult
    func begin(url: URL) -> Bool {
        guard let event = NSApp.currentEvent,
              event.type == .leftMouseDragged || event.type == .leftMouseDown,
              event.window === window else { return false }
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 40, height: 40)
        let point = convert(event.locationInWindow, from: nil)
        item.setDraggingFrame(NSRect(x: point.x - 20, y: point.y - 20, width: 40, height: 40), contents: icon)
        beginDraggingSession(with: [item], event: event, source: self)
        return true
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        // 우리 노치에 다시 놓는 것은 받지 않는다.
        context == .withinApplication ? [] : allowed
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        onEnded?(operation)
    }
}

struct DragOutAnchor: NSViewRepresentable {
    let anchor: DragOutAnchorView

    func makeNSView(context: Context) -> DragOutAnchorView { anchor }
    func updateNSView(_ nsView: DragOutAnchorView, context: Context) {}
}
