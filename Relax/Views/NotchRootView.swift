import SwiftUI

/// 패널 창 전체. 위쪽 가운데에 노치 모양을 그리고, 펼치면 안에 탭 내용을 넣는다.
struct NotchRootView: View {
    @ObservedObject var model: NotchViewModel

    private var shape: NotchShape {
        NotchShape(
            width: model.shapeWidth,
            height: model.shapeHeight,
            bottomRadius: model.bottomRadius,
            shoulderRadius: model.shoulderRadius
        )
    }

    var body: some View {
        ZStack(alignment: .top) {
            shape
                .fill(Theme.panel)
                // 패널 그림자: 아래로 넓고 부드럽게 (y 36, blur 60)
                .shadow(color: .black.opacity(model.isExpanded ? 0.5 : 0), radius: 30, x: 0, y: 36)
                .contentShape(shape)
                .onTapGesture { model.expand() }

            if model.isExpanded {
                ExpandedPanelView(model: model)
                    .frame(width: Metrics.expandedWidth, height: model.tab.panelHeight, alignment: .top)
                    .mask(shape)
                    .transition(.asymmetric(
                        insertion: .opacity.animation(.easeOut(duration: 0.12)),
                        removal: .opacity.animation(.easeOut(duration: 0.1))
                    ))
            }
        }
        .frame(width: Metrics.windowWidth, height: Metrics.windowHeight, alignment: .top)
        .environment(\.colorScheme, .dark)
    }
}

#Preview("접힘 · 실제 노치") {
    NotchRootView(model: NotchViewModel(geometry: .previewHardware))
        .background(Color(hex: 0xE9EBEF))
}

#Preview("접힘 · 가상 노치") {
    NotchRootView(model: NotchViewModel(geometry: .previewVirtual))
        .background(Color(hex: 0xE9EBEF))
}

#Preview("펼침") {
    let model = NotchViewModel(geometry: .previewHardware)
    model.expand()
    return NotchRootView(model: model)
        .background(Color(hex: 0xE9EBEF))
}

extension NotchGeometry {
    static let previewHardware = NotchGeometry(kind: .hardware, centerX: 0, topY: 0, cameraWidth: 220, cameraHeight: 38)
    static let previewVirtual = NotchGeometry(kind: .virtual, centerX: 0, topY: 0, cameraWidth: 0, cameraHeight: 0)
}
