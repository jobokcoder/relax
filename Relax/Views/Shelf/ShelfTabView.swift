import SwiftUI
import UniformTypeIdentifiers

/// 보관함 탭 (개발 지시문 3-5): 임시 보관(노랑) · 복사 기록(파랑), 같은 폭 2칸.
/// 빠른 메모는 사용자 요청으로 따로 '메모' 탭이 되었다(MemoTabView).
struct ShelfTabView: View {
    @ObservedObject var store: ShelfStore

    var body: some View {
        HStack(spacing: Metrics.cardGap) {
            FilesCard(store: store)
                .modifier(RiseIn(index: 0))
            ClipsCard(store: store)
                .modifier(RiseIn(index: 1))
        }
    }
}

// MARK: 카드 틀

/// 카드 틀: 머리(색 원 30 + 제목 15/800) + 줄들
struct ShelfCard<Content: View>: View {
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
struct PillRow<Content: View>: View {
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
struct EmptyLine: View {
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
        ShelfCard(title: L("임시 보관"), symbol: "doc.fill", color: Theme.file) {
            if store.files.isEmpty {
                EmptyLine(text: L("파일을 노치로 끌어 오세요"))
            }
            ForEach(store.files.prefix(3)) { file in
                FileRow(file: file, store: store)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(Motion.ease, value: store.files)
    }
}

/// 파일 줄: 밖으로 끌어 꺼낸다. 복사 설정이면 보관함에 남고, 이동 설정이면 꺼낸 파일은 보관함에서 빠진다.
/// 두 번 누르면 열기, 오른쪽 클릭으로 빼기 · Finder 에서 보기.
private struct FileRow: View {
    let file: ShelfFile
    let store: ShelfStore
    @State private var anchor = DragOutAnchorView()
    @State private var dragging = false

    var body: some View {
        PillRow {
            Image(systemName: file.isFolder ? "folder" : "doc")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.file)
            Text(file.name)
                .font(.suit(14, .semibold))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
            RemoveButton(label: L("\(file.name) 보관함에서 빼기")) { store.remove(file) }
        }
        .background(DragOutAnchor(anchor: anchor))
        // 두 번 누르면 기본 앱으로 연다.
        .onTapGesture(count: 2) { store.open(file) }
        .gesture(
            DragGesture(minimumDistance: 3)
                .onChanged { _ in startDrag() }
                .onEnded { _ in dragging = false }
        )
        .contextMenu {
            Button("열기") { store.open(file) }
            Button("Finder에서 보기") { store.revealInFinder(file) }
            Button("보관함에서 빼기", role: .destructive) { store.remove(file) }
        }
        .help(ShelfAddMode.saved == .move ? L("두 번 누르면 열고, 밖으로 끌면 옮겨져요") : L("두 번 누르면 열고, 밖으로 끌면 꺼내요"))
        .accessibilityLabel("파일 \(file.name)")
    }

    private func startDrag() {
        guard !dragging else { return }
        dragging = true
        let mode = ShelfAddMode.saved
        anchor.allowed = mode == .move ? [.move, .copy, .generic] : .copy
        let file = file, store = store
        anchor.onEnded = { operation in
            store.finishDragOut(file, operation: operation, mode: mode)
        }
        ShelfStore.isDraggingOut = true
        if !anchor.begin(url: store.url(of: file)) {
            ShelfStore.isDraggingOut = false
            dragging = false
        }
    }
}

// MARK: 복사 기록

private struct ClipsCard: View {
    @ObservedObject var store: ShelfStore

    var body: some View {
        ShelfCard(title: L("복사 기록"), symbol: "list.clipboard.fill", color: Theme.clipboard) {
            if store.clips.isEmpty {
                EmptyLine(text: L("복사하면 여기에 쌓여요"))
            }
            ForEach(store.clips) { clip in
                let done = store.recopiedID == clip.id
                // 줄을 누르면 다시 복사, 오른쪽 X 는 기록에서 지우기(두 버튼을 나란히)
                PillRow(fill: done ? Theme.clipboard : nil) {
                    Button { store.recopy(clip) } label: {
                        HStack(spacing: 10) {
                            ClipLeading(clip: clip, done: done)
                            Text(done ? L("다시 복사했어요") : clip.title)
                                .font(.suit(14, .semibold))
                                .foregroundStyle(done ? Color.black : Theme.textWhite)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("\(clip.title) 다시 복사")
                    if done {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .heavy))
                            .foregroundStyle(Color.black)
                            .frame(width: 22, height: 22)
                            .transition(.scale.combined(with: .opacity))
                    } else {
                        RemoveButton(label: L("\(clip.title) 기록에서 지우기")) { store.removeClip(clip) }
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .animation(Motion.ease, value: done)
                .help("누르면 다시 복사해요")
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(Motion.ease, value: store.clips)
    }
}

/// 줄 오른쪽 X(22pt 원): 마우스를 올리면 밝아진다.
private struct RemoveButton: View {
    let label: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 9, weight: .heavy))
                .foregroundStyle(hovering ? Theme.textWhite : Theme.textGray)
                .frame(width: 22, height: 22)
                .background(Circle().fill(hovering ? Theme.pressedTab : Color.clear))
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .onHover { hovering = $0 }
        .animation(Motion.ease, value: hovering)
        .padding(.trailing, -6)
        .accessibilityLabel(label)
    }
}

/// 왼쪽 아이콘: 글은 글 아이콘, 이미지는 작은 미리보기, 파일은 파일 아이콘.
private struct ClipLeading: View {
    let clip: ClipItem
    let done: Bool

    var body: some View {
        switch clip.content {
        case .text:
            Image(systemName: "text.alignleft")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(done ? Color.black : Theme.clipboard)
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

#Preview("보관함 · 빈 상태") {
    ShelfTabView(store: ShelfStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("preview-empty")))
        .frame(width: 748, height: 194)
        .padding()
        .background(.black)
}

#Preview("보관함 · 채운 상태") {
    let store = ShelfStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("preview-filled"))
    store.addClip("복사한 글 예시")
    return ShelfTabView(store: store)
        .frame(width: 748, height: 194)
        .padding()
        .background(.black)
}
