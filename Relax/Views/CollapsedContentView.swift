import SwiftUI

/// 접힌 노치 안쪽 내용. 가운데(카메라 자리)는 비우고 왼쪽 · 오른쪽 날개에만 둔다.
struct CollapsedContentView: View {
    let activity: CollapsedActivity
    @ObservedObject var timer: TimerEngine
    @ObservedObject var calendar: CalendarStore
    @ObservedObject var music: NowPlayingService
    @ObservedObject var slack: SlackWatcher
    /// 날개 줄 높이(카메라 노치 높이와 같음)
    var wingHeight: CGFloat = Metrics.collapsedHeight

    private var slackStyle: SlackDisplayStyle { SlackDisplayStyle.current }
    /// 지금 알림을 보낸 앱의 이름 · 색 · 아이콘
    private var noticeLook: NoticeApp.Look {
        NoticeApp.look(for: slack.showing?.bundleID ?? SlackWatcher.slackBundleID)
    }
    /// 아래로 내려온 알림(일정 · Slack 기본 · 자세히 · 흐르는 글)
    private var isTall: Bool {
        activity == .eventSoon || (activity == .slack && slackStyle.collapsedHeight != nil)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                left
                Spacer(minLength: 0)
                right
            }
            .padding(.leading, isTall ? 16 : 12)
            .padding(.trailing, activity == .timerDone ? 8 : (isTall ? 16 : 12))
            .frame(height: wingHeight)

            // 두 줄 알림: 카메라 아래 줄에 제목
            if activity == .eventSoon, let event = calendar.soonEvent {
                Text(event.title)
                    .font(.suit(13, .bold))
                    .foregroundStyle(Theme.textWhite)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, 24)
                    .padding(.top, 2)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            // Slack: 모양은 설정(SlackDisplayStyle)에 따라 다르다. 아래 가장자리 보라 줄이 5초 동안 줄어든다.
            if activity == .slack, let message = slack.showing {
                SlackBody(message: message, style: slackStyle)
                    .padding(.top, 2)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        // 보라 줄은 글과 따로, 노치 맨 아래 가장자리에 둔다.
        .overlay(alignment: .bottom) {
            if activity == .slack, let message = slack.showing {
                SlackCountdownLine(id: message.id, color: noticeLook.color)
                    .padding(.horizontal, slackStyle == .minimal ? 30 : 40)
                    .padding(.bottom, slackStyle == .minimal ? 2 : 5)
            }
        }
    }

    @ViewBuilder private var left: some View {
        switch activity {
        case .timerRunning:
            // 눈금 12개, 남은 만큼 강조색
            TickRow(count: 12, lit: timer.collapsedTicksOn)
        case .timerDone:
            TickRow(count: 8, lit: 8)
        case .slack:
            // 알림을 보낸 앱의 실제 아이콘
            if let icon = noticeLook.icon {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: "bell.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(noticeLook.color))
                    .accessibilityHidden(true)
            }
        case .music:
            AlbumArt(image: music.artwork, size: 22, radius: 7)
        case .eventSoon:
            Image(systemName: "calendar")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Theme.clipboard))
                .accessibilityHidden(true)
        default:
            EmptyView()
        }
    }

    @ViewBuilder private var right: some View {
        switch activity {
        case .timerRunning:
            Text(String(format: "%02d:%02d", timer.remain / 60, timer.remain % 60))
                .font(.suit(15, .extrabold))
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
                .animation(Motion.ease, value: timer.remain)
                .foregroundStyle(Theme.accent)
                .accessibilityLabel("타이머 남은 시간")
        case .timerDone:
            Text("끝")
                .font(.suit(13, .extrabold))
                .foregroundStyle(.black)
                .padding(.horizontal, 12)
                .frame(height: 22)
                .background(Capsule().fill(Theme.accent))
                .accessibilityLabel("타이머 끝, 누르면 타이머 탭")
        case .slack:
            // '간단히'는 글 줄이 없으니 오른쪽 날개에 보낸 사람 이름을 둔다.
            Text(slackStyle == .minimal ? (slack.showing?.sender ?? noticeLook.name) : noticeLook.name)
                .font(.suit(12, .bold))
                .foregroundStyle(noticeLook.color)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: 84, alignment: .trailing)
                .accessibilityLabel("\(noticeLook.name) 알림, 누르면 \(noticeLook.name) 열림")
        case let .music(playing):
            EqualizerBars(count: 4, playing: playing, barWidth: 3, spacing: 3, minHeight: 4, maxHeight: 16, idleHeight: 4)
                .accessibilityLabel(playing ? L("음악 재생 중") : L("음악 일시정지"))
        case .eventSoon:
            if let event = calendar.soonEvent {
                Text("\(calendar.minutesUntil(event))분 뒤")
                    .font(.suit(13, .bold))
                    .foregroundStyle(Theme.clipboard)
                    .contentTransition(.numericText(countsDown: true))
                    .animation(Motion.ease, value: calendar.minutesUntil(event))
                    .accessibilityLabel("\(calendar.minutesUntil(event))분 뒤 \(event.title)")
            }
        default:
            EmptyView()
        }
    }
}

private struct TickRow: View {
    let count: Int
    let lit: Int

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<count, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(index < lit ? Theme.accent : Theme.switchOff)
                    .frame(width: 3, height: 14)
            }
        }
        .animation(Motion.ease, value: lit)
        .accessibilityHidden(true)
    }
}

/// 알림 아래 앱 색 줄(Slack 은 보라): 5초 동안 왼쪽으로 줄어든다.
private struct SlackCountdownLine: View {
    let id: Int64
    let color: Color
    @State private var remaining: CGFloat = 1

    var body: some View {
        Capsule()
            .fill(color)
            .frame(height: 3)
            .scaleEffect(x: remaining, y: 1, anchor: .leading)
            .onAppear { start() }
            .onChange(of: id) { _, _ in start() }
            .accessibilityHidden(true)
    }

    private func start() {
        remaining = 1
        // 내용이 0.45초 뒤에 들어오므로 그만큼 빼고 줄인다.
        withAnimation(.linear(duration: SlackWatcher.showDuration - 0.45)) { remaining = 0 }
    }
}

/// Slack 알림의 아래 글. 모양에 따라 한 줄 · 세 줄 · 흐르는 한 줄 · 없음.
private struct SlackBody: View {
    let message: SlackMessage
    let style: SlackDisplayStyle

    private var oneLine: Text {
        Text(message.sender).font(.suit(13, .bold)).foregroundColor(Theme.textWhite)
            + Text(message.text.isEmpty ? "" : " · " + message.text)
                .font(.suit(13, .medium)).foregroundColor(Theme.textLightGray)
    }

    var body: some View {
        switch style {
        case .basic:
            oneLine
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.horizontal, 24)
        case .detailed:
            VStack(spacing: 3) {
                Text(message.sender)
                    .font(.suit(13, .bold))
                    .foregroundStyle(Theme.textWhite)
                    .lineLimit(1)
                Text(message.body.isEmpty ? message.text : message.body)
                    .font(.suit(12, .medium))
                    .foregroundStyle(Theme.textLightGray)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .lineSpacing(1)
            }
            .padding(.horizontal, 26)
        case .marquee:
            MarqueeLine(text: oneLine, key: message.id)
                .padding(.horizontal, 20)
        case .minimal:
            EmptyView()
        }
    }
}

/// 넘치면 전광판처럼 왼쪽으로 천천히 흐르는 한 줄. 넘치지 않으면 가운데에 가만히 둔다.
private struct MarqueeLine: View {
    let text: Text
    let key: Int64

    /// 초당 흐르는 거리 · 처음 멈춰 있는 시간 · 반복 사이 간격
    private let speed: Double = 45
    private let startDelay: Double = 0.6
    private let gap: CGFloat = 40

    @State private var textWidth: CGFloat = 0
    @State private var start = Date()

    var body: some View {
        GeometryReader { proxy in
            let overflow = textWidth > proxy.size.width
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !overflow || Motion.reduceMotion)) { context in
                let elapsed = max(0, context.date.timeIntervalSince(start) - startDelay)
                let cycle = textWidth + gap
                let offset = overflow && !Motion.reduceMotion
                    ? -CGFloat((elapsed * speed).truncatingRemainder(dividingBy: Double(max(cycle, 1))))
                    : 0
                HStack(spacing: gap) {
                    measured
                    if overflow { text.fixedSize() }
                }
                .offset(x: offset)
                .frame(width: proxy.size.width, alignment: overflow ? .leading : .center)
            }
            .clipped()
            // 양 끝을 흐리게 해서 글이 스르르 들어오고 나간다.
            .mask {
                if overflow {
                    LinearGradient(
                        stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.08),
                                .init(color: .black, location: 0.92), .init(color: .clear, location: 1)],
                        startPoint: .leading, endPoint: .trailing
                    )
                } else {
                    Rectangle()
                }
            }
        }
        .frame(height: 18)
        .onChange(of: key) { _, _ in start = Date() }
    }

    private var measured: some View {
        text
            .fixedSize()
            .background(GeometryReader { inner in
                Color.clear
                    .onAppear { textWidth = inner.size.width }
                    .onChange(of: inner.size.width) { _, width in textWidth = width }
            })
    }
}
