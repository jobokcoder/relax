import SwiftUI

/// 메모 탭: 메모장처럼 쭉 적는다.
/// 왼쪽은 메모 목록(첫 줄이 제목), 오른쪽은 테두리 없는 쓰기 영역. 적는 대로 저장된다.
/// 글이 길어지면 패널이 아래로 같이 늘어난다(최대 높이까지, 그 뒤로는 스크롤).
struct MemoTabView: View {
    @ObservedObject var store: ShelfStore
    /// 쓰기 영역 글 높이를 알려 준다(패널 높이 조절용)
    var onTextHeight: (CGFloat) -> Void = { _ in }

    @State private var selectedID: UUID?

    static let listWidth: CGFloat = 200

    private var selected: Memo? {
        store.memos.first { $0.id == selectedID }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            MemoList(store: store, selectedID: $selectedID)
                .frame(width: Self.listWidth)
            MemoEditor(
                text: Binding(
                    get: { selected?.text ?? "" },
                    set: { write($0) }
                ),
                onTextHeight: onTextHeight
            )
            .id(selectedID)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(CardBackground())
        .modifier(RiseIn(index: 0))
        .onAppear {
            if selectedID == nil { selectedID = store.memos.first?.id }
        }
        .onDisappear {
            store.removeEmptyMemos()
            store.saveMemosNow()
            onTextHeight(0)
        }
        .onChange(of: selectedID) { _, newID in
            store.removeEmptyMemos(except: newID)
        }
    }

    /// 메모가 하나도 없을 때 적기 시작하면 새 메모를 만든다.
    private func write(_ text: String) {
        if selectedID == nil || selected == nil {
            guard !text.isEmpty else { return }
            selectedID = store.newMemo()
        }
        if let selectedID { store.updateMemo(selectedID, text: text) }
    }
}

// MARK: 목록

private struct MemoList: View {
    @ObservedObject var store: ShelfStore
    @Binding var selectedID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "pencil")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Theme.accent))
                Text("메모")
                    .font(.suit(15, .extrabold))
                Spacer(minLength: 0)
                Button {
                    selectedID = store.newMemo()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(Theme.textLightGray)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Theme.subCircle))
                        .contentShape(Circle())
                }
                .buttonStyle(PressableStyle())
                .help("새 메모")
                .accessibilityLabel("새 메모")
            }
            .frame(height: 30)
            .padding(.leading, 2)

            if store.memos.isEmpty {
                Text("오른쪽에 바로 적어 보세요")
                    .font(.suit(13, .semibold))
                    .foregroundStyle(Theme.textGray)
                    .padding(.leading, 6)
                    .padding(.top, 2)
            }
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 4) {
                    ForEach(store.memos) { memo in
                        MemoRow(memo: memo, selected: memo.id == selectedID) {
                            selectedID = memo.id
                        }
                        .contextMenu {
                            Button("복사") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(memo.text, forType: .string)
                            }
                            Button("지우기", role: .destructive) {
                                if selectedID == memo.id {
                                    selectedID = store.memos.first { $0.id != memo.id }?.id
                                }
                                store.removeMemo(memo)
                            }
                        }
                    }
                }
            }
        }
        .animation(Motion.ease, value: store.memos.map(\.id))
    }
}

private struct MemoRow: View {
    let memo: Memo
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Circle()
                    .fill(selected ? Theme.accent : Theme.tickOff)
                    .frame(width: 6, height: 6)
                Text(memo.title)
                    .font(.suit(13, selected ? .bold : .semibold))
                    .foregroundStyle(selected ? Theme.textWhite : Theme.textLightGray)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(
                Capsule().fill(selected ? Theme.pressedTab : (hovering ? Theme.pill : .clear))
            )
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .onHover { hovering = $0 }
        .animation(Motion.ease, value: selected)
        .animation(Motion.ease, value: hovering)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: 쓰기 영역

/// 쓰기 영역. 스크롤을 직접 다루려고 AppKit 글 상자(NSTextView)를 쓴다.
/// 최대 높이에 닿으면 다른 메모장처럼 커서가 있는 줄만큼만 한 줄씩 올라간다.
private struct MemoEditor: View {
    @Binding var text: String
    let onTextHeight: (CGFloat) -> Void

    /// 한글은 조합 중에 글이 아직 비어 있다고 나와서, 안내 문구는 쓰기 영역을 누르면 바로 숨긴다.
    @State private var focused = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            MemoTextView(text: $text, focused: $focused, onTextHeight: onTextHeight)
                .accessibilityLabel("메모 내용")

            if text.isEmpty && !focused {
                Text("여기에 적어 보세요")
                    .font(.suit(15, .semibold))
                    .foregroundStyle(Color(hex: 0x8E8E95))
                    .padding(.leading, 5)
                    .allowsHitTesting(false)
            }
        }
        .padding(.top, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct MemoTextView: NSViewRepresentable {
    @Binding var text: String
    @Binding var focused: Bool
    let onTextHeight: (CGFloat) -> Void

    static let lineSpacing: CGFloat = 4

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        scrollView.verticalScrollElasticity = .none

        let textView = FocusTextView()
        textView.onFocusChange = { [weak coordinator = context.coordinator] in coordinator?.setFocused($0) }
        textView.onScrollRequest = { [weak coordinator = context.coordinator] in coordinator?.keepCaretVisible() }
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.textContainerInset = .zero
        textView.textContainer?.lineFragmentPadding = 5
        textView.textContainer?.widthTracksTextView = true
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)

        let font = NSFont(name: SUITWeight.semibold.postScriptName, size: 15)
            ?? .systemFont(ofSize: 15, weight: .semibold)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = Self.lineSpacing
        textView.font = font
        textView.textColor = .white
        textView.defaultParagraphStyle = paragraph
        textView.typingAttributes = [.font: font, .foregroundColor: NSColor.white, .paragraphStyle: paragraph]
        textView.insertionPointColor = NSColor(Theme.accent)
        textView.string = text

        scrollView.documentView = textView
        context.coordinator.textView = textView
        textView.refreshLinks()
        DispatchQueue.main.async { context.coordinator.reportHeight() }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = context.coordinator.textView,
              !textView.hasMarkedText(), textView.string != text else { return }
        textView.string = text
        (textView as? FocusTextView)?.refreshLinks()
        context.coordinator.reportHeight()
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MemoTextView
        weak var textView: NSTextView?
        private var lastWidth: CGFloat = 0

        init(_ parent: MemoTextView) { self.parent = parent }

        func setFocused(_ value: Bool) {
            DispatchQueue.main.async { self.parent.focused = value }
        }

        func textDidChange(_ notification: Notification) {
            guard let textView else { return }
            parent.text = textView.string
            (textView as? FocusTextView)?.refreshLinks()
            reportHeight()
            keepCaretVisible()
        }

        /// 글 높이 + 한 줄 여유. 패널이 먼저 한 줄 늘어나 있어서, 최대 높이 전에는 스크롤이 생기지 않는다.
        func reportHeight() {
            guard let textView, let layout = textView.layoutManager, let container = textView.textContainer else { return }
            layout.ensureLayout(for: container)
            let lineHeight = layout.defaultLineHeight(for: textView.font ?? .systemFont(ofSize: 15)) + MemoTextView.lineSpacing
            let used = layout.usedRect(for: container).height
            parent.onTextHeight(ceil(max(used, lineHeight) + lineHeight))
        }

        /// 커서가 보이는 곳 밖으로 나가면 모자란 만큼만, 애니메이션 없이 옮긴다(한 줄씩).
        func keepCaretVisible() {
            guard let textView, let layout = textView.layoutManager,
                  let clip = textView.enclosingScrollView?.contentView else { return }
            let location = textView.selectedRange().location
            let glyph = layout.glyphIndexForCharacter(at: min(location, max(0, (textView.string as NSString).length - 1)))
            var caret = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            if location >= (textView.string as NSString).length, layout.extraLineFragmentRect.height > 0 {
                caret = layout.extraLineFragmentRect
            }
            var origin = clip.bounds.origin
            let visible = clip.bounds.height
            if caret.maxY > origin.y + visible {
                origin.y = caret.maxY - visible
            } else if caret.minY < origin.y {
                origin.y = caret.minY
            } else {
                return
            }
            clip.setBoundsOrigin(NSPoint(x: 0, y: max(0, origin.y)))
            textView.enclosingScrollView?.reflectScrolledClipView(clip)
        }
    }
}

/// 누르는 순간을 알려 주는 글 상자(안내 문구를 숨기려고).
private final class FocusTextView: NSTextView {
    var onFocusChange: (Bool) -> Void = { _ in }

    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        if ok { onFocusChange(true) }
        return ok
    }

    override func resignFirstResponder() -> Bool {
        let ok = super.resignFirstResponder()
        if ok { onFocusChange(false) }
        return ok
    }

    var onScrollRequest: () -> Void = {}

    /// 기본 동작은 한 번에 크게 옮기기도 해서, 스크롤은 Coordinator 가 한 줄씩 맡는다.
    override func scrollRangeToVisible(_ range: NSRange) { onScrollRequest() }

    // MARK: 링크

    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    private static let linkColor = NSColor(Theme.clipboard)
    private var links: [(range: NSRange, url: URL)] = []

    /// 글 속 주소를 찾아 파란색 + 밑줄로 보여 준다. 저장되는 글은 그대로 두고 보이는 모양만 바꾼다.
    func refreshLinks() {
        guard let layout = layoutManager else { return }
        let text = string as NSString
        let all = NSRange(location: 0, length: text.length)
        layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: all)
        layout.removeTemporaryAttribute(.underlineStyle, forCharacterRange: all)
        links = (Self.detector?.matches(in: string, range: all) ?? []).compactMap { match in
            guard let url = match.url, ["http", "https"].contains(url.scheme?.lowercased()) else { return nil }
            return (match.range, url)
        }
        for link in links {
            layout.addTemporaryAttributes(
                [.foregroundColor: Self.linkColor, .underlineStyle: NSUnderlineStyle.single.rawValue],
                forCharacterRange: link.range
            )
        }
        refreshLinkToolTips()
    }

    /// 링크에 마우스를 올리면 작은 안내가 뜬다. 줄이 넘어간 링크는 줄마다 영역을 건다.
    private static let linkToolTip: NSString = "Ctrl+클릭하면 링크가 열려요"

    private func refreshLinkToolTips() {
        removeAllToolTips()
        guard let layout = layoutManager, let container = textContainer else { return }
        layout.ensureLayout(for: container)
        let origin = textContainerOrigin
        for link in links {
            let glyphs = layout.glyphRange(forCharacterRange: link.range, actualCharacterRange: nil)
            layout.enumerateEnclosingRects(
                forGlyphRange: glyphs, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0), in: container
            ) { rect, _ in
                self.addToolTip(rect.offsetBy(dx: origin.x, dy: origin.y), owner: Self.linkToolTip, userData: nil)
            }
        }
    }

    /// 폭이 바뀌면 줄바꿈 위치가 달라지므로 안내 영역도 다시 건다.
    override func setFrameSize(_ newSize: NSSize) {
        let widthChanged = newSize.width != frame.width
        super.setFrameSize(newSize)
        if widthChanged, !links.isEmpty { refreshLinkToolTips() }
    }

    private func link(at event: NSEvent) -> URL? {
        guard !links.isEmpty, let layout = layoutManager, let container = textContainer else { return nil }
        var point = convert(event.locationInWindow, from: nil)
        point.x -= textContainerOrigin.x
        point.y -= textContainerOrigin.y
        let glyph = layout.glyphIndex(for: point, in: container)
        guard layout.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container).contains(point) else { return nil }
        let index = layout.characterIndexForGlyph(at: glyph)
        return links.first { NSLocationInRange(index, $0.range) }?.url
    }

    /// Ctrl(또는 ⌘)을 누른 채 링크를 누르면 브라우저로 연다.
    override func mouseDown(with event: NSEvent) {
        if !event.modifierFlags.intersection([.control, .command]).isEmpty, let url = link(at: event) {
            NSWorkspace.shared.open(url)
            return
        }
        super.mouseDown(with: event)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        if event.modifierFlags.contains(.control), link(at: event) != nil { return nil }
        return super.menu(for: event)
    }

    /// 링크 위에서 Ctrl(또는 ⌘)을 누르고 있으면 손가락 모양 커서.
    override func mouseMoved(with event: NSEvent) {
        if !event.modifierFlags.intersection([.control, .command]).isEmpty, link(at: event) != nil {
            NSCursor.pointingHand.set()
        } else {
            super.mouseMoved(with: event)
        }
    }
}

#Preview("메모 · 빈 상태") {
    MemoTabView(store: ShelfStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("preview-memo-empty")))
        .frame(width: 748, height: 194)
        .padding()
        .background(.black)
}

#Preview("메모 · 채운 상태") {
    let store = ShelfStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("preview-memo"))
    let id = store.newMemo()
    store.updateMemo(id, text: "메모 예시\n둘째 줄")
    return MemoTabView(store: store)
        .frame(width: 748, height: 194)
        .padding()
        .background(.black)
}
