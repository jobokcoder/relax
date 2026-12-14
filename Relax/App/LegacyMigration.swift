import Foundation

/// 앱 식별자가 예전 식별자 → `com.jobokcoder.relax` 로 바뀌었다(0.1.0 다음).
/// 처음 켤 때 한 번, 예전 식별자에 남은 설정(UserDefaults)과 보관함 · 메모 폴더를 새 자리로 옮긴다.
enum LegacyMigration {
    static let oldBundleID = "com.jobokcoder.relax"
    private static let doneKey = "migration.fromOldIDDone"

    static func runIfNeeded(defaults: UserDefaults = .standard, fileManager: FileManager = .default) {
        guard let newID = Bundle.main.bundleIdentifier, newID != oldBundleID,
              !defaults.bool(forKey: doneKey) else { return }
        defer { defaults.set(true, forKey: doneKey) }

        // 설정: 새 쪽에 이미 있는 값은 건드리지 않는다.
        if let old = UserDefaults(suiteName: oldBundleID)?.persistentDomain(forName: oldBundleID) {
            for (key, value) in old where defaults.object(forKey: key) == nil {
                defaults.set(value, forKey: key)
            }
        }

        // 보관함 파일 · 메모: 새 폴더가 아직 없을 때만 통째로 옮긴다(목록은 상대 경로라 그대로 쓴다).
        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let oldFolder = support.appendingPathComponent(oldBundleID, isDirectory: true)
        let newFolder = support.appendingPathComponent(newID, isDirectory: true)
        if fileManager.fileExists(atPath: oldFolder.path), !fileManager.fileExists(atPath: newFolder.path) {
            try? fileManager.moveItem(at: oldFolder, to: newFolder)
        }
    }
}
