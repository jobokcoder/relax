import SwiftUI

/// 홈 음악 카드 (개발 지시문 3-3). 곡이 없으면 빈 상태(3-11).
struct MusicCard: View {
    @ObservedObject var music: NowPlayingService

    var body: some View {
        if let current = music.current {
            MusicPlayerCard(music: music, current: current)
        } else {
            MusicEmptyCard(music: music)
        }
    }
}

private struct MusicPlayerCard: View {
    @ObservedObject var music: NowPlayingService
    let current: NowPlaying

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                AlbumArt(image: music.artwork, size: 92, radius: 24)
                    .shadow(color: .black.opacity(0.95), radius: 13, y: 14)
                    .overlay(alignment: .bottomTrailing) {
                        // 작은 검정 원 배지(34, 카드색 3pt 테두리) 안의 막대 3개
                        EqualizerBars(count: 3, playing: current.isPlaying, barWidth: 3, minHeight: 4, maxHeight: 14, idleHeight: 6)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(.black))
                            .overlay(Circle().strokeBorder(Theme.card, lineWidth: 3).padding(-3))
                            .offset(x: 8, y: 8)
                    }
                VStack(alignment: .leading, spacing: 4) {
                    Text(current.title)
                        .font(.suit(20, .extrabold))
                        .tracking(-0.4)
                        .lineLimit(1)
                    Text(current.artist.isEmpty ? (current.appName ?? "") : current.artist)
                        .font(.suit(14, .medium))
                        .foregroundStyle(Theme.textGray)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 14) {
                ProgressWave(music: music, current: current)
                Button { music.send(.toggle) } label: {
                    Image(systemName: current.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.black)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 46, height: 46)
                        .background(Circle().fill(.white))
                        .shadow(color: .white.opacity(0.35), radius: 12, y: 10)
                        .contentShape(Circle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(current.isPlaying ? L("일시정지") : L("재생"))
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(CardBackground())
        .contextMenu {
            Button("이전 곡") { music.send(.previous) }
            Button("다음 곡") { music.send(.next) }
            Button("\(current.appName ?? L("재생 앱")) 열기") { music.openPlayerApp() }
        }
    }
}

/// 재생 위치: 현재 시간 · 파형 막대 · 전체 길이.
/// 막대는 곡마다 다른 높낮이(곡 제목으로 정함)로 폭을 꽉 채우고, 재생한 만큼 강조색으로 칠한다.
/// 막대를 누르거나 끌면 그 위치로 옮긴다.
private struct ProgressWave: View {
    @ObservedObject var music: NowPlayingService
    let current: NowPlaying

    /// 끄는 중인 위치(0~1). 끄는 동안에는 이 값을 보여 준다.
    @State private var scrub: Double?
    @State private var hovering = false

    static let barWidth: CGFloat = 3
    static let barGap: CGFloat = 3
    /// 주황색 끝이 번지는 폭
    static let fillEdge: CGFloat = 10

    var body: some View {
        // 재생 중에는 매 프레임(30fps) 다시 그려서 주황색이 물 차오르듯 매끄럽게 늘어난다.
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !current.isPlaying && scrub == nil)) { context in
            let duration = current.duration
            let played = scrub ?? current.progress(at: context.date) ?? 0
            let position = scrub.map { $0 * (duration ?? 0) } ?? current.position(at: context.date)
            HStack(spacing: 10) {
                TimeLabel(seconds: position, highlighted: scrub != nil)
                GeometryReader { proxy in
                    let count = max(1, Int((proxy.size.width + Self.barGap) / (Self.barWidth + Self.barGap)))
                    let heights = Self.heights(count: count, seed: current.title + current.artist)
                    // 막대 전체 폭(남는 오른쪽 여백 제외)에서 재생한 만큼만 주황 막대를 보여 준다.
                    let barsWidth = CGFloat(count) * (Self.barWidth + Self.barGap) - Self.barGap
                    ZStack(alignment: .leading) {
                        bars(heights, color: Color(hex: hovering ? 0x45454B : 0x38383D))
                        bars(heights, color: Theme.accent)
                            .mask(alignment: .leading) {
                                // 끝을 칼같이 자르지 않고 그라데이션으로 번지게 해서, 점 단위로 늘어나도 매끄럽게 보인다.
                                HStack(spacing: 0) {
                                    Rectangle()
                                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                                        .frame(width: Self.fillEdge)
                                }
                                .frame(width: barsWidth * CGFloat(min(1, max(0, played))) + Self.fillEdge)
                                .offset(x: -Self.fillEdge / 2)
                            }
                            .opacity(played > 0 ? 1 : 0)
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .leading)
                    .contentShape(Rectangle())
                    .gesture(duration == nil ? nil : seekGesture(width: barsWidth))
                }
                .frame(height: 26)
                .onHover { hovering = $0 && duration != nil }
                .animation(Motion.ease, value: hovering)
                TimeLabel(seconds: duration, highlighted: false)
            }
            .accessibilityElement()
            .accessibilityLabel("재생 위치")
            .accessibilityValue("\(TimeLabel.text(position)) / \(TimeLabel.text(duration))")
            .accessibilityAdjustableAction { direction in
                guard let duration else { return }
                let step: TimeInterval = direction == .increment ? 10 : -10
                music.seek(to: min(duration, max(0, current.position(at: Date()) + step)))
            }
        }
    }

    private func bars(_ heights: [CGFloat], color: Color) -> some View {
        HStack(alignment: .center, spacing: Self.barGap) {
            ForEach(heights.indices, id: \.self) { index in
                RoundedRectangle(cornerRadius: Self.barWidth / 2)
                    .fill(color)
                    .frame(width: Self.barWidth, height: heights[index])
            }
        }
    }

    private func seekGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                scrub = min(1, max(0, value.location.x / max(width, 1)))
            }
            .onEnded { value in
                let fraction = min(1, max(0, value.location.x / max(width, 1)))
                if let duration = current.duration { music.seek(to: fraction * duration) }
                scrub = nil
            }
    }

    /// 곡마다 같은 모양이 나오는 파형 높이(6~26). 이웃 막대와 섞어 부드럽게 만든다.
    static func heights(count: Int, seed: String) -> [CGFloat] {
        var state = seed.unicodeScalars.reduce(UInt64(1469598103934665603)) { ($0 ^ UInt64($1.value)) &* 1099511628211 }
        var raw: [Double] = (0..<count).map { _ in
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double((state >> 33) % 1000) / 1000
        }
        // 가운데가 조금 높은 노래 같은 윤곽
        raw = raw.enumerated().map { index, value in
            let x = Double(index) / Double(max(1, count - 1))
            let envelope = 0.55 + 0.45 * sin(x * .pi)
            return value * envelope
        }
        return raw.indices.map { index in
            let left = raw[max(0, index - 1)]
            let right = raw[min(raw.count - 1, index + 1)]
            let smooth = (left + raw[index] * 2 + right) / 4
            return 6 + CGFloat(smooth) * 20
        }
    }
}

/// "1:23" 같은 시간 글자(길이를 모르면 "-:--")
private struct TimeLabel: View {
    let seconds: TimeInterval?
    let highlighted: Bool

    var body: some View {
        Text(Self.text(seconds))
            .font(.suit(12, .bold))
            .monospacedDigit()
            .foregroundStyle(highlighted ? Theme.accent : Theme.textGray)
            .frame(minWidth: 32)
            .animation(Motion.ease, value: highlighted)
    }

    static func text(_ seconds: TimeInterval?) -> String {
        guard let seconds, seconds.isFinite else { return "-:--" }
        let total = Int(seconds.rounded(.down))
        return total >= 3600
            ? String(format: "%d:%02d:%02d", total / 3600, total / 60 % 60, total % 60)
            : String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// 음악 없음(3-11): 회색 원 음악 아이콘, 안내, "음악 앱 열기"
private struct MusicEmptyCard: View {
    let music: NowPlayingService

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "music.note")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color(hex: 0x8E8E95))
                .frame(width: 52, height: 52)
                .background(Circle().fill(Theme.pill))
            Text("재생 중인 음악이 없어요")
                .font(.suit(16, .bold))
                .foregroundStyle(Color(hex: 0xE6E6EA))
            Button { music.openPlayerApp() } label: {
                Text("음악 앱 열기")
                    .font(.suit(13, .bold))
                    .padding(.horizontal, 18)
                    .frame(height: 36)
                    .background(Capsule().fill(Theme.subCircle))
                    .contentShape(Capsule())
            }
            .buttonStyle(PressableStyle())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CardBackground())
    }
}

// MARK: 공용 조각

/// 앨범 표지. 없으면 회색 칸에 음표.
struct AlbumArt: View {
    let image: NSImage?
    let size: CGFloat
    let radius: CGFloat

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Rectangle().fill(size > 40 ? Theme.subCircle : Theme.switchOff)
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.32, weight: .semibold))
                    .foregroundStyle(size > 40 ? Color(hex: 0x6C6C72) : Theme.textGray)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .accessibilityLabel("앨범 표지")
    }
}

/// 재생 중에만 움직이는 강조색 막대. 멈추면 낮게 선다. '동작 줄이기'면 움직이지 않는다.
struct EqualizerBars: View {
    let count: Int
    let playing: Bool
    var barWidth: CGFloat = 3
    var spacing: CGFloat = 2
    var minHeight: CGFloat = 4
    var maxHeight: CGFloat = 16
    var idleHeight: CGFloat = 4

    /// 막대마다 다른 박자(초)와 시작점
    private static let periods: [Double] = [0.9, 0.75, 1.05, 0.85]
    private static let phases: [Double] = [0, 0.3, 0.15, 0.45]

    var body: some View {
        let animate = playing && !Motion.reduceMotion
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !animate)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: spacing) {
                ForEach(0..<count, id: \.self) { index in
                    RoundedRectangle(cornerRadius: barWidth / 2)
                        .fill(Theme.accent)
                        .frame(width: barWidth, height: height(index, time: time, animate: animate))
                }
            }
            .frame(height: maxHeight)
        }
        .animation(Motion.ease, value: playing)
        .accessibilityHidden(true)
    }

    private func height(_ index: Int, time: Double, animate: Bool) -> CGFloat {
        guard animate else { return playing ? (minHeight + maxHeight) / 2 : idleHeight }
        let period = Self.periods[index % Self.periods.count]
        let phase = Self.phases[index % Self.phases.count]
        // 0→1→0 을 부드럽게 오가는 값
        let wave = (sin((time / period + phase) * 2 * .pi) + 1) / 2
        return minHeight + (maxHeight - minHeight) * wave
    }
}
