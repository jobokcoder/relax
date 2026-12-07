import SwiftUI

/// 알림 탭: 켜 둔 앱(메신저 · 메일)에서 온 알림을 모아 본다(새것이 위, 2칸 목록).
/// 누르면 그 앱(Slack 은 그 대화)이 열리고, X 로 지운다. 목록은 메모리에만 있다.
struct NoticesTabView: View {
    @ObservedObject var watcher: SlackWatcher

    private let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if watcher.access == .denied {
                NoticesLocked { watcher.openFullDiskAccessSettings() }
            } else if watcher.history.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "bell.badge")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Theme.slack)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Theme.pill))
                    Text("최근 \(NoticeKeepWindow.saved.title) 동안 온 알림이 없어요")
                        .font(.suit(14, .bold))
                        .foregroundStyle(Theme.textLightGray)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    // 1분마다 "3분 전" 같은 시간을 새로 쓴다.
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        LazyVGrid(columns: columns, spacing: 8) {
                            ForEach(watcher.history) { message in
                                NoticeRow(message: message, now: context.date) {
                                    watcher.open(message)
                                } onRemove: {
                                    withAnimation(Motion.ease) { watcher.removeFromHistory(message) }
                                }
                                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                            }
                        }
                        .padding(.bottom, 14)
                    }
                }
                // 아래 끝이 툭 잘리지 않게 마지막 14pt 를 흐리게
                .mask(
                    VStack(spacing: 0) {
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 14)
                    }
                )
                .padding(.bottom, -12)
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(CardBackground())
        .modifier(RiseIn(index: 0))
        .animation(Motion.ease, value: watcher.history.map(\.id))
    }

    /// 머리: 보라 종 원 · "알림" · 개수 · 모두 지우기
    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "bell.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Theme.slack))
            Text("알림")
                .font(.suit(15, .extrabold))
            if !watcher.history.isEmpty {
                Text("\(watcher.history.count)개")
                    .font(.suit(12, .extrabold))
                    .foregroundStyle(Theme.slack)
                    .padding(.horizontal, 9)
                    .frame(height: 22)
                    .background(Capsule().fill(Theme.pill))
                    .contentTransition(.numericText())
            }
            Spacer(minLength: 0)
            if !watcher.history.isEmpty {
                Button {
                    withAnimation(Motion.ease) { watcher.clearHistory() }
                } label: {
                    Text("모두 지우기")
                        .font(.suit(12, .bold))
                        .foregroundStyle(Theme.textLightGray)
                        .padding(.horizontal, 12)
                        .frame(height: 28)
                        .background(Capsule().fill(Theme.pill))
                        .contentShape(Capsule())
                }
                .buttonStyle(PressableStyle())
            }
        }
        .frame(height: 30)
        .padding(.leading, 2)
    }
}

/// 알림 한 줄(높이 46): 앱 아이콘 · 보낸 사람(앱 색) · 내용 한 줄 · 몇 분 전 · X
private struct NoticeRow: View {
    let message: SlackMessage
    let now: Date
    let onOpen: () -> Void
    let onRemove: () -> Void
    @State private var hovering = false

    var body: some View {
        let look = NoticeApp.look(for: message.bundleID)
        HStack(spacing: 10) {
            Button(action: onOpen) {
                HStack(spacing: 10) {
                    Group {
                        if let icon = look.icon {
                            Image(nsImage: icon).resizable()
                        } else {
                            Image(systemName: "bell.fill").foregroundStyle(look.color)
                        }
                    }
                    .frame(width: 24, height: 24)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text(message.sender)
                                .font(.suit(13, .extrabold))
                                .foregroundStyle(look.color)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            Text(Self.ago(message.date, now: now))
                                .font(.suit(11, .semibold))
                                .foregroundStyle(Theme.textGray)
                                .fixedSize()
                        }
                        Text(message.text.isEmpty ? message.body : message.text)
                            .font(.suit(12, .semibold))
                            .foregroundStyle(Theme.textLightGray)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("\(look.name) \(message.sender): \(message.text), 누르면 열기")
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .heavy))
                    .foregroundStyle(hovering ? Theme.textWhite : Theme.textGray)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(hovering ? Theme.pressedTab : Color.clear))
                    .contentShape(Circle())
            }
            .buttonStyle(PressableStyle())
            .onHover { hovering = $0 }
            .accessibilityLabel("이 알림 지우기")
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .frame(height: 46)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.pill)
                .overlay(alignment: .top) {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.04), lineWidth: 0.5)
                }
        )
        .animation(Motion.ease, value: hovering)
        .help(message.body.isEmpty ? message.text : message.body)
    }

    /// "방금" · "3분 전" · "2시간 전" · 하루 넘으면 "12월 5일"
    static func ago(_ date: Date, now: Date) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        if seconds < 60 { return "방금" }
        if seconds < 3600 { return "\(Int(seconds / 60))분 전" }
        if seconds < 86400 { return "\(Int(seconds / 3600))시간 전" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "M월 d일"
        return formatter.string(from: date)
    }
}

/// 전체 디스크 접근 권한이 없을 때
private struct NoticesLocked: View {
    let onOpenSettings: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "lock.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Theme.slack))
            Text("알림을 읽으려면 전체 디스크 접근 권한이 필요해요")
                .font(.suit(14, .bold))
            Button(action: onOpenSettings) {
                Text("허용하러 가기")
                    .font(.suit(13, .extrabold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 14)
                    .frame(height: 32)
                    .background(Capsule().fill(Theme.slack))
                    .contentShape(Capsule())
            }
            .buttonStyle(PressableStyle())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
