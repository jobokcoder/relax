import AppKit
import SwiftUI

/// 달력 (개발 지시문 3-4). 홈의 날짜 카드를 누르면 패널 전체가 이 화면으로 바뀐다(높이 342).
struct CalendarPanelView: View {
    @ObservedObject var calendar: CalendarStore
    /// 일정 추가 폼이 열렸는지(NotchViewModel.isAddingEvent)
    @Binding var adding: Bool
    let onBack: () -> Void

    @State private var month = Date()
    @State private var selected = Date()
    /// 기간의 끝 날(폼이 열린 동안만, 하루면 nil)
    @State private var rangeEnd: Date?
    /// 큰 달력에서 끄는 중인 기간(누른 날 · 지금 날)
    @State private var drag: DayDrag?

    private let cal = CalendarStore.koreanCalendar

    @Namespace private var cardSpace

    /// 일정 카드가 커지고 줄어드는 움직임. 동작 줄이기면 짧은 페이드.
    static var morph: Animation {
        Motion.reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.86)
    }

    var body: some View {
        VStack(spacing: 0) {
            topRow
                .padding(.horizontal, 4)
                .frame(height: Metrics.topRowHeight)
            ZStack(alignment: .topLeading) {
                HStack(alignment: .top, spacing: Metrics.cardGap) {
                    MonthCard(calendar: calendar, month: month, selected: $selected, drag: $drag, onDrop: openRange)
                        .frame(width: 380)
                        .modifier(RiseIn(index: 0))
                        .modifier(CoveredByCard(covered: adding))
                    VStack(spacing: Metrics.cardGap) {
                        SummaryCard(calendar: calendar, month: month)
                            .frame(height: 90)
                            .modifier(RiseIn(index: 1))
                            .modifier(CoveredByCard(covered: adding))
                        // 작은 자리(요약 아래)
                        Color.clear
                            .matchedGeometryEffect(id: "eventCard.small", in: cardSpace, isSource: true)
                    }
                }
                // 큰 자리(달력 + 요약 + 일정 영역 전체)
                Color.clear
                    .matchedGeometryEffect(id: "eventCard.large", in: cardSpace, isSource: true)
                    .allowsHitTesting(false)
                // 일정 카드 하나가 두 자리 사이를 오간다(shared element).
                DayEventsCard(
                    calendar: calendar, day: $selected, endDay: $rangeEnd,
                    events: calendar.events(on: selected), adding: $adding,
                    dragText: drag.flatMap { EventDraft.rangeText($0.from, $0.to, calendar: cal) }
                )
                .matchedGeometryEffect(id: adding ? "eventCard.large" : "eventCard.small", in: cardSpace, isSource: false)
                .modifier(RiseIn(index: 2))
            }
            .animation(Self.morph, value: adding)
        }
        .padding(.horizontal, Metrics.inset)
        .padding(.bottom, Metrics.inset)
        .foregroundStyle(Theme.textWhite)
        .onAppear {
            calendar.ensureLoaded(month: month)
            #if DEBUG
            debugDrag()
            #endif
        }
        // 폼에서 날짜를 다른 달로 옮기면(내일 칩 · 날짜 스테퍼) 달도 따라간다.
        .onChange(of: selected) { _, day in
            guard !cal.isDate(day, equalTo: month, toGranularity: .month) else { return }
            calendar.ensureLoaded(month: day)
            month = day
        }
        // 폼이 닫히면 기간도 지운다.
        .onChange(of: adding) { _, open in
            if !open { rangeEnd = nil }
        }
    }

    #if DEBUG
    /// `-RelaxDebugDragRange 4`: 오늘+3일에서 오늘로 거꾸로 끈 것처럼 칠하고(1.6초), 놓으면 폼을 연다.
    private func debugDrag() {
        let span = UserDefaults.standard.integer(forKey: "RelaxDebugDragRange")
        guard span > 1, !Self.debugDragged else { return }
        Self.debugDragged = true
        let today = cal.startOfDay(for: Date())
        guard let far = cal.date(byAdding: .day, value: span - 1, to: today) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { drag = DayDrag(from: far, to: far) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { drag = DayDrag(from: far, to: today) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            drag = nil
            let range = EventDraft.normalizedRange(far, today, calendar: cal)
            openRange(range.start, range.end)
        }
    }

    private static var debugDragged = false
    #endif

    /// 큰 달력에서 끌어 놓은 기간으로 폼을 연다(길이 종일, 제목에 포커스).
    private func openRange(_ start: Date, _ end: Date) {
        if calendar.access == .notDetermined { calendar.requestAccess() }
        selected = start
        rangeEnd = end
        adding = true
    }

    /// 윗줄: 뒤로 · "12월 2026" · 이전/다음 묶음 알약 · 캘린더에서 열기
    private var topRow: some View {
        HStack(spacing: 10) {
            CircleButton(symbol: "chevron.left", size: 34, label: "홈으로 돌아가기", action: onBack)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Self.monthNumber.string(from: month))
                    .font(.suit(22, .extrabold))
                    .tracking(-0.66)
                    .contentTransition(.numericText())
                Text(Self.yearNumber.string(from: month))
                    .font(.suit(14, .bold))
                    .foregroundStyle(Theme.textGray)
            }
            .fixedSize()
            .padding(.horizontal, 2)
            .accessibilityElement(children: .combine)
            HStack(spacing: 2) {
                monthStep("chevron.left", label: "이전 달", by: -1)
                monthStep("chevron.right", label: "다음 달", by: 1)
            }
            .padding(3)
            .background(Capsule().fill(Theme.card).topHighlight(Capsule(), opacity: 0.05))
            Spacer(minLength: 0)
            Button { calendar.openCalendarApp() } label: {
                HStack(spacing: 8) {
                    Text("캘린더에서 열기").font(.suit(13, .bold))
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.clipboard)
                }
                .padding(.leading, 16)
                .padding(.trailing, 14)
                .frame(height: 34)
                .background(Capsule().fill(Theme.card).topHighlight(Capsule(), opacity: 0.06))
                .contentShape(Capsule())
            }
            .buttonStyle(PressableStyle())
        }
    }

    /// 묶음 알약 안의 투명 원 버튼(28)
    private func monthStep(_ symbol: String, label: String, by value: Int) -> some View {
        Button { move(by: value) } label: {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.textLightGray)
                .frame(width: 28, height: 28)
                .contentShape(Circle())
        }
        .buttonStyle(MonthStepStyle())
        .accessibilityLabel(label)
    }

    private func move(by value: Int) {
        guard let next = cal.date(byAdding: .month, value: value, to: month) else { return }
        // 위 줄로 달을 바꾸면 폼은 닫는다.
        adding = false
        calendar.ensureLoaded(month: next)
        withAnimation(Motion.ease) {
            month = next
            // 이번 달로 돌아오면 오늘, 다른 달은 1일을 고른다.
            selected = cal.isDate(next, equalTo: Date(), toGranularity: .month)
                ? Date()
                : (cal.dateInterval(of: .month, for: next)?.start ?? next)
        }
    }

    static let monthNumber: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "M월"
        return formatter
    }()

    static let yearNumber: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "yyyy"
        return formatter
    }()
}

/// 묶음 알약 안 원 버튼: 누르면 살짝 들어가고 옅은 원이 비친다.
private struct MonthStepStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Circle().fill(configuration.isPressed ? Theme.pressedTab : .clear))
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(Motion.ease, value: configuration.isPressed)
    }
}

extension View {
    /// 윗면 빛줄: 위쪽 가장자리에만 옅은 흰 선(inset 0 1px 0 같은 느낌)
    func topHighlight<S: InsettableShape>(_ shape: S, opacity: Double) -> some View {
        overlay {
            shape.strokeBorder(
                LinearGradient(colors: [.white.opacity(opacity), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.22)),
                lineWidth: 1
            )
        }
    }
}

struct CircleButton: View {
    let symbol: String
    let size: CGFloat
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size > 30 ? 14 : 12, weight: .bold))
                .foregroundStyle(size > 30 ? Theme.textWhite : Theme.textLightGray)
                .frame(width: size, height: size)
                .background(Circle().fill(Theme.card).topHighlight(Circle(), opacity: 0.06))
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
    }
}

// MARK: 한 달

private struct MonthCard: View {
    @ObservedObject var calendar: CalendarStore
    let month: Date
    @Binding var selected: Date
    @Binding var drag: DayDrag?
    /// 끌어서 기간을 잡고 놓았을 때(시작 ≤ 끝)
    let onDrop: (Date, Date) -> Void

    @State private var frames: [Date: CGRect] = [:]

    private let cal = CalendarStore.koreanCalendar
    private let gap: CGFloat = 4
    private static let space = "grid"

    var body: some View {
        let cells = CalendarStore.monthCells(for: month, calendar: cal)
        let rows = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<min($0 + 7, cells.count)]) }
        let todayStart = cal.startOfDay(for: Date())
        VStack(spacing: 6) {
            HStack(spacing: gap) {
                ForEach(Array(["월", "화", "수", "목", "금", "토", "일"].enumerated()), id: \.offset) { index, name in
                    Text(name)
                        .font(.suit(12, .bold))
                        .foregroundStyle(index >= 5 ? Color(hex: 0x76767C) : Theme.textGray)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 18)
            // 칸 높이를 고정하지 않고 카드 높이를 줄 수로 나눠 꽉 채운다(5주 · 6주 모두).
            VStack(spacing: gap) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: gap) {
                        ForEach(0..<7, id: \.self) { column in
                            if column < row.count, let day = row[column] {
                                DayCell(
                                    day: cal.component(.day, from: day),
                                    colors: calendar.events(on: day).prefix(3).map { Color(hex: $0.colorHex ?? 0x6DB2FF) },
                                    count: calendar.events(on: day).count,
                                    isToday: cal.isDateInToday(day),
                                    isSelected: cal.isDate(day, inSameDayAs: selected),
                                    isPast: day < todayStart,
                                    isWeekend: column >= 5,
                                    range: RangeRole.of(day, in: drag.map { ($0.from, $0.to) }, calendar: cal)
                                ) {
                                    withAnimation(Motion.ease) { selected = day }
                                }
                                .reportDayFrame(day, in: Self.space)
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
            // 끌어서 기간 잡기(구글 캘린더처럼). 4pt 이상 움직여야 시작이라 칸 누르기는 그대로 된다.
            .highPriorityGesture(rangeDrag)
        }
        .padding(.top, 14)
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
        .frame(maxHeight: .infinity)
        .background(CardBackground())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("한 달 달력")
    }

    private var rangeDrag: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named(Self.space))
            .onChanged { value in
                guard let from = drag?.from ?? DayHit.day(at: value.startLocation, in: frames) else { return }
                let to = DayHit.day(at: value.location, in: frames) ?? drag?.to ?? from
                guard drag?.from != from || drag?.to != to else { return }
                // 기간이 바뀔 때마다 톡
                if drag != nil { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
                withAnimation(.easeOut(duration: 0.12)) { drag = DayDrag(from: from, to: to) }
            }
            .onEnded { _ in
                guard let current = drag else { return }
                withAnimation(.easeOut(duration: 0.12)) { drag = nil }
                if cal.isDate(current.from, inSameDayAs: current.to) {
                    // 같은 칸에서 놓으면 누른 것과 같다.
                    withAnimation(Motion.ease) { selected = current.from }
                } else {
                    let range = EventDraft.normalizedRange(current.from, current.to, calendar: cal)
                    onDrop(range.start, range.end)
                }
            }
    }
}

/// 큰 달력에서 끄는 중인 기간(순서는 끄는 방향 그대로)
struct DayDrag: Equatable {
    let from: Date
    let to: Date
}

/// 날짜 칸. 남은 날은 살짝 솟은 판(#1E1E21), 지난 날은 판 없이 꺼진 글자,
/// 오늘은 강조색 판 + 빛, 고른 날은 흰 판 + 흰 빛. 점은 그날 일정의 캘린더 색(최대 3개).
private struct DayCell: View {
    let day: Int
    let colors: [Color]
    let count: Int
    let isToday: Bool
    let isSelected: Bool
    let isPast: Bool
    let isWeekend: Bool
    /// 끄는 중인 기간 안 자리(시작 · 끝은 진한 파랑, 사이는 옅은 파랑)
    var range: RangeRole = .none
    let action: () -> Void
    @State private var hovering = false

    private var filled: Bool { range == .none && (isToday || isSelected) }

    private var plate: Color {
        switch range {
        case .edge: return RangeRole.edgeColor
        case .inside: return RangeRole.insideColor
        case .none: break
        }
        if isToday { return Theme.accent }
        if isSelected { return .white }
        if hovering { return Theme.subCircle }
        return isPast ? .clear : Color(hex: 0x1E1E21)
    }

    private var textColor: Color {
        if range == .edge { return .black }
        if range == .inside { return .white }
        if filled { return .black }
        if isPast { return Color(hex: 0x5C5C62) }
        return isWeekend ? Theme.textGray : Color(hex: 0xF0F0F0)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        Button(action: action) {
            VStack(spacing: 3) {
                Text("\(day)")
                    .font(.suit(14, filled ? .extrabold : .semibold))
                    .monospacedDigit()
                    .frame(height: 16)
                HStack(spacing: 2) {
                    ForEach(Array(colors.enumerated()), id: \.offset) { _, color in
                        Circle()
                            .fill(filled || range == .edge ? Color.black : (isPast ? color.opacity(0.42) : color))
                            .frame(width: 5, height: 5)
                    }
                }
                .frame(height: 5)
            }
            .foregroundStyle(textColor)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                shape.fill(plate)
                    // 아래로 2pt 검정 그림자(솟은 느낌) 또는 오늘 · 고른 날의 빛
                    .shadow(color: shadowColor, radius: filled ? 10 : 0, y: filled ? 8 : 2)
                    .topHighlight(shape, opacity: isToday ? 0.35 : (filled || isPast ? 0 : 0.05))
            }
            .contentShape(shape)
        }
        .buttonStyle(PressableStyle())
        .onHover { hovering = $0 }
        .animation(Motion.ease, value: hovering)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityLabel("\(day)일, 일정 \(count)개" + (isToday ? ", 오늘" : ""))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var shadowColor: Color {
        if range != .none { return .clear }
        if isToday { return Theme.accent.opacity(0.7) }
        if isSelected { return .white.opacity(0.4) }
        return isPast || hovering ? .clear : .black.opacity(0.55)
    }
}

// MARK: 요약

private struct SummaryCard: View {
    @ObservedObject var calendar: CalendarStore
    let month: Date

    var body: some View {
        HStack(spacing: 0) {
            cell("이번 달 일정", calendar.count(in: .month, containing: month), accent: false)
            divider
            cell("이번 주", calendar.count(in: .weekOfYear, containing: Date()), accent: false)
            divider
            cell("오늘 남음", calendar.remainingToday.count, accent: true)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CardBackground())
    }

    private var divider: some View {
        Rectangle().fill(Theme.subCircle).frame(width: 1, height: 44)
    }

    private func cell(_ title: String, _ value: Int, accent: Bool) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.suit(12, .semibold))
                .foregroundStyle(Theme.textGray)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(value)")
                    .font(.suit(32, .extrabold))
                    .tracking(-0.96)
                    .monospacedDigit()
                    .foregroundStyle(accent ? Theme.accent : Theme.textWhite)
                    .contentTransition(.numericText())
                    .animation(Motion.ease, value: value)
                Text("개")
                    .font(.suit(13, .bold))
                    .foregroundStyle(Theme.textGray)
            }
            .frame(height: 38)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// MARK: 고른 날 일정

/// 덮이는 칸(달력 · 요약): 흐려지고 작아지며 사라지고, 열린 동안은 누를 수 없다.
private struct CoveredByCard: ViewModifier {
    let covered: Bool

    func body(content: Content) -> some View {
        let full = !Motion.reduceMotion
        content
            .opacity(covered ? 0 : 1)
            .scaleEffect(covered && full ? 0.9 : 1)
            .blur(radius: covered && full ? 6 : 0)
            .allowsHitTesting(!covered)
    }
}

/// 고른 날 일정 카드. 작을 때는 목록, 일정 추가를 누르면 커져서 큰 폼이 된다.
private struct DayEventsCard: View {
    @ObservedObject var calendar: CalendarStore
    @Binding var day: Date
    @Binding var endDay: Date?
    let events: [CalEvent]
    @Binding var adding: Bool
    /// 큰 달력에서 끄는 중이면 "12월 8일 – 11일" (머리에 안내로 보인다)
    let dragText: String?

    /// 커질 때: 목록은 바로 사라지고, 새 내용은 0.18초 뒤 아래에서 떠오른다.
    private var swap: AnyTransition {
        .asymmetric(
            insertion: .opacity.combined(with: .offset(y: 16))
                .animation((Motion.reduceMotion ? Animation.easeOut(duration: 0.2) : Animation.spring(response: 0.45, dampingFraction: 0.86)).delay(0.18)),
            removal: .opacity.animation(.easeOut(duration: 0.08))
        )
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if adding {
                Group {
                    if calendar.access == .denied {
                        AddEventLocked(calendar: calendar) { close() }
                    } else {
                        AddEventForm(calendar: calendar, day: $day, endDay: $endDay) { close() }
                    }
                }
                .padding(18)
                .transition(swap)
            } else {
                list
                    .padding(14)
                    .transition(swap)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(CardBackground())
        .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
        // 커진 카드는 그림자를 더 진하게(아래로 24, 번짐 50)
        .background(
            RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                .fill(Theme.card)
                .shadow(color: .black.opacity(adding ? 0.9 : 0), radius: 25, y: adding ? 24 : 0)
        )
        .animation(Motion.ease, value: events.map(\.id))
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if let dragText {
                    // 끄는 중: 기간과 "놓으면 일정 추가" (일 수 대신)
                    Text(dragText.components(separatedBy: " · ").first ?? dragText)
                        .font(.suit(14, .bold))
                        .foregroundStyle(RangeRole.edgeColor)
                        .lineLimit(1)
                    Text("· 놓으면 일정 추가")
                        .font(.suit(13, .semibold))
                        .foregroundStyle(Theme.textGray)
                        .lineLimit(1)
                } else {
                    Text(Self.title.string(from: day))
                        .font(.suit(14, .bold))
                        .foregroundStyle(Color(hex: 0xE6E6EA))
                }
                Spacer(minLength: 0)
                if !events.isEmpty && dragText == nil {
                    Text("\(events.count)개")
                        .font(.suit(12, .extrabold))
                        .foregroundStyle(Theme.clipboard)
                        .padding(.horizontal, 9)
                        .frame(height: 22)
                        .background(Capsule().fill(Theme.pill))
                        .contentTransition(.numericText())
                    Button(action: open) {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .heavy))
                            .foregroundStyle(.black)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(Theme.clipboard))
                            .contentShape(Circle())
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("이 날에 일정 추가")
                }
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 2)
            if events.isEmpty {
                EmptyDay(onAdd: open)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 6) {
                        ForEach(events) { event in
                            EventRow(event: event)
                                // 새로 넣은 일정은 아래에서 떠오른다.
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                    }
                    .padding(.bottom, 6)
                }
            }
        }
    }

    private func open() {
        // 권한을 아직 묻지 않았으면 먼저 묻는다.
        if calendar.access == .notDetermined { calendar.requestAccess() }
        adding = true
    }

    private func close() { adding = false }

    static let title: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "M월 d일 EEEE"
        return formatter
    }()
}

/// 일정 없는 날: 체크 달력 원 · 안내 · "캘린더에 추가"
private struct EmptyDay: View {
    let onAdd: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "calendar.badge.checkmark")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.clipboard)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Theme.pill).topHighlight(Circle(), opacity: 0.06))
            Text("이 날은 일정이 없어요")
                .font(.suit(15, .bold))
                .foregroundStyle(Color(hex: 0xE6E6EA))
            Button(action: onAdd) {
                Text("일정 추가")
                    .font(.suit(13, .bold))
                    .foregroundStyle(Theme.textLightGray)
                    .padding(.horizontal, 14)
                    .frame(height: 32)
                    .background(Capsule().fill(Theme.pill).topHighlight(Capsule(), opacity: 0.06))
                    .contentShape(Capsule())
            }
            .buttonStyle(PressableStyle())
            .accessibilityHint("이 날에 일정을 추가하는 칸을 엶")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 일정 줄(높이 36): 캘린더 색 세로 막대 · 제목 · 시간
private struct EventRow: View {
    let event: CalEvent

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Color(hex: event.colorHex ?? 0x6DB2FF))
                .frame(width: 4, height: 20)
            Text(event.title)
                .font(.suit(14, .bold))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(event.timeText)
                .font(.suit(13, .semibold))
                .foregroundStyle(Theme.textGray)
                .fixedSize()
        }
        .padding(.leading, 14)
        .padding(.trailing, 16)
        .frame(height: 36)
        .background(
            Capsule().fill(Theme.pill)
                .topHighlight(Capsule(), opacity: 0.05)
                .shadow(color: .black.opacity(0.6), radius: 4, y: 3)
        )
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview("달력") {
    CalendarPanelView(calendar: .preview(events: true), adding: .constant(false), onBack: {})
        .frame(width: 780, height: 342)
        .background(.black)
}
#endif
