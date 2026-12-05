import AppKit
import SwiftUI

/// 달력 › 일정 카드 안의 일정 추가 폼(카드 크기 그대로, 안쪽 330×150).
/// 1줄 제목 · 2줄 시간 스테퍼 + 길이 · 3줄 캘린더 · 취소 · 저장. Return 저장, Esc 취소.
struct AddEventForm: View {
    @ObservedObject var calendar: CalendarStore
    let day: Date
    let onClose: () -> Void

    @State private var title = ""
    @State private var start = 0
    @State private var length = EventDraft.Length.hour
    @State private var flash = false
    @State private var error: String?
    @State private var saving = false
    @AppStorage(CalendarStore.lastCalendarKey) private var calendarID = ""
    @FocusState private var titleFocused: Bool

    private var canSave: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !saving }

    private var choices: [CalendarChoice] { calendar.writableCalendars }
    private var chosen: CalendarChoice? {
        choices.first { $0.id == calendarID } ?? choices.first { $0.id == calendar.defaultCalendarID } ?? choices.first
    }

    var body: some View {
        VStack(spacing: 8) {
            titleField
            HStack(spacing: 8) {
                timeStepper
                lengthPicker
            }
            .opacity(1)
            HStack(spacing: 8) {
                calendarMenu
                Spacer(minLength: 0)
                Button("취소", action: onClose)
                    .buttonStyle(.plain)
                    .font(.suit(13, .bold))
                    .foregroundStyle(Theme.textGray)
                    .padding(.horizontal, 6)
                    .keyboardShortcut(.cancelAction)
                Button(action: save) {
                    Text("캘린더에 저장")
                        .font(.suit(13, .extrabold))
                        .foregroundStyle(canSave ? Color.black : Theme.textGray)
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .background(Capsule().fill(canSave ? Theme.accent : Theme.subCircle))
                        .contentShape(Capsule())
                }
                .buttonStyle(PressableStyle())
                .disabled(!canSave)
                .animation(Motion.ease, value: canSave)
            }
        }
        .overlay(alignment: .bottomLeading) {
            // 저장 오류: 폼 아래(카드 안쪽 여백)에 한 줄
            if let error {
                Text(error)
                    .font(.suit(11, .semibold))
                    .foregroundStyle(Color(hex: 0xFF6B6B))
                    .lineLimit(1)
                    .padding(.leading, 8)
                    .offset(y: 13)
                    .transition(.opacity)
            }
        }
        .onAppear(perform: prepare)
        .onExitCommand(perform: onClose)
    }

    // MARK: 줄

    private var titleField: some View {
        TextField("", text: $title, prompt: Text("일정 제목 · 예: 오후 3시 회의").foregroundColor(Color(hex: 0x5C5C62)))
            .textFieldStyle(.plain)
            .font(.suit(14, .bold))
            .focused($titleFocused)
            .onSubmit(save)
            .padding(.horizontal, 16)
            .frame(height: 38)
            .background(
                Capsule().fill(Color(hex: 0x0C0C0D))
                    .overlay(Capsule().strokeBorder(titleFocused ? Theme.pressedTab.opacity(1.6) : Theme.pressedTab, lineWidth: 1.5))
            )
            .onChange(of: title) { _, text in readTime(from: text) }
            .accessibilityLabel("일정 제목")
    }

    private var timeStepper: some View {
        HStack(spacing: 0) {
            stepButton("minus", label: "15분 앞으로", by: -EventDraft.stepMinutes)
            Text(length == .allDay ? "하루 종일" : EventDraft.timeText(start))
                .font(.suit(13, .bold))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(start)))
                .foregroundStyle(length == .allDay ? Theme.textGray : Theme.textWhite)
                .frame(minWidth: 72)
            stepButton("plus", label: "15분 뒤로", by: EventDraft.stepMinutes)
        }
        .frame(height: 34)
        .background(
            Capsule().fill(Theme.pill)
                .overlay(Capsule().strokeBorder(Theme.accent.opacity(flash ? 1 : 0), lineWidth: 1.5))
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("시작 시각 \(EventDraft.timeText(start))")
    }

    private func stepButton(_ symbol: String, label: String, by delta: Int) -> some View {
        Button {
            withAnimation(Motion.ease) { start = min(max(0, start + delta), EventDraft.lastStart) }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Theme.textLightGray)
                .frame(width: 30, height: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .disabled(length == .allDay)
        .accessibilityLabel(label)
    }

    private var lengthPicker: some View {
        HStack(spacing: 2) {
            ForEach(EventDraft.Length.allCases) { option in
                let selected = option == length
                Button { withAnimation(Motion.ease) { length = option } } label: {
                    Text(option.title)
                        .font(.suit(12, .bold))
                        .foregroundStyle(selected ? Theme.textWhite : Theme.textGray)
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .background(Capsule().fill(selected ? Theme.pressedTab : .clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .frame(height: 34)
        .background(Capsule().fill(Color(hex: 0x0C0C0D)))
    }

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
            .padding(.leading, 8)
            .frame(height: 32)
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("캘린더: \(chosen?.title ?? "")")
    }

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
