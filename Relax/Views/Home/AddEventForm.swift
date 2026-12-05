import AppKit
import SwiftUI

/// 달력 › 일정 카드가 커진 큰 폼(달력 · 요약 칸을 덮음, 패딩 18, 전체 폭 한 칸).
/// 윗줄: 닫기 · "새 일정" · 안내 · 캘린더 칩. 본문: 제목 · 장소나 메모 · 날짜/시간/길이 · 빠른 선택 칩과 저장.
/// Return 저장, Esc 닫기, Tab 으로 제목 ↔ 장소.
struct AddEventForm: View {
    @ObservedObject var calendar: CalendarStore
    /// 고른 날(날짜 스테퍼 · 칩으로 바꾸면 달력의 고른 날도 같이 바뀌고, 달이 넘어가면 달도 따라감)
    @Binding var day: Date
    let onClose: () -> Void

    @State private var title = ""
    @State private var place = ""
    @State private var hintShown = false
    @State private var start = 0
    @State private var length = EventDraft.Length.hour
    @State private var flash = false
    @State private var error: String?
    @State private var saving = false
    @AppStorage(CalendarStore.lastCalendarKey) private var calendarID = ""
    @FocusState private var titleFocused: Bool
    @FocusState private var placeFocused: Bool

    private let cal = CalendarStore.koreanCalendar
    private var canSave: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !saving }

    private var choices: [CalendarChoice] { calendar.writableCalendars }
    private var chosen: CalendarChoice? {
        choices.first { $0.id == calendarID } ?? choices.first { $0.id == calendar.defaultCalendarID } ?? choices.first
    }

    var body: some View {
        VStack(spacing: 8) {
            header
            titleField
            placeField
            HStack(spacing: 8) {
                dateStepper
                timeStepper
                lengthPicker
            }
            bottomRow
        }
        .onAppear(perform: prepare)
        .onExitCommand(perform: onClose)
    }

    // MARK: 줄

    /// 윗줄(34): 닫기 X · "새 일정" · 안내 · 캘린더 칩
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
            // 안내: 열릴 때 아래에서 위로 올라온다.
            Text("Enter 저장 · Esc 닫기")
                .font(.suit(12, .semibold))
                .foregroundStyle(Color(hex: 0x76767C))
                .opacity(hintShown ? 1 : 0)
                .offset(y: hintShown ? 0 : 8)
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

    /// 장소나 메모(선택): 저장할 때 일정의 위치(location)에 넣는다.
    private var placeField: some View {
        TextField("", text: $place, prompt: Text("장소나 메모 (선택)").foregroundColor(Color(hex: 0x5C5C62)))
            .textFieldStyle(.plain)
            .font(.suit(14, .semibold))
            .focused($placeFocused)
            .onSubmit(save)
            .padding(.horizontal, 20)
            .frame(height: 40)
            .background(
                Capsule().fill(Color(hex: 0x0C0C0D))
                    .overlay(Capsule().strokeBorder(Theme.pill, lineWidth: 1.5))
            )
            .accessibilityLabel("장소나 메모")
    }

    /// ‹ 12월 5일 금요일 › (하루씩)
    private var dateStepper: some View {
        HStack(spacing: 0) {
            stepIcon("chevron.left", label: "하루 앞", disabled: false) { moveDay(-1) }
            Text(Self.dayText.string(from: day))
                .font(.suit(13, .bold))
                .minimumScaleFactor(0.85)
                .lineLimit(1)
                .contentTransition(.numericText())
                .frame(maxWidth: .infinity)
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

    /// 맨 아래 줄: 빠른 선택 칩(오늘 · 내일 | 오전 9시 · 정오 · 오후 3시 · 저녁 7시) · 저장 오류 · 캘린더에 저장
    private var bottomRow: some View {
        let today = Date()
        let tomorrow = cal.date(byAdding: .day, value: 1, to: today) ?? today
        let timeOn = length != .allDay
        return HStack(spacing: 6) {
            QuickChip(title: "오늘", selected: cal.isDate(day, inSameDayAs: today)) { setDay(today) }
            QuickChip(title: "내일", selected: cal.isDate(day, inSameDayAs: tomorrow)) { setDay(tomorrow) }
            Rectangle().fill(Theme.subCircle).frame(width: 1, height: 18).padding(.horizontal, 2)
            ForEach(Self.quickTimes, id: \.minutes) { item in
                QuickChip(title: item.title, selected: timeOn && start == item.minutes) { setTime(item.minutes) }
            }
            Spacer(minLength: 8)
            if let error {
                Text(error)
                    .font(.suit(12, .semibold))
                    .foregroundStyle(Color(hex: 0xFF6B6B))
                    .lineLimit(1)
                    .transition(.opacity)
            }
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
        .frame(height: 40)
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

    private func moveDay(_ delta: Int) {
        guard let next = cal.date(byAdding: .day, value: delta, to: day) else { return }
        withAnimation(Motion.ease) { day = next }
    }

    private func setDay(_ target: Date) {
        withAnimation(Motion.ease) { day = target }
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
        #if DEBUG
        if let text = UserDefaults.standard.string(forKey: "RelaxDebugAddEvent") {
            title = text
            readTime(from: text)
            place = UserDefaults.standard.string(forKey: "RelaxDebugAddEventPlace") ?? ""
            // `-RelaxDebugAddEventQuick YES`: 칩으로 내일 · 저녁 7시를 고른 것처럼
            if UserDefaults.standard.bool(forKey: "RelaxDebugAddEventQuick") {
                setDay(cal.date(byAdding: .day, value: 1, to: Date()) ?? Date())
                setTime(19 * 60)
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
                title: title, day: day, startMinutes: start, length: length, calendarID: chosen?.id, location: place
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
        let detail = "startDate=\(saved?.startDate.description(with: Locale(identifier: "ko_KR")) ?? "-") location=\(saved?.location ?? "-")"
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
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.suit(13, .bold))
                .foregroundStyle(selected ? Color.black : Theme.textLightGray)
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(Capsule().fill(selected ? Color.white : Theme.pill))
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .animation(Motion.ease, value: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
