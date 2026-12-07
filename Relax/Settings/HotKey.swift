import Carbon.HIToolbox
import Foundation

/// 노치를 열고 닫는 전역 단축키. Carbon RegisterEventHotKey 라 손쉬운 사용 권한이 필요 없다.
@MainActor
final class HotKeyCenter: ObservableObject {
    static let shared = HotKeyCenter()

    /// 단축키를 눌렀을 때
    var onPress: (() -> Void)?
    /// 다른 앱이 이미 쓰고 있어 등록하지 못했으면 true
    @Published private(set) var isTaken = false

    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    /// 저장된 값으로 다시 건다.
    func apply(_ shortcut: NotchShortcut = .saved) {
        if let hotKey {
            UnregisterEventHotKey(hotKey)
            self.hotKey = nil
        }
        guard let combo = Self.combo(for: shortcut) else {
            if isTaken { isTaken = false }
            return
        }
        installHandlerIfNeeded()
        // 'RLAX'
        let id = EventHotKeyID(signature: OSType(0x524C_4158), id: 1)
        let status = RegisterEventHotKey(combo.key, combo.modifiers, id, GetApplicationEventTarget(), 0, &hotKey)
        let taken = status != noErr
        if isTaken != taken { isTaken = taken }
    }

    nonisolated static func combo(for shortcut: NotchShortcut) -> (key: UInt32, modifiers: UInt32)? {
        switch shortcut {
        case .off: nil
        case .optionSpace: (UInt32(kVK_Space), UInt32(optionKey))
        case .shiftCommandSpace: (UInt32(kVK_Space), UInt32(shiftKey | cmdKey))
        }
    }

    private func installHandlerIfNeeded() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { HotKeyCenter.shared.onPress?() }
            }
            return noErr
        }, 1, &spec, nil, &handler)
    }
}
