import SwiftUI

/// 패널 창 전체. 위쪽 가운데에 노치 모양을 그리고, 접혔을 때는 날개 내용, 펼치면 탭 내용을 넣는다.
struct NotchRootView: View {
    @ObservedObject var model: NotchViewModel
    @ObservedObject var timer: TimerEngine
    /// 언어를 바꾸면 화면 전체를 새로 그린다(루트 locale + id).
    @AppStorage(AppLanguage.storageKey) private var language: AppLanguage = .system

    init(model: NotchViewModel) {
        self.model = model
        self.timer = model.timer
    }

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
                .onTapGesture { model.tapCollapsed() }

            if !model.isExpanded && model.activity != .none {
                CollapsedContentView(
                    activity: model.activity, timer: timer, calendar: model.calendar, music: model.music, slack: model.slack, wingHeight: model.collapsedHeight
                )
                    .frame(width: Metrics.collapsedWidth, height: model.collapsedContentHeight, alignment: .top)
                    .id(activityKey)
                    // 안쪽 내용은 0.45초 뒤 페이드와 확대로 들어온다.
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.8)).animation(Motion.ease.delay(0.45)),
                        removal: .opacity.animation(.easeOut(duration: 0.12))
                    ))
                    .allowsHitTesting(false)
            }

            if model.isExpanded {
                ExpandedPanelView(model: model)
                    .frame(width: Metrics.expandedWidth, height: model.panelHeight, alignment: .top)
                    .mask(shape)
                    .transition(.asymmetric(
                        insertion: .opacity.animation(.easeOut(duration: 0.12)),
                        removal: .opacity.animation(.easeOut(duration: 0.1))
                    ))
            }
        }
        .frame(width: Metrics.windowWidth, height: Metrics.windowHeight, alignment: .top)
        .environment(\.colorScheme, .dark)
        .environment(\.locale, AppLanguage.locale)
        .id(language)
    }

    private var activityKey: String {
        switch model.activity {
        case .none: "none"
        case .music: "music"
        case .slack: "slack"
        case .timerRunning: "timerRunning"
        case .eventSoon: "eventSoon"
        case .timerDone: "timerDone"
        }
    }
}

#Preview("접힘 · 실제 노치") {
    NotchRootView(model: NotchViewModel(geometry: .previewHardware, timer: TimerEngine(), shelf: ShelfStore(), calendar: CalendarStore(), music: NowPlayingService(), slack: SlackWatcher()))
        .background(Color(hex: 0xE9EBEF))
}

#Preview("접힘 · 가상 노치") {
    NotchRootView(model: NotchViewModel(geometry: .previewVirtual, timer: TimerEngine(), shelf: ShelfStore(), calendar: CalendarStore(), music: NowPlayingService(), slack: SlackWatcher()))
        .background(Color(hex: 0xE9EBEF))
}

#Preview("펼침") {
    let model = NotchViewModel(geometry: .previewHardware, timer: TimerEngine(), shelf: ShelfStore(), calendar: CalendarStore(), music: NowPlayingService(), slack: SlackWatcher())
    model.expand()
    return NotchRootView(model: model)
        .background(Color(hex: 0xE9EBEF))
}

extension NotchGeometry {
    static let previewHardware = NotchGeometry(kind: .hardware, centerX: 0, topY: 0, cameraWidth: 220, cameraHeight: 38)
    static let previewVirtual = NotchGeometry(kind: .virtual, centerX: 0, topY: 0, cameraWidth: 0, cameraHeight: 0)
}
