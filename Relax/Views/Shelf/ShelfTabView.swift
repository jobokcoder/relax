import SwiftUI
import UniformTypeIdentifiers

/// 보관함 탭 (개발 지시문 3-5): 임시 보관(노랑) · 복사 기록(파랑) · 빠른 메모(강조색), 같은 폭 3칸.
struct ShelfTabView: View {
    @ObservedObject var store: ShelfStore

    var body: some View {
        HStack(spacing: Metrics.cardGap) {
            FilesCard(store: store)
                .modifier(RiseIn(index: 0))
            ClipsCard(store: store)
                .modifier(RiseIn(index: 1))
            MemoCard(store: store)
                .modifier(RiseIn(index: 2))
        }
    }
}

// MARK: 카드 틀

/// 카드 틀: 머리(색 원 30 + 제목 15/800) + 줄들
private struct ShelfCard<Content: View>: View {
    let title: String
    let symbol: String
    let color: Color
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(color))
                Text(title)
                    .font(.suit(15, .extrabold))
            }
            .frame(height: 30)
            .padding(.leading, 2)
            content
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(CardBackground())
    }
}

/// 알약 줄 (높이 38, #232326, 마우스를 올리면 조금 밝게)
private struct PillRow<Content: View>: View {
    var fill: Color? = nil
    @ViewBuilder let content: Content
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) { content }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 38)
            .background(
                Capsule()
                    .fill(fill ?? (hovering ? Color(hex: 0x2C2C30) : Theme.pill))
                    .overlay(alignment: .top) {
                        Capsule().strokeBorder(.white.opacity(0.04), lineWidth: 0.5)
                    }
            )
            .contentShape(Capsule())
            .onHover { hovering = $0 }
            .animation(Motion.ease, value: hovering)
    }
}

/// 빈 상태 한 줄 (3-11)
private struct EmptyLine: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.suit(13, .semibold))
            .foregroundStyle(Theme.textGray)
            .padding(.leading, 6)
            .padding(.top, 2)
    }
}

// MARK: 임시 보관

private struct FilesCard: View {
    @ObservedObject var store: ShelfStore

    var body: some View {
        ShelfCard(title: "임시 보관", symbol: "doc.fill", color: Theme.file) {
            if store.files.isEmpty {
                EmptyLine(text: "파일을 노치로 끌어 오세요")
            }
            ForEach(store.files.prefix(3)) { file in
                FileRow(file: file, store: store)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(Motion.ease, value: store.files)
    }
}

/// 파일 줄: 밖으로 끌어 꺼낸다(복사본이 그대로 남음). 오른쪽 클릭으로 빼기 · Finder 에서 보기.
private struct FileRow: View {
    let file: ShelfFile
    let store: ShelfStore

    var body: some View {
        PillRow {
            Image(systemName: file.isFolder ? "folder" : "doc")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.file)
            Text(file.name)
                .font(.suit(14, .semibold))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        // 두 번 누르면 기본 앱으로 연다.
        .onTapGesture(count: 2) { store.open(file) }
        .onDrag {
            ShelfStore.isDraggingOut = true
            let provider = NSItemProvider(contentsOf: store.url(of: file)) ?? NSItemProvider()
            // 이름을 주지 않으면 받는 쪽이 임의 이름으로 저장한다.
            provider.suggestedName = file.name.precomposedStringWithCanonicalMapping
            return provider
        }
        .contextMenu {
            Button("열기") { store.open(file) }
            Button("Finder에서 보기") { store.revealInFinder(file) }
            Button("보관함에서 빼기", role: .destructive) { store.remove(file) }
        }
        .help("두 번 누르면 열고, 밖으로 끌면 꺼내요")
        .accessibilityLabel("파일 \(file.name)")
    }
}

// MARK: 복사 기록

private struct ClipsCard: View {
    @ObservedObject var store: ShelfStore

    var body: some View {
        ShelfCard(title: "복사 기록", symbol: "list.clipboard.fill", color: Theme.clipboard) {
            if store.clips.isEmpty {
                EmptyLine(text: "복사하면 여기에 쌓여요")
            }
            ForEach(store.clips) { clip in
                let done = store.recopiedID == clip.id
                Button { store.recopy(clip) } label: {
                    PillRow(fill: done ? Theme.clipboard : nil) {
                        ClipLeading(clip: clip, done: done)
                        Text(done ? "다시 복사했어요" : clip.title)
                            .font(.suit(14, .semibold))
                            .foregroundStyle(done ? Color.black : Theme.textWhite)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: done ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 12, weight: done ? .heavy : .semibold))
                            .foregroundStyle(done ? Color.black : Theme.clipboard)
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .animation(Motion.ease, value: done)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("\(clip.title) 다시 복사")
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(Motion.ease, value: store.clips)
    }
}

/// 이미지는 작은 미리보기, 파일은 파일 아이콘. 텍스트는 없음.
private struct ClipLeading: View {
    let clip: ClipItem
    let done: Bool

    var body: some View {
        switch clip.content {
        case .text:
            EmptyView()
        case .image:
            if let thumbnail = clip.thumbnail {
                Image(nsImage: thumbnail)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 24, height: 24)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .padding(.leading, -6)
            }
        case let .files(urls):
            Image(systemName: urls.count > 1 ? "doc.on.doc.fill" : (urls[0].hasDirectoryPath ? "folder" : "doc"))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(done ? Color.black : Theme.clipboard)
        }
    }
}

// MARK: 빠른 메모

private struct MemoCard: View {
    @ObservedObject var store: ShelfStore
    @State private var draft = ""

    var body: some View {
        ShelfCard(title: "빠른 메모", symbol: "pencil", color: Theme.accent) {
            // 입력칸은 늘 열려 있다. Enter 또는 강조색 원 버튼으로 저장.
            HStack(spacing: 0) {
                TextField("", text: $draft, prompt: Text("한 줄 메모").foregroundStyle(Color(hex: 0x8E8E95)))
                    .textFieldStyle(.plain)
                    .font(.suit(14, .semibold))
                    .padding(.leading, 16)
                    .onSubmit(save)
                    .accessibilityLabel("한 줄 메모")
                Button(action: save) {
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

            if store.memos.isEmpty {
                EmptyLine(text: "적은 메모가 여기 남아요")
            }
            ForEach(store.memos.prefix(2)) { memo in
                PillRow {
                    Circle().fill(Theme.accent).frame(width: 6, height: 6)
                    Text(memo.text)
                        .font(.suit(14, .semibold))
                        .lineLimit(1)
                }
                .contextMenu {
                    Button("복사") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(memo.text, forType: .string)
                    }
                    Button("지우기", role: .destructive) { store.removeMemo(memo) }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(Motion.ease, value: store.memos)
    }

    private func save() {
        store.addMemo(draft)
        draft = ""
    }
}

#Preview("보관함 · 빈 상태") {
    ShelfTabView(store: ShelfStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("preview-empty")))
        .frame(width: 748, height: 194)
        .padding()
        .background(.black)
}

#Preview("보관함 · 채운 상태") {
    let store = ShelfStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("preview-filled"))
    store.addClip("복사한 글 예시")
    store.addMemo("메모 예시")
    return ShelfTabView(store: store)
        .frame(width: 748, height: 194)
        .padding()
        .background(.black)
}
