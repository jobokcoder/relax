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

private struct MemoEditor: View {
    @Binding var text: String
    let onTextHeight: (CGFloat) -> Void

    private let font = Font.suit(15, .semibold)
    /// 한글은 조합 중에 글이 아직 비어 있다고 나와서, 안내 문구는 쓰기 영역을 누르면 바로 숨긴다.
    @FocusState private var focused: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: $text)
                .focused($focused)
                .font(font)
                .lineSpacing(4)
                .scrollContentBackground(.hidden)
                .scrollIndicators(.never)
                .background(.clear)
                .foregroundStyle(Theme.textWhite)
                .tint(Theme.accent)
                .accessibilityLabel("메모 내용")

            if text.isEmpty && !focused {
                Text("여기에 적어 보세요")
                    .font(font)
                    .foregroundStyle(Color(hex: 0x8E8E95))
                    .padding(.leading, 5)
                    .allowsHitTesting(false)
            }
        }
        .padding(.top, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // 글 높이 재기: 같은 글꼴의 보이지 않는 글.
        // 배경에 두어야 쓰기 영역 크기에 끼어들지 않는다(안에 두면 쓰기 영역이 글만큼 커져서
        // 최대 높이를 넘으면 커서가 아래로 숨고 스크롤도 안 됐다).
        .background(alignment: .topLeading) {
            Text(text.isEmpty ? " " : text + "\n")
                .font(font)
                .lineSpacing(4)
                .padding(.horizontal, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .hidden()
                .background(
                    GeometryReader { proxy in
                        Color.clear
                            .onAppear { onTextHeight(proxy.size.height) }
                            .onChange(of: proxy.size.height) { _, height in onTextHeight(height) }
                    }
                )
                .allowsHitTesting(false)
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
