import AppKit
import SwiftUI

/// 달력 › 일정 카드가 커진 큰 폼(달력 · 요약 칸을 덮음, 패딩 18).
/// 윗줄: 닫기 · "새 일정" · 캘린더 칩. 왼쪽: 제목 · 날짜/시간 스테퍼 · 길이 · 저장. 오른쪽: 그날 시간표.
/// Return 저장, Esc 닫기.
struct AddEventForm: View {
    @ObservedObject var calendar: CalendarStore
    /// 고른 날(날짜 스테퍼로 바꾸면 달력의 고른 날도 같이 바뀜)
    @Binding var day: Date
    /// 날짜 스테퍼가 움직일 수 있는 달
    let month: Date
    let onClose: () -> Void

    @State private var title = ""
    @State private var start = 0
    @State private var length = EventDraft.Length.hour
    @State private var flash = false
    @State private var error: String?
    @State private var saving = false
    @AppStorage(CalendarStore.lastCalendarKey) private var calendarID = ""
    @FocusState private var titleFocused: Bool

    private let cal = CalendarStore.koreanCalendar
    private var canSave: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !saving }

    private var choices: [CalendarChoice] { calendar.writableCalendars }
    private var chosen: CalendarChoice? {
        choices.first { $0.id == calendarID } ?? choices.first { $0.id == calendar.defaultCalendarID } ?? choices.first
    }

    var body: some View {
        VStack(spacing: 12) {
            header
            HStack(alignment: .top, spacing: 14) {
                VStack(spacing: 8) {
                    titleField
                    HStack(spacing: 8) {
                        dateStepper
                        timeStepper
                    }
                    lengthPicker
                    bottomRow
                }
                .frame(maxWidth: .infinity)
                DayTimeline(
                    title: title, start: start, length: length,
                    others: calendar.events(on: day)
                )
                .frame(width: 232)
            }
        }
        .onAppear(perform: prepare)
        .onExitCommand(perform: onClose)
    }

    // MARK: 줄

    /// 윗줄(34): 닫기 X · "새 일정" · 캘린더 칩
    private var header: some View {
        HStack(spacing: 10) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.textLightGray)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Theme.pill).topHighlight(Circle(), opacity: 0.06))
                    .contentShape(Circle())
            }
            .buttonStyle(PressableStyle())
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel("닫기")
            Text("새 일정")
                .font(.suit(18, .extrabold))
            Spacer(minLength: 0)
            calendarMenu
        }
        .frame(height: 34)
    }

    private var titleField: some View {
        TextField("", text: $title, prompt: Text("일정 제목 · 예: 오후 3시 회의").foregroundColor(Color(hex: 0x5C5C62)))
            .textFieldStyle(.plain)
            .font(.suit(18, .bold))
            .focused($titleFocused)
            .onSubmit(save)
            .padding(.horizontal, 22)
            .frame(height: 52)
            .background(
                Capsule().fill(Color(hex: 0x0C0C0D))
                    .overlay(Capsule().strokeBorder(Theme.pressedTab, lineWidth: 1.5))
            )
            .onChange(of: title) { _, text in readTime(from: text) }
            .accessibilityLabel("일정 제목")
    }

    /// ‹ 12월 5일 금요일 › (하루씩, 그 달 안에서)
    private var dateStepper: some View {
        HStack(spacing: 0) {
            stepIcon("chevron.left", label: "하루 앞", disabled: !canMoveDay(-1)) { moveDay(-1) }
            Text(Self.dayText.string(from: day))
                .font(.suit(13, .bold))
                .lineLimit(1)
                .contentTransition(.numericText())
                .frame(maxWidth: .infinity)
            stepIcon("chevron.right", label: "하루 뒤", disabled: !canMoveDay(1)) { moveDay(1) }
        }
        .frame(height: 40)
        .background(Capsule().fill(Theme.pill).topHighlight(Capsule(), opacity: 0.05))
        .accessibilityElement(children: .contain)
    }

    /// − 오후 3:00 + (15분씩)
    private var timeStepper: some View {
        HStack(spacing: 0) {
            stepIcon("minus", label: "15분 앞으로", disabled: length == .allDay) { stepTime(-EventDraft.stepMinutes) }
            Text(length == .allDay ? "하루 종일" : EventDraft.timeText(start))
                .font(.suit(13, .bold))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(start)))
                .foregroundStyle(length == .allDay ? Theme.textGray : Theme.textWhite)
                .frame(maxWidth: .infinity)
            stepIcon("plus", label: "15분 뒤로", disabled: length == .allDay) { stepTime(EventDraft.stepMinutes) }
        }
        .frame(height: 40)
        .background(
            Capsule().fill(Theme.pill).topHighlight(Capsule(), opacity: 0.05)
                .overlay(Capsule().strokeBorder(Theme.accent.opacity(flash ? 1 : 0), lineWidth: 1.5))
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("시작 시각 \(EventDraft.timeText(start))")
    }

    private func stepIcon(_ symbol: String, label: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(disabled ? Theme.tickOff : Theme.textLightGray)
                .frame(width: 38, height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .disabled(disabled)
        .accessibilityLabel(label)
    }

    private var lengthPicker: some View {
        HStack(spacing: 2) {
            ForEach(EventDraft.Length.allCases) { option in
                let selected = option == length
                Button { withAnimation(Motion.ease) { length = option } } label: {
                    Text(option.title)
                        .font(.suit(13, .bold))
                        .foregroundStyle(selected ? Theme.textWhite : Theme.textGray)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(Capsule().fill(selected ? Theme.pressedTab : .clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .frame(height: 40)
        .background(Capsule().fill(Color(hex: 0x0C0C0D)))
    }

    /// 맨 아래 줄: 안내(또는 저장 오류) · 캘린더에 저장
    private var bottomRow: some View {
        HStack(spacing: 8) {
            if let error {
                Text(error)
                    .font(.suit(12, .semibold))
                    .foregroundStyle(Color(hex: 0xFF6B6B))
                    .lineLimit(1)
                    .transition(.opacity)
            } else {
                Text("Enter 저장 · Esc 닫기")
                    .font(.suit(12, .semibold))
                    .foregroundStyle(Color(hex: 0x76767C))
            }
            Spacer(minLength: 0)
            Button(action: save) {
                Text("캘린더에 저장")
                    .font(.suit(14, .extrabold))
                    .foregroundStyle(canSave ? Color.black : Theme.textGray)
                    .padding(.horizontal, 18)
                    .frame(height: 40)
                    .background(
                        Capsule().fill(canSave ? Theme.accent : Theme.subCircle)
                            .shadow(color: Theme.accent.opacity(canSave ? 0.45 : 0), radius: 10, y: 6)
                    )
                    .contentShape(Capsule())
            }
            .buttonStyle(PressableStyle())
            .disabled(!canSave)
            .animation(Motion.ease, value: canSave)
        }
        .padding(.leading, 8)
        .frame(height: 40)
    }

    /// 캘린더 칩: 색 점 · 이름 · 아래 화살표 → 메뉴
    private var calendarMenu: some View {
        Menu {
            ForEach(choices) { choice in
                Button {
                    calendarID = choice.id
                } label: {
                    if choice.id == chosen?.id {
                        Label(choice.title, systemImage: "checkmark")
                    } else {
                        Text(choice.title)
                    }
                }
            }
        } label: {
            HStack(spacing: 7) {
                Circle().fill(Color(hex: chosen?.colorHex ?? 0x6DB2FF)).frame(width: 8, height: 8)
                Text(chosen?.title ?? "캘린더")
                    .font(.suit(13, .bold))
                    .foregroundStyle(Theme.textLightGray)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Theme.textGray)
            }
            .padding(.horizontal, 14)
            .frame(height: 34)
            .background(Capsule().fill(Theme.pill).topHighlight(Capsule(), opacity: 0.06))
            .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("캘린더: \(chosen?.title ?? "")")
    }

    private func stepTime(_ delta: Int) {
        withAnimation(Motion.ease) { start = min(max(0, start + delta), EventDraft.lastStart) }
    }

    private func canMoveDay(_ delta: Int) -> Bool {
        guard let next = cal.date(byAdding: .day, value: delta, to: day) else { return false }
        return cal.isDate(next, equalTo: month, toGranularity: .month)
    }

    private func moveDay(_ delta: Int) {
        guard canMoveDay(delta), let next = cal.date(byAdding: .day, value: delta, to: day) else { return }
        withAnimation(Motion.ease) { day = next }
    }

    static let dayText: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "M월 d일 EEEE"
        return formatter
    }()

    // MARK: 동작

    private func prepare() {
        start = EventDraft.defaultStart(for: day)
        #if DEBUG
        if let text = UserDefaults.standard.string(forKey: "RelaxDebugAddEvent") {
            title = text
            readTime(from: text)
            // 화면이 여러 개면 폼도 여러 개라 한 번만 저장한다.
            if UserDefaults.standard.bool(forKey: "RelaxDebugAddEventSave"), !Self.debugSaved {
                Self.debugSaved = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { save() }
            }
        }
        #endif
        // 패널이 key 가 된 다음에 포커스를 준다.
        DispatchQueue.main.async { titleFocused = true }
    }

    /// 제목 속 시간을 찾으면 스테퍼를 채우고 0.7초 동안 강조색 테두리로 반짝인다.
    private func readTime(from text: String) {
        guard let minutes = EventDraft.parseTime(in: text), minutes != start else { return }
        withAnimation(Motion.ease) {
            start = min(minutes, EventDraft.lastStart)
            if length == .allDay { length = .hour }
            flash = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            withAnimation(.easeOut(duration: 0.3)) { flash = false }
        }
    }

    private func save() {
        guard canSave else { return }
        saving = true
        do {
            let identifier = try calendar.addEvent(title: title, day: day, startMinutes: start, length: length, calendarID: chosen?.id)
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            #if DEBUG
            debugAfterSave(identifier)
            #endif
            onClose()
        } catch {
            saving = false
            withAnimation(Motion.ease) { self.error = "저장하지 못했어요: " + error.localizedDescription }
        }
    }

    #if DEBUG
    private static var debugSaved = false

    /// 화면 확인용: 저장한 일정을 4초 뒤 지우고 결과를 파일에 남긴다.
    private func debugAfterSave(_ identifier: String?) {
        guard UserDefaults.standard.bool(forKey: "RelaxDebugAddEventSave"), let identifier else { return }
        let store = calendar
        let found = store.events.contains { $0.title == title.trimmingCharacters(in: .whitespaces) }
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("com.jobokcoder.relax", isDirectory: true)
        let file = folder.appendingPathComponent("add-event-status.txt")
        let startText = EventDraft.timeText(start)
        try? "saved id=\(identifier) start=\(startText) inList=\(found)\n".write(to: file, atomically: true, encoding: .utf8)
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            let removed = store.debugRemoveEvent(identifier: identifier)
            let text = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
            try? (text + "removed=\(removed)\n").write(to: file, atomically: true, encoding: .utf8)
        }
    }
    #endif
}

/// 권한이 거부된 상태: 폼 대신 안내와 설정 열기
struct AddEventLocked: View {
    @ObservedObject var calendar: CalendarStore
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "lock.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Theme.clipboard))
            Text("캘린더 접근 권한이 필요해요")
                .font(.suit(15, .bold))
            HStack(spacing: 8) {
                Button("닫기", action: onClose)
                    .buttonStyle(.plain)
                    .font(.suit(13, .bold))
                    .foregroundStyle(Theme.textGray)
                    .padding(.horizontal, 8)
                Button { calendar.openPrivacySettings() } label: {
                    Text("설정 열기")
                        .font(.suit(13, .extrabold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .background(Capsule().fill(Theme.clipboard))
                }
                .buttonStyle(PressableStyle())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onExitCommand(perform: onClose)
    }
}

/// 그날 시간표(배경 #0C0C0D, 모서리 26): 고른 시각 1시간 전부터 5시간, 한 줄 35pt.
/// 새 일정은 강조색 블록, 그날 다른 일정은 회색 블록(겹치는지 보이게), 종일이면 맨 위 "종일" 블록.
private struct DayTimeline: View {
    let title: String
    let start: Int
    let length: EventDraft.Length
    let others: [CalEvent]

    private let row: CGFloat = 35
    private let hours = 5
    private let labelWidth: CGFloat = 52
    private let cal = CalendarStore.koreanCalendar

    private var firstHour: Int { min(max(start / 60 - 1, 0), 24 - hours) }

    var body: some View {
        let first = firstHour
        VStack(spacing: 0) {
            if length == .allDay {
                block(title: title.isEmpty ? "새 일정" : title, detail: "종일", color: Theme.accent, dark: true)
                    .frame(height: 30)
                    .padding(.bottom, 6)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            ZStack(alignment: .topLeading) {
                // 시간 줄
                VStack(spacing: 0) {
                    ForEach(0..<hours, id: \.self) { index in
                        HStack(alignment: .top, spacing: 6) {
                            Text(Self.hourLabel(first + index))
                                .font(.suit(11, .semibold))
                                .foregroundStyle(Theme.textGray)
                                .frame(width: labelWidth - 6, alignment: .leading)
                                .offset(y: -6)
                            Rectangle().fill(Color(hex: 0x1E1E21)).frame(height: 1)
                        }
                        .frame(height: row, alignment: .top)
                    }
                }
                // 그날 다른 일정(회색)
                ForEach(others.filter { !$0.isAllDay }) { event in
                    if let frame = frame(for: event, first: first) {
                        block(title: event.title, detail: nil, color: Theme.switchOff, dark: false)
                            .frame(height: frame.height)
                            .offset(y: frame.minY)
                            .padding(.leading, labelWidth)
                    }
                }
                // 새 일정(강조색)
                if length != .allDay, let frame = newFrame(first: first) {
                    block(
                        title: title.isEmpty ? "새 일정" : title,
                        detail: EventDraft.timeText(start) + " – " + EventDraft.timeText((start + length.rawValue) % (24 * 60)),
                        color: Theme.accent, dark: true
                    )
                    .frame(height: frame.height)
                    .offset(y: frame.minY)
                    .padding(.leading, labelWidth)
                    .shadow(color: Theme.accent.opacity(0.35), radius: 10, y: 6)
                }
            }
            // 첫 시간 글자가 잘리지 않게 위를 조금 띄운다.
            .padding(.top, 6)
            .frame(height: row * CGFloat(hours) + 6, alignment: .top)
            .clipped()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color(hex: 0x0C0C0D)))
        .animation(Motion.reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.45, dampingFraction: 0.8), value: start)
        .animation(Motion.reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.45, dampingFraction: 0.8), value: length)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("시간표, 새 일정 \(EventDraft.timeText(start))")
    }

    private func block(title: String, detail: String?, color: Color, dark: Bool) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.suit(12, .extrabold))
                .lineLimit(1)
            if let detail {
                Text(detail)
                    .font(.suit(10, .semibold))
                    .opacity(0.75)
                    .lineLimit(1)
            }
        }
        .foregroundStyle(dark ? Color.black : Theme.textLightGray)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(color))
    }

    /// 새 일정 블록 자리(보이는 범위로 자름)
    private func newFrame(first: Int) -> CGRect? {
        clip(startMinutes: start, endMinutes: start + length.rawValue, first: first)
    }

    private func frame(for event: CalEvent, first: Int) -> CGRect? {
        let dayStart = cal.startOfDay(for: event.start)
        let s = Int(event.start.timeIntervalSince(dayStart) / 60)
        let e = Int(event.end.timeIntervalSince(dayStart) / 60)
        return clip(startMinutes: s, endMinutes: max(e, s + 15), first: first)
    }

    private func clip(startMinutes: Int, endMinutes: Int, first: Int) -> CGRect? {
        let top = first * 60, bottom = (first + hours) * 60
        let s = max(startMinutes, top), e = min(endMinutes, bottom)
        guard e > s else { return nil }
        let y = CGFloat(s - top) / 60 * row
        let h = max(CGFloat(e - s) / 60 * row - 2, 14)
        return CGRect(x: 0, y: y + 1, width: 0, height: h)
    }

    static func hourLabel(_ hour: Int) -> String {
        let half = hour < 12 ? "오전" : "오후"
        let shown = hour % 12 == 0 ? 12 : hour % 12
        return "\(half) \(shown)시"
    }
}
