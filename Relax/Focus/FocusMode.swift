import AppKit

/// 맥 집중 모드(방해 금지) 켜고 끄기.
///
/// 비공개 DoNotDisturb 프레임워크는 애플 전용 권한이 없으면 데몬이 거절한다(macOS 27 에서 확인).
/// 그래서 사용자가 만들어 둔 단축어 두 개를 `shortcuts run` 으로 실행한다.
///   - "Relax 집중 켜기": 집중 모드 설정 → 방해 금지 켜기
///   - "Relax 집중 끄기": 집중 모드 설정 → 방해 금지 끄기
/// 단축어가 없으면 앱에 넣어 둔 서명된 단축어 파일을 열어 준다(단축어 앱에서 '추가'만 누르면 됨).
/// 제어 센터에서 직접 바꾸면 이 표시와 어긋날 수 있다(현재 상태를 읽는 공식 방법이 없음).
@MainActor
final class FocusMode: ObservableObject {
    static let shared = FocusMode()

    static let onShortcut = "Relax 집중 켜기"
    static let offShortcut = "Relax 집중 끄기"
    static let storageKey = "focusMode"

    @Published private(set) var isOn: Bool
    /// 단축어 실행 중
    @Published private(set) var isBusy = false
    /// 단축어가 없어서 실패함 → 다음에 누르면 설치 창을 연다
    @Published private(set) var needsSetup = false

    /// 테스트에서 바꿔 끼운다. 단축어 이름을 받아 성공 여부를 돌려준다.
    var runner: (String) async -> Bool = FocusMode.runShortcut

    init() {
        isOn = UserDefaults.standard.bool(forKey: Self.storageKey)
    }

    func toggle() {
        guard !isBusy else { return }
        if needsSetup {
            needsSetup = false
            Task { await installMissingShortcuts() }
            return
        }
        let want = !isOn
        // 누르자마자 색이 바뀌게 먼저 바꾸고, 실패하면 되돌린다.
        isOn = want
        isBusy = true
        Task {
            let ok = await runner(want ? Self.onShortcut : Self.offShortcut)
            isBusy = false
            if ok {
                needsSetup = false
                UserDefaults.standard.set(want, forKey: Self.storageKey)
            } else {
                isOn = !want
                needsSetup = true
            }
        }
    }

    /// 아직 없는 단축어만 단축어 앱으로 연다. 사용자가 '단축어 추가'를 누르면 끝.
    func installMissingShortcuts() async {
        let existing = Set(await Self.listShortcuts().map(\.precomposedStringWithCanonicalMapping))
        for name in [Self.onShortcut, Self.offShortcut] where !existing.contains(name) {
            guard let url = Bundle.main.url(forResource: name, withExtension: "shortcut") else { continue }
            NSWorkspace.shared.open(url)
            // 두 창이 한꺼번에 뜨면 하나가 묻힐 수 있어서 조금 띄운다.
            try? await Task.sleep(nanoseconds: 1_200_000_000)
        }
    }

    nonisolated static func listShortcuts() async -> [String] {
        await withCheckedContinuation { continuation in
            let process = Process()
            let pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            process.arguments = ["list"]
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            process.terminationHandler = { _ in
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                let names = String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
                continuation.resume(returning: names)
            }
            do {
                try process.run()
            } catch {
                continuation.resume(returning: [])
            }
        }
    }

    /// 파일에서 가져온 단축어는 한글이 자모로 쪼개진(NFD) 이름으로 저장된다.
    /// `shortcuts run` 은 글자 그대로 비교하므로, 목록에서 실제 이름을 찾아 그대로 넘긴다.
    nonisolated static func runShortcut(_ name: String) async -> Bool {
        let actual = await listShortcuts().first {
            $0.precomposedStringWithCanonicalMapping == name.precomposedStringWithCanonicalMapping
        }
        guard let actual else { return false }
        return await run(actual)
    }

    nonisolated private static func run(_ name: String) async -> Bool {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            process.arguments = ["run", name]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus == 0) }
            do {
                try process.run()
            } catch {
                continuation.resume(returning: false)
            }
        }
    }
}
