import SwiftUI

/// 타이머 탭: 큰 카드(눈금자 + 남은 시간 + 원 버튼 + 이름표) + 빠른 시작 카드(폭 150).
/// 타이머가 끝나면 끝 화면(3-11)으로 바뀐다.
struct TimerTabView: View {
    @ObservedObject var engine: TimerEngine

    var body: some View {
        Group {
            if engine.isDone {
                TimerDoneCard(engine: engine)
                    .modifier(RiseIn(index: 0))
            } else {
                HStack(spacing: Metrics.cardGap) {
                    TimerCard(engine: engine, ruler: engine.ruler)
                        .modifier(RiseIn(index: 0))
                    QuickStartCard(engine: engine)
                        .frame(width: 150)
                        .modifier(RiseIn(index: 1))
                }
            }
        }
        .animation(Motion.ease, value: engine.isDone)
    }
}

/// 카드 면: #161618, 모서리 36, 윗면 1px 흰색 5% 빛줄
struct CardBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
            .fill(Theme.card)
            .overlay {
                RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(colors: [.white.opacity(0.05), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.12)),
                        lineWidth: 1
                    )
            }
    }
}

private struct TimerCard: View {
    @ObservedObject var engine: TimerEngine
    @ObservedObject var ruler: RulerState

    var body: some View {
        VStack(spacing: 0) {
            RulerView(ruler: ruler, engine: engine, pinSeconds: engine.pinSeconds)
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                BigTime(seconds: engine.displaySeconds)
                    .frame(width: 210, alignment: .leading)
                Spacer(minLength: 0)
                PlayStopButton(isRunning: engine.isRunning && !engine.isEditing) { engine.toggle() }
                Spacer(minLength: 0)
                FocusToggle(focus: FocusMode.shared)
                    .frame(width: 210, alignment: .trailing)
            }
        }
        .padding(.top, 14)
        .padding(.horizontal, 26)
        .padding(.bottom, 18)
        .background(CardBackground())
    }
}

/// 큰 남은 시간 mm:ss (58pt 800), 숫자가 굴러간다.
private struct BigTime: View {
    let seconds: Int

    var body: some View {
        Text(String(format: "%02d:%02d", seconds / 60, seconds % 60))
            .font(.suit(58, .extrabold))
            .monospacedDigit()
            .tracking(-1.7)
            .contentTransition(.numericText(value: Double(seconds)))
            .animation(.timingCurve(0.34, 1.35, 0.5, 1, duration: 0.5), value: seconds)
            .foregroundStyle(Theme.textWhite)
            .lineLimit(1)
            .frame(height: 62)
            .accessibilityLabel("남은 시간 \(seconds / 60)분 \(seconds % 60)초")
    }
}

/// 가운데 강조색 원 버튼(64): 진행 중이면 정지, 멈춘 상태면 재생
private struct PlayStopButton: View {
    let isRunning: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isRunning ? "stop.fill" : "play.fill")
                .font(.system(size: isRunning ? 20 : 22, weight: .bold))
                .foregroundStyle(.black)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 64, height: 64)
                .background(Circle().fill(Theme.accent))
                .shadow(color: Theme.accent.opacity(0.7), radius: 14, y: 12)
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(isRunning ? L("정지") : L("시작"))
    }
}

/// 오른쪽 집중 모드 토글: 켜면 강조색, 끄면 회색. 맥 방해 금지를 켜고 끈다.
private struct FocusToggle: View {
    @ObservedObject var focus: FocusMode

    var body: some View {
        Button { focus.toggle() } label: {
            HStack(spacing: 6) {
                Image(systemName: focus.isOn ? "moon.fill" : "moon")
                    .font(.system(size: 12, weight: .bold))
                    .contentTransition(.symbolEffect(.replace))
                Text(focus.needsSetup ? L("단축어 설치") : L("집중 모드"))
                    .font(.suit(14, .bold))
            }
            .foregroundStyle(focus.isOn ? Color.black : Theme.textLightGray)
            .padding(.horizontal, 16)
            .frame(height: 34)
            .background(Capsule().fill(focus.isOn ? Theme.accent : Theme.subCircle))
            .shadow(color: Theme.accent.opacity(focus.isOn ? 0.55 : 0), radius: 10, y: 6)
            .opacity(focus.isBusy ? 0.75 : 1)
            .contentShape(Capsule())
            .animation(Motion.ease, value: focus.isOn)
            .animation(Motion.ease, value: focus.needsSetup)
        }
        .buttonStyle(PressableStyle())
        .help(focus.needsSetup
            ? L("누르면 단축어 앱이 열려요. '단축어 추가'를 눌러 주세요")
            : L("켜면 맥 알림이 오지 않아요(방해 금지)"))
        .accessibilityLabel("집중 모드")
        .accessibilityValue(focus.isOn ? L("켬") : L("끔"))
    }
}

/// 빠른 시작: 5분 · 15분 · 25분
private struct QuickStartCard: View {
    @ObservedObject var engine: TimerEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("빠른 시작")
                .font(.suit(13, .bold))
                .foregroundStyle(Theme.textGray)
                .padding(.leading, 6)
                .padding(.bottom, 2)
            ForEach([5, 15, 25], id: \.self) { minutes in
                let selected = engine.total == minutes * 60
                Button { engine.quickStart(minutes: minutes) } label: {
                    Text("\(minutes)분")
                        .font(.suit(15, .extrabold))
                        .monospacedDigit()
                        .foregroundStyle(selected ? Color.black : Theme.textWhite)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(Capsule().fill(selected ? Color.white : Theme.pill))
                        .contentShape(Capsule())
                        .animation(Motion.ease, value: selected)
                }
                .buttonStyle(PressableStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 14)
        .frame(maxHeight: .infinity)
        .background(CardBackground())
    }
}

/// 타이머 끝(펼친 화면): 눈금이 모두 강조색, "끝났어요", "5분 더" · "닫기", 강조색 원 "같은 시간으로 다시 시작"
private struct TimerDoneCard: View {
    @ObservedObject var engine: TimerEngine

    var body: some View {
        VStack(spacing: 0) {
            // 눈금자와 같은 모양(5분 > 1분 > 30초 > 10초)으로, 전부 강조색
            Canvas { context, size in
                let spacing = TimerEngine.spacing / 6
                let count = Int(size.width / spacing)
                let start = (size.width - Double(count) * spacing) / 2
                for index in 0...count {
                    let sub = index % 6
                    let minute = index / 6
                    let (height, width): (Double, Double) = switch sub {
                    case 0 where minute % 5 == 0: (30, 3)
                    case 0: (20, 3)
                    case 3: (12, 2)
                    default: (7, 1.5)
                    }
                    let x = start + Double(index) * spacing
                    let rect = CGRect(x: x - width / 2, y: size.height - height, width: width, height: height)
                    context.fill(Path(roundedRect: rect, cornerRadius: width / 2), with: .color(Theme.accent))
                }
            }
            .frame(height: 30)
            .accessibilityHidden(true)

            Spacer(minLength: 0)

            HStack(spacing: 10) {
                Text("끝났어요")
                    .font(.suit(48, .extrabold))
                    .tracking(-1.4)
                    .foregroundStyle(Theme.textWhite)
                Spacer(minLength: 0)
                DoneTextButton(title: L("5분 더")) { engine.addFiveMinutes() }
                DoneTextButton(title: L("닫기")) { engine.dismissDone() }
                Button { engine.restartSameTime() } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 64, height: 64)
                        .background(Circle().fill(Theme.accent))
                        .shadow(color: Theme.accent.opacity(0.7), radius: 14, y: 12)
                        .contentShape(Circle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("같은 시간으로 다시 시작")
            }
        }
        .padding(.top, 22)
        .padding(.horizontal, 26)
        .padding(.bottom, 20)
        .background(CardBackground())
    }
}

private struct DoneTextButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.suit(14, .bold))
                .foregroundStyle(Theme.textWhite)
                .padding(.horizontal, 18)
                .frame(height: 44)
                .background(Capsule().fill(Theme.subCircle))
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
    }
}

#Preview("타이머 탭 · 준비") {
    TimerTabView(engine: TimerEngine())
        .frame(width: 748, height: 192)
        .padding()
        .background(.black)
}
