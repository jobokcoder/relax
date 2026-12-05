import SwiftUI

/// 달력 (개발 지시문 3-4). 홈의 날짜 카드를 누르면 패널 전체가 이 화면으로 바뀐다(높이 342).
struct CalendarPanelView: View {
    @ObservedObject var calendar: CalendarStore
    let onBack: () -> Void

    @State private var month = Date()
    @State private var selected = Date()

    private let cal = CalendarStore.koreanCalendar

    var body: some View {
        VStack(spacing: 0) {
            topRow
                .padding(.horizontal, 4)
                .frame(height: Metrics.topRowHeight)
            HStack(alignment: .top, spacing: Metrics.cardGap) {
                MonthCard(calendar: calendar, month: month, selected: $selected)
                    .frame(width: 380)
                    .modifier(RiseIn(index: 0))
                VStack(spacing: Metrics.cardGap) {
                    SummaryCard(calendar: calendar, month: month)
                        .frame(height: 84)
                        .modifier(RiseIn(index: 1))
                    DayEventsCard(day: selected, events: calendar.events(on: selected))
                        .modifier(RiseIn(index: 2))
                }
            }
        }
        .padding(.horizontal, Metrics.inset)
        .padding(.bottom, Metrics.inset)
        .foregroundStyle(Theme.textWhite)
        .onAppear { calendar.ensureLoaded(month: month) }
    }

    private var topRow: some View {
        HStack(spacing: 8) {
            CircleButton(symbol: "chevron.left", size: 34, label: "홈으로 돌아가기", action: onBack)
            Text(Self.monthTitle.string(from: month))
                .font(.suit(16, .extrabold))
                .tracking(-0.3)
                .padding(.horizontal, 4)
                .contentTransition(.numericText())
            CircleButton(symbol: "chevron.left", size: 28, label: "이전 달") { move(by: -1) }
            CircleButton(symbol: "chevron.right", size: 28, label: "다음 달") { move(by: 1) }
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
                .background(Capsule().fill(Theme.card))
                .contentShape(Capsule())
            }
            .buttonStyle(PressableStyle())
        }
    }

    private func move(by value: Int) {
        guard let next = cal.date(byAdding: .month, value: value, to: month) else { return }
        calendar.ensureLoaded(month: next)
        withAnimation(Motion.ease) {
            month = next
            // 이번 달로 돌아오면 오늘, 다른 달은 1일을 고른다.
            selected = cal.isDate(next, equalTo: Date(), toGranularity: .month)
                ? Date()
                : (cal.dateInterval(of: .month, for: next)?.start ?? next)
        }
    }

    static let monthTitle: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "yyyy년 M월"
        return formatter
    }()
}

private struct CircleButton: View {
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
                .background(Circle().fill(Theme.card))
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

    private let cal = CalendarStore.koreanCalendar
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 0) {
                ForEach(["월", "화", "수", "목", "금", "토", "일"], id: \.self) { name in
                    Text(name)
                        .font(.suit(12, .bold))
                        .foregroundStyle(Theme.textGray)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 20)
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(Array(CalendarStore.monthCells(for: month, calendar: cal).enumerated()), id: \.offset) { _, day in
                    if let day {
                        DayCell(
                            day: cal.component(.day, from: day),
                            count: calendar.events(on: day).count,
                            isToday: cal.isDateInToday(day),
                            isSelected: cal.isDate(day, inSameDayAs: selected)
                        ) {
                            withAnimation(Motion.ease) { selected = day }
                        }
                    } else {
                        Color.clear.frame(height: 35)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxHeight: .infinity)
        .background(CardBackground())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("한 달 달력")
    }
}

/// 날짜 칸(42×35): 오늘은 강조색 + 빛, 고른 날은 흰 칸 + 흰 빛, 일정 수만큼 점(최대 3개)
private struct DayCell: View {
    let day: Int
    let count: Int
    let isToday: Bool
    let isSelected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        let filled = isToday || isSelected
        Button(action: action) {
            VStack(spacing: 3) {
                Text("\(day)")
                    .font(.suit(14, filled ? .extrabold : .semibold))
                    .monospacedDigit()
                    .frame(height: 16)
                HStack(spacing: 2) {
                    ForEach(0..<min(count, 3), id: \.self) { _ in
                        Circle()
                            .fill(filled ? Color.black : Theme.clipboard)
                            .frame(width: 4, height: 4)
                    }
                }
                .frame(height: 4)
            }
            .foregroundStyle(filled ? Color.black : Color(hex: 0xF0F0F0))
            .frame(width: 42, height: 35)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isToday ? Theme.accent : (isSelected ? .white : (hovering ? Theme.subCircle : .clear)))
                    .shadow(
                        color: isToday ? Theme.accent.opacity(0.8) : (isSelected ? .white.opacity(0.45) : .clear),
                        radius: 10, y: 8
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .onHover { hovering = $0 }
        .animation(Motion.ease, value: hovering)
        .frame(maxWidth: .infinity)
        .frame(height: 35)
        .accessibilityLabel("\(day)일, 일정 \(count)개" + (isToday ? ", 오늘" : ""))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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
        Rectangle().fill(Theme.pressedTab).frame(width: 1, height: 40)
    }

    private func cell(_ title: String, _ value: Int, accent: Bool) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.suit(12, .semibold))
                .foregroundStyle(Theme.textGray)
            Text("\(value)")
                .font(.suit(24, .extrabold))
                .monospacedDigit()
                .foregroundStyle(accent ? Theme.accent : Theme.textWhite)
                .contentTransition(.numericText())
                .animation(Motion.ease, value: value)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// MARK: 고른 날 일정

private struct DayEventsCard: View {
    let day: Date
    let events: [CalEvent]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(Self.title.string(from: day))
                .font(.suit(14, .bold))
                .foregroundStyle(Theme.textLightGray)
                .padding(.horizontal, 6)
                .padding(.bottom, 4)
            if events.isEmpty {
                Text("이 날은 일정이 없어요")
                    .font(.suit(14, .semibold))
                    .foregroundStyle(Theme.textGray)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 6) {
                        ForEach(events) { event in
                            EventRow(event: event)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(CardBackground())
        .animation(Motion.ease, value: events.map(\.id))
    }

    static let title: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "M월 d일 EEEE"
        return formatter
    }()
}

private struct EventRow: View {
    let event: CalEvent

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "calendar")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 28, height: 28)
                .background(Circle().fill(Theme.clipboard))
            Text(event.title)
                .font(.suit(14, .bold))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(event.timeText)
                .font(.suit(13, .semibold))
                .foregroundStyle(Theme.textGray)
                .fixedSize()
        }
        .padding(.leading, 5)
        .padding(.trailing, 16)
        .frame(height: 38)
        .background(
            Capsule().fill(Theme.pill)
                .overlay(alignment: .top) { Capsule().strokeBorder(.white.opacity(0.04), lineWidth: 0.5) }
        )
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview("달력") {
    CalendarPanelView(calendar: .preview(events: true), onBack: {})
        .frame(width: 780, height: 342)
        .background(.black)
}
#endif
