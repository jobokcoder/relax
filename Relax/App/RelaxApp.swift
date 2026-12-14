import SwiftUI

/// Relax — 노치를 다이내믹 아일랜드처럼 쓰는 앱.
/// Dock 아이콘 · 메뉴 막대 아이콘 없이(LSUIElement) 노치 패널 창만 띄운다.
@main
struct RelaxApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // 창은 AppDelegate 가 직접 만든다. SwiftUI 장면은 비워 둔다.
        Settings { EmptyView() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var notchManager: NotchManager?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 보관함 · 설정을 읽기 전에 예전 식별자의 데이터를 옮긴다.
        LegacyMigration.runIfNeeded()
        FontRegistry.registerBundledFonts()
        NSApp.setActivationPolicy(.accessory)

        let manager = NotchManager()
        manager.start()
        notchManager = manager
    }
}
