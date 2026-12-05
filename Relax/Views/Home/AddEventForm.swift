import AppKit
import SwiftUI

/// 달력 › 일정 카드가 커진 큰 폼(달력 · 요약 칸을 덮음, 패딩 18).
/// 윗줄: 닫기 · "새 일정" · 안내 · 캘린더 칩 · 저장. 본문 왼쪽: 제목 · 설명(여러 줄), 오른쪽(360): 날짜 · 시간 · 빠른 시간 · 길이.
/// 제목에서 Return 저장, 설명에서 Return 줄바꿈 · ⌘Return 저장, Esc 닫기.
struct AddEventForm: View {
    @ObservedObject var calendar: CalendarStore
    /// 고른 날(날짜 스테퍼 · 칩으로 바꾸면 달력의 고른 날도 같이 바뀌고, 달이 넘어가면 달도 따라감)
    @Binding var day: Date
    /// 기간의 끝 날(하루면 nil). 큰 달력에서 끌거나 팝업 달력에서 끌면 생긴다.
    @Binding var endDay: Date?
    let onClose: () -> Void

    @State private var title = ""
    @State private var notes = ""
    @State private var hintShown = false
    @State private var start = 0
    @State private var length = EventDraft.Length.hour
    @State private var flash = false
    @State private var error: String?
    @State private var saving = false
    /// 날짜 팝업 달력이 열렸는지
    @State private var picking = false
    @AppStorage(CalendarStore.lastCalendarKey) private var calendarID = ""
    @FocusState private var titleFocused: Bool
    @FocusState private var notesFocused: Bool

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
                    notesField
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                settingsColumn
                    .frame(width: 360)
                    .overlay {
                        // 날짜 팝업: 오른쪽 설정 칸을 사방 6pt 넘게 덮는다.
                        if picking {
                            MiniCalendarPopup(start: day, end: endDay, onPick: pick) { closePicker() }
                                .padding(-6)
                                .transition(
                                    .scale(scale: 0.9, anchor: .top)
                                        .combined(with: .offset(y: 6))
                                        .combined(with: .opacity)
                                )
                                .zIndex(1)
                        }
                    }
            }
            .frame(maxHeight: .infinity)
        }
        .onAppear(perform: prepare)
        .onExitCommand(perform: escape)
    }

    /// 팝업 애니메이션: 스프링(동작 줄이기면 짧은 페이드)
    private var popupMotion: Animation {
        Motion.reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.36, dampingFraction: 0.8)
    }

    /// Esc · 닫기 X: 팝업이 열려 있으면 팝업만 닫는다.
    private func escape() {
        if picking { closePicker() } else { onClose() }
    }

    private func closePicker() {
        withAnimation(popupMotion) { picking = false }
    }

    /// 팝업에서 고른 날 · 기간. 기간이면 길이는 종일.
    private func pick(_ start: Date, _ end: Date?) {
        withAnimation(Motion.ease) {
            day = start
            endDay = end
            if end != nil { length = .allDay }
        }
        closePicker()
    }

    // MARK: 줄

    /// 윗줄(34): 닫기 X · "새 일정" · 안내 · 캘린더 칩 · 저장
    private var header: some View {
        HStack(spacing: 10) {
            Button(action: escape) {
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
            // 안내: 열릴 때 아래에서 위로 올라온다.
            Text("Enter 저장 · Esc 닫기")
                .font(.suit(12, .semibold))
                .foregroundStyle(Color(hex: 0x76767C))
                .opacity(hintShown ? 1 : 0)
                .offset(y: hintShown ? 0 : 8)
            calendarMenu
            saveButton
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

    /// 설명(선택, 여러 줄): 남은 높이를 채운다. 저장할 때 일정의 메모(notes)에 넣는다.
    private var notesField: some View {
        TextEditor(text: $notes)
            .font(.suit(14, .semibold))
            .lineSpacing(4)
            .scrollContentBackground(.hidden)
            .scrollIndicators(.never)
            .focused($notesFocused)
            .padding(.horizontal, 17)
            .padding(.vertical, 10)
            .overlay(alignment: .topLeading) {
                if notes.isEmpty {
                    Text("설명 · 장소나 메모 (선택)")
                        .font(.suit(14, .semibold))
                        .foregroundStyle(Color(hex: 0x5C5C62))
                        .padding(.horizontal, 22)
                        .padding(.vertical, 14)
                        .allowsHitTesting(false)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color(hex: 0x0C0C0D))
                    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.pill, lineWidth: 1.5))
            )
            .accessibilityLabel("설명")
    }

    /// 오른쪽 설정(360): 날짜 줄 · 시간 · 빠른 시간 · 길이, 위아래로 고르게
    private var settingsColumn: some View {
        let today = Date()
        let tomorrow = cal.date(byAdding: .day, value: 1, to: today) ?? today
        let timeOn = length != .allDay
        return VStack(spacing: 0) {
            HStack(spacing: 6) {
                dateStepper
                // 기간이면 두 칩 모두 꺼짐, 누르면 그 날 하나로 돌아간다.
                QuickChip(title: "오늘", selected: endDay == nil && cal.isDate(day, inSameDayAs: today), height: 40) { setDay(today) }
                QuickChip(title: "내일", selected: endDay == nil && cal.isDate(day, inSameDayAs: tomorrow), height: 40) { setDay(tomorrow) }
            }
            Spacer(minLength: 6)
            timeStepper
            Spacer(minLength: 6)
            HStack(spacing: 6) {
                ForEach(Self.quickTimes, id: \.minutes) { item in
                    QuickChip(title: item.title, selected: timeOn && start == item.minutes, height: 32, fill: true) {
                        setTime(item.minutes)
                    }
                }
            }
            Spacer(minLength: 6)
            lengthPicker
        }
        .frame(maxHeight: .infinity)
    }

    /// 날짜 줄의 글: 하루면 "12월 5일 금요일", 기간이면 "12월 8일 – 11일 · 4일"
    private var dateText: String {
        if let endDay, let text = EventDraft.rangeText(day, endDay, calendar: cal) { return text }
        return Self.dayText.string(from: day)
    }

    /// ‹ [달력 아이콘 날짜] › : 화살표는 하루씩(기간이면 기간 전체를) 옮기고, 가운데를 누르면 팝업 달력
    private var dateStepper: some View {
        HStack(spacing: 0) {
            stepIcon("chevron.left", label: "하루 앞", disabled: false) { moveDay(-1) }
            Button { withAnimation(popupMotion) { picking.toggle() } } label: {
                HStack(spacing: 6) {
                    Image(systemName: "calendar")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.clipboard)
                    Text(dateText)
                        .font(.suit(13, .extrabold))
                        .minimumScaleFactor(0.8)
                        .lineLimit(1)
                        .contentTransition(.numericText())
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("날짜 \(dateText), 달력 열기")
            stepIcon("chevron.right", label: "하루 뒤", disabled: false) { moveDay(1) }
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

    /// 저장 버튼(윗줄, 높이 34). 제목이 비면 꺼진다. ⌘Return 으로도 저장.
    private var saveButton: some View {
        Button(action: save) {
            Text("캘린더에 저장")
                .font(.suit(13, .extrabold))
                .foregroundStyle(canSave ? Color.black : Theme.textGray)
                .padding(.horizontal, 18)
                .frame(height: 34)
                .background(
                    Capsule().fill(canSave ? Theme.accent : Theme.subCircle)
                        .shadow(color: Theme.accent.opacity(canSave ? 0.45 : 0), radius: 10, y: 6)
                )
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .keyboardShortcut(.return, modifiers: .command)
        .disabled(!canSave)
        .animation(Motion.ease, value: canSave)
        .overlay(alignment: .bottomTrailing) {
            // 저장 오류: 버튼 아래 한 줄
            if let error {
                Text(error)
                    .font(.suit(11, .semibold))
                    .foregroundStyle(Color(hex: 0xFF6B6B))
                    .lineLimit(1)
                    .fixedSize()
                    .offset(y: 16)
                    .transition(.opacity)
            }
        }
    }

    static let quickTimes: [(title: String, minutes: Int)] = [
        ("오전 9시", 9 * 60), ("정오", 12 * 60), ("오후 3시", 15 * 60), ("저녁 7시", 19 * 60),
    ]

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

    /// 하루씩 옮기기. 기간이면 시작 · 끝을 함께 옮긴다.
    private func moveDay(_ delta: Int) {
        guard let next = cal.date(byAdding: .day, value: delta, to: day) else { return }
        withAnimation(Motion.ease) {
            day = next
            if let end = endDay { endDay = cal.date(byAdding: .day, value: delta, to: end) }
        }
    }

    /// 칩: 그 날 하나로(기간을 지운다)
    private func setDay(_ target: Date) {
        withAnimation(Motion.ease) {
            day = target
            endDay = nil
        }
    }

    private func setTime(_ minutes: Int) {
        withAnimation(Motion.ease) {
            start = minutes
            if length == .allDay { length = .hour }
        }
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
        // 큰 달력에서 끌어 온 기간이면 종일로 시작
        if endDay != nil { length = .allDay }
        #if DEBUG
        if let text = UserDefaults.standard.string(forKey: "RelaxDebugAddEvent") {
            title = text
            readTime(from: text)
            notes = UserDefaults.standard.string(forKey: "RelaxDebugAddEventNotes")?.replacingOccurrences(of: "\\n", with: "\n") ?? ""
            // `-RelaxDebugAddEventQuick YES`: 칩으로 내일 · 저녁 7시를 고른 것처럼
            if UserDefaults.standard.bool(forKey: "RelaxDebugAddEventQuick") {
                setDay(cal.date(byAdding: .day, value: 1, to: Date()) ?? Date())
                setTime(19 * 60)
            }
            // `-RelaxDebugAddEventRange 4`: 큰 달력에서 고른 날부터 4일을 끌어 온 것처럼(종일)
            let span = UserDefaults.standard.integer(forKey: "RelaxDebugAddEventRange")
            if span > 1 {
                endDay = cal.date(byAdding: .day, value: span - 1, to: day)
                length = .allDay
            }
            // `-RelaxDebugAddEventPicker YES`: 날짜 팝업을 연 채로
            if UserDefaults.standard.bool(forKey: "RelaxDebugAddEventPicker") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { withAnimation(popupMotion) { picking = true } }
            }
            // 화면이 여러 개면 폼도 여러 개라 한 번만 저장한다.
            if UserDefaults.standard.bool(forKey: "RelaxDebugAddEventSave"), !Self.debugSaved {
                Self.debugSaved = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { save() }
            }
        }
        #endif
        // 패널이 key 가 된 다음에 포커스를 준다.
        DispatchQueue.main.async { titleFocused = true }
        withAnimation((Motion.reduceMotion ? Animation.easeOut(duration: 0.2) : Animation.spring(response: 0.45, dampingFraction: 0.86)).delay(0.3)) {
            hintShown = true
        }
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
            let identifier = try calendar.addEvent(
                title: title, day: day, endDay: endDay, startMinutes: start, length: length, calendarID: chosen?.id, notes: notes
            )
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
        let saved = store.eventStore.event(withIdentifier: identifier)
        let shownDays = (0..<10).compactMap { cal.date(byAdding: .day, value: $0 - 1, to: day) }
            .filter { date in store.events(on: date).contains { $0.title == title.trimmingCharacters(in: .whitespaces) } }
            .map { cal.component(.day, from: $0) }
        let detail = "startDate=\(saved?.startDate.description(with: Locale(identifier: "ko_KR")) ?? "-") endDate=\(saved?.endDate.description(with: Locale(identifier: "ko_KR")) ?? "-") allDay=\(saved?.isAllDay ?? false) shownDays=\(shownDays) notes=\(saved?.notes?.replacingOccurrences(of: "\n", with: "⏎") ?? "-") location=\(saved?.location ?? "-")"
        try? "saved id=\(identifier) start=\(startText) inList=\(found) \(detail)\n".write(to: file, atomically: true, encoding: .utf8)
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

/// 빠른 선택 칩(높이 32). 고른 칩은 흰 바탕에 검정 글자.
private struct QuickChip: View {
    let title: String
    let selected: Bool
    var height: CGFloat = 32
    /// 줄 안에서 같은 폭으로 나눠 가질지
    var fill = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.suit(13, .bold))
                .foregroundStyle(selected ? Color.black : Theme.textLightGray)
                .lineLimit(1)
                .padding(.horizontal, fill ? 0 : 14)
                .frame(maxWidth: fill ? .infinity : nil)
                .frame(height: height)
                .background(Capsule().fill(selected ? Color.white : Theme.pill))
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .animation(Motion.ease, value: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
