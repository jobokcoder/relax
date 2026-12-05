import AppKit
import SwiftUI

// MARK: 기간 칠하기(큰 달력 · 팝업 달력 공용)

/// 기간 안에서 그 날의 자리: 시작 · 끝(진한 파랑), 사이(옅은 파랑), 밖
enum RangeRole {
    case edge, inside, none

    static let edgeColor = Color(hex: 0x6DB2FF)
    static let insideColor = Color(red: 109 / 255, green: 178 / 255, blue: 1).opacity(0.25)

    /// 두 날(순서 무관) 사이에서 day 의 자리. range 가 nil 이면 .none
    static func of(_ day: Date, in range: (start: Date, end: Date)?, calendar: Calendar) -> RangeRole {
        guard let range else { return .none }
        // 거꾸로 끌어도(끝 < 시작) 같은 기간으로 본다.
        let (start, end) = EventDraft.normalizedRange(range.start, range.end, calendar: calendar)
        let x = calendar.startOfDay(for: day)
        if x == start || x == end { return .edge }
        return x > start && x < end ? .inside : .none
    }
}

/// 날짜 칸의 위치(드래그 좌표 → 날짜). 좌표 공간은 각 달력이 정한다.
struct DayFramesKey: PreferenceKey {
    static let defaultValue: [Date: CGRect] = [:]
    static func reduce(value: inout [Date: CGRect], nextValue: () -> [Date: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

extension View {
    /// 이 칸의 위치를 좌표 공간 space 기준으로 알린다.
    func reportDayFrame(_ day: Date, in space: String) -> some View {
        background(GeometryReader { proxy in
            Color.clear.preference(key: DayFramesKey.self, value: [day: proxy.frame(in: .named(space))])
        })
    }
}

enum DayHit {
    /// 좌표가 들어간 칸의 날짜. 칸 사이 틈(2~4pt)이면 가장 가까운 칸.
    static func day(at point: CGPoint, in frames: [Date: CGRect]) -> Date? {
        if let hit = frames.first(where: { $0.value.insetBy(dx: -1, dy: -1).contains(point) }) { return hit.key }
        let near = frames.min { distance($0.value, point) < distance($1.value, point) }
        guard let near, distance(near.value, point) < 8 else { return nil }
        return near.key
    }

    private static func distance(_ rect: CGRect, _ point: CGPoint) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return hypot(dx, dy)
    }
}

// MARK: 날짜 팝업 달력

/// 폼의 날짜를 누르면 오른쪽 설정 칸을 덮는 작은 달력.
/// 한 번 누르면 그 날 하나, 끌면 기간(놓으면 종일)으로 정하고 닫힌다.
struct MiniCalendarPopup: View {
    let start: Date
    let end: Date?
    /// 고른 결과: (시작, 끝 · 하루면 nil)
    let onPick: (Date, Date?) -> Void
    let onClose: () -> Void

    @State private var month: Date
    @State private var dragFrom: Date?
    @State private var dragTo: Date?
    @State private var frames: [Date: CGRect] = [:]

    private let cal = CalendarStore.koreanCalendar
    private static let space = "mini"

    init(start: Date, end: Date?, onPick: @escaping (Date, Date?) -> Void, onClose: @escaping () -> Void) {
        self.start = start
        self.end = end
        self.onPick = onPick
        self.onClose = onClose
        _month = State(initialValue: start)
    }

    /// 칠할 기간: 끄는 중이면 끄는 기간, 아니면 폼의 기간(하루면 그 날 하나)
    private var shown: (start: Date, end: Date)? {
        if let dragFrom, let dragTo { return (dragFrom, dragTo) }
        return (start, end ?? start)
    }

    var body: some View {
        VStack(spacing: 8) {
            header
            HStack(spacing: 2) {
                ForEach(Array(["월", "화", "수", "목", "금", "토", "일"].enumerated()), id: \.offset) { _, name in
                    Text(name)
                        .font(.suit(11, .bold))
                        .foregroundStyle(Color(hex: 0x76767C))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 14)
            grid
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Color(hex: 0x1E1E21))
                .topHighlight(RoundedRectangle(cornerRadius: 26, style: .continuous), opacity: 0.08)
                .shadow(color: .black.opacity(0.85), radius: 22, y: 16)
        )
        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .onExitCommand(perform: onClose)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("날짜 고르기")
    }

    /// 머리(26): "2026년 12월" · 안내 · ‹ › · 닫기
    private var header: some View {
        HStack(spacing: 6) {
            Text(Self.monthTitle.string(from: month))
                .font(.suit(14, .extrabold))
                .contentTransition(.numericText())
            Text("끌어서 기간 선택")
                .font(.suit(11, .semibold))
                .foregroundStyle(Color(hex: 0x76767C))
                .lineLimit(1)
            Spacer(minLength: 0)
            circle("chevron.left", label: "이전 달") { moveMonth(-1) }
            circle("chevron.right", label: "다음 달") { moveMonth(1) }
            circle("xmark", label: "달력 닫기", action: onClose)
        }
        .frame(height: 26)
    }

    private func circle(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Theme.textLightGray)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Theme.pill))
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
    }

    private var grid: some View {
        let cells = CalendarStore.monthCells(for: month, calendar: cal)
        let rows = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<min($0 + 7, cells.count)]) }
        let range = shown
        return VStack(spacing: 2) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 2) {
                    ForEach(0..<7, id: \.self) { column in
                        if column < row.count, let day = row[column] {
                            cell(day, role: RangeRole.of(day, in: range, calendar: cal))
                        } else {
                            Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
        .frame(maxHeight: .infinity)
        .coordinateSpace(name: Self.space)
        .onPreferenceChange(DayFramesKey.self) { frames = $0 }
        // 누르기 · 끌기 모두 이 제스처 하나로: 놓은 칸이 누른 칸과 같으면 하루, 다르면 기간
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
                .onChanged { value in
                    guard let day = DayHit.day(at: value.location, in: frames) else { return }
                    if dragFrom == nil { dragFrom = day }
                    if dragTo != day {
                        if dragTo != nil { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
                        dragTo = day
                    }
                }
                .onEnded { _ in
                    defer { dragFrom = nil; dragTo = nil }
                    guard let from = dragFrom, let to = dragTo else { return }
                    if cal.isDate(from, inSameDayAs: to) {
                        onPick(from, nil)
                    } else {
                        let range = EventDraft.normalizedRange(from, to, calendar: cal)
                        onPick(range.start, range.end)
                    }
                }
        )
    }

    private func cell(_ day: Date, role: RangeRole) -> some View {
        let isToday = cal.isDateInToday(day)
        let radius: CGFloat = role == .edge ? 10 : 6
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let text: Color = switch role {
        case .edge: .black
        case .inside: .white
        case .none: isToday ? Theme.accent : Color(hex: 0xC4C4CA)
        }
        return Text("\(cal.component(.day, from: day))")
            .font(.suit(12, role == .none && !isToday ? .semibold : .extrabold))
            .monospacedDigit()
            .foregroundStyle(text)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                switch role {
                case .edge: shape.fill(RangeRole.edgeColor)
                case .inside: shape.fill(RangeRole.insideColor)
                case .none: shape.strokeBorder(isToday ? Theme.accent : .clear, lineWidth: 1.5)
                }
            }
            .contentShape(Rectangle())
            .reportDayFrame(day, in: Self.space)
            .accessibilityElement()
            .accessibilityLabel(Self.dayLabel.string(from: day) + (isToday ? ", 오늘" : ""))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onPick(day, nil) }
    }

    private func moveMonth(_ value: Int) {
        guard let next = cal.date(byAdding: .month, value: value, to: month) else { return }
        withAnimation(Motion.ease) { month = next }
    }

    static let monthTitle: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "yyyy년 M월"
        return formatter
    }()

    static let dayLabel: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "M월 d일 EEEE"
        return formatter
    }()
}
