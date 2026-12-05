import SwiftUI

/// 메모 탭: 넓은 카드 하나에 한 줄 입력칸 + 메모 알약(2열, 넘치면 스크롤).
/// 누르면 복사되고 1.2초 동안 강조색으로 "복사했어요". 오른쪽 클릭으로 지우기.
struct MemoTabView: View {
    @ObservedObject var store: ShelfStore
    @State private var draft = ""
    @State private var copiedID: UUID?

    private let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        ShelfCard(title: "메모", symbol: "pencil", color: Theme.accent) {
            MemoInput(draft: $draft, onSave: save)

            if store.memos.isEmpty {
                EmptyLine(text: "적은 메모가 여기 남아요")
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(store.memos) { memo in
                            MemoPill(memo: memo, copied: copiedID == memo.id) { copy(memo) }
                                .contextMenu {
                                    Button("복사") { copy(memo) }
                                    Button("지우기", role: .destructive) { store.removeMemo(memo) }
                                }
                                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                        }
                    }
                }
            }
        }
        .animation(Motion.ease, value: store.memos)
        .modifier(RiseIn(index: 0))
    }

    private func save() {
        store.addMemo(draft)
        draft = ""
    }

    private func copy(_ memo: Memo) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(memo.text, forType: .string)
        copiedID = memo.id
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            if copiedID == memo.id { copiedID = nil }
        }
    }
}

/// 한 줄 입력칸: 오른쪽 끝에 강조색 원 저장 버튼. Enter 로도 저장.
private struct MemoInput: View {
    @Binding var draft: String
    let onSave: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            TextField("", text: $draft, prompt: Text("한 줄 메모").foregroundStyle(Color(hex: 0x8E8E95)))
                .textFieldStyle(.plain)
                .font(.suit(14, .semibold))
                .padding(.leading, 16)
                .onSubmit(onSave)
                .accessibilityLabel("한 줄 메모")
            Button(action: onSave) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(.black)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Theme.accent))
                    .shadow(color: Theme.accent.opacity(0.7), radius: 6, y: 6)
                    .contentShape(Circle())
            }
            .buttonStyle(PressableStyle())
            .padding(.trailing, 3)
            .accessibilityLabel("메모 저장")
        }
        .frame(height: 38)
        .background(
            Capsule()
                .fill(Color(hex: 0x0C0C0D))
                .overlay(Capsule().strokeBorder(Theme.pressedTab, lineWidth: 1.5))
        )
    }
}

private struct MemoPill: View {
    let memo: Memo
    let copied: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            PillRow(fill: copied ? Theme.accent : nil) {
                if copied {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(.black)
                } else {
                    Circle().fill(Theme.accent).frame(width: 6, height: 6)
                }
                Text(copied ? "복사했어요" : memo.text)
                    .font(.suit(14, .semibold))
                    .foregroundStyle(copied ? Color.black : Theme.textWhite)
                    .lineLimit(1)
            }
            .animation(Motion.ease, value: copied)
        }
        .buttonStyle(PressableStyle())
        .help(memo.text)
        .accessibilityLabel("\(memo.text) 복사")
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
    ["메모 예시 하나", "메모 예시 둘", "메모 예시 셋"].forEach(store.addMemo)
    return MemoTabView(store: store)
        .frame(width: 748, height: 194)
        .padding()
        .background(.black)
}
