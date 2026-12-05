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
                ProgressTicks(current: current)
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
                .accessibilityLabel(current.isPlaying ? "일시정지" : "재생")
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(CardBackground())
        .contextMenu {
            Button("이전 곡") { music.send(.previous) }
            Button("다음 곡") { music.send(.next) }
            Button("\(current.appName ?? "재생 앱") 열기") { music.openPlayerApp() }
        }
    }
}

/// 재생한 만큼 강조색으로 칠하는 눈금 막대 30개(실제로 흐른다)
private struct ProgressTicks: View {
    let current: NowPlaying
    static let count = 30

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let progress = current.progress(at: context.date) ?? 0
            let lit = Int((progress * Double(Self.count)).rounded())
            HStack(spacing: 3) {
                ForEach(0..<Self.count, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(index < lit ? Theme.accent : Color(hex: 0x38383D))
                        .frame(width: 3, height: 22)
                }
                Spacer(minLength: 0)
            }
            .animation(Motion.ease, value: lit)
            .accessibilityElement()
            .accessibilityLabel("재생 위치")
            .accessibilityValue("\(Int(progress * 100))%")
        }
        .frame(maxWidth: .infinity)
        .clipped()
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
