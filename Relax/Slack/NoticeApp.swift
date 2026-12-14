import AppKit
import SwiftUI

/// 알림을 받는 앱 하나: 이름 · 색 · 아이콘.
/// 색은 그 앱의 대표 색(검은 노치 위에서 잘 보이게 조금 밝힌 값)이고, 모르는 앱은 아이콘에서 뽑는다.
struct NoticeApp: Identifiable, Equatable {
    let bundleID: String
    /// 앱을 못 찾을 때 쓰는 이름(한국어 원문 · 번역 키)
    let baseName: String
    let color: UInt32

    init(bundleID: String, name: String, color: UInt32) {
        self.bundleID = bundleID
        baseName = name
        self.color = color
    }

    /// 고른 언어의 이름(카카오톡 → KakaoTalk)
    var name: String { L(String.LocalizationValue(baseName)) }

    var id: String { bundleID }

    /// 기본으로 켜 두는 앱(사용자 선택 2026-12-05: 자주 쓰는 메신저와 메일).
    /// 같은 앱의 다른 판(새 Teams · 텔레그램 데스크톱 등)도 함께 넣었다.
    nonisolated static let known: [NoticeApp] = [
        NoticeApp(bundleID: SlackWatcher.slackBundleID, name: "Slack", color: 0xB69CFF),
        NoticeApp(bundleID: "com.kakao.KakaoTalkMac", name: "카카오톡", color: 0xFEE500),
        NoticeApp(bundleID: "com.apple.MobileSMS", name: "메시지", color: 0x34C759),
        NoticeApp(bundleID: "com.apple.mail", name: "메일", color: 0x4AA3FF),
        NoticeApp(bundleID: "com.microsoft.teams2", name: "Teams", color: 0x8B93F0),
        NoticeApp(bundleID: "com.microsoft.teams", name: "Teams", color: 0x8B93F0),
        NoticeApp(bundleID: "com.hnc.Discord", name: "Discord", color: 0x8891F7),
        NoticeApp(bundleID: "ru.keepcoder.Telegram", name: "텔레그램", color: 0x2AABEE),
        NoticeApp(bundleID: "org.telegram.desktop", name: "텔레그램", color: 0x2AABEE),
        NoticeApp(bundleID: "jp.naver.line.mac", name: "LINE", color: 0x06C755),
        NoticeApp(bundleID: "net.whatsapp.WhatsApp", name: "WhatsApp", color: 0x25D366),
    ]

    /// 받을 앱 목록을 담는 UserDefaults 키(7단계 설정 화면에서 고름)
    nonisolated static let defaultsKey = "noticeApps"

    nonisolated static var enabledBundleIDs: [String] {
        UserDefaults.standard.stringArray(forKey: defaultsKey) ?? known.map(\.bundleID)
    }

    nonisolated static func fallbackName(for bundleID: String) -> String {
        known.first { $0.bundleID == bundleID }?.name ?? L("알림")
    }

    // MARK: 화면에 쓰는 이름 · 색 · 아이콘

    struct Look {
        let name: String
        let color: Color
        let icon: NSImage?
    }

    @MainActor private static var cache: [String: Look] = [:]

    /// 알림을 띄우기 전에 불러 둔다(아이콘을 읽는 데 시간이 조금 걸려서).
    @MainActor static func prepare(_ bundleID: String) { _ = look(for: bundleID) }

    @MainActor static func look(for bundleID: String) -> Look {
        // 언어를 바꾸면 이름이 달라지므로 언어별로 기억한다.
        let cacheKey = AppLanguage.code + "|" + bundleID
        if let cached = cache[cacheKey] { return cached }
        let known = known.first { $0.bundleID == bundleID }
        let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        let icon = appURL.map { NSWorkspace.shared.icon(forFile: $0.path) }
        let installedName = appURL.map { FileManager.default.displayName(atPath: $0.path) }
            .map { $0.hasSuffix(".app") ? String($0.dropLast(4)) : $0 }
        let color = known.map { Color(hex: $0.color) }
            ?? icon.flatMap(iconColor).map { Color(nsColor: $0) }
            ?? Theme.slack
        let look = Look(name: known?.name ?? installedName ?? L("알림"), color: color, icon: icon)
        cache[cacheKey] = look
        return look
    }

    /// 모르는 앱: 아이콘을 작게 그려서 가장 또렷한 색을 고르고, 검은 바탕에서 보이게 밝힌다.
    private static func iconColor(_ icon: NSImage) -> NSColor? {
        let size = 12
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        icon.draw(in: NSRect(x: 0, y: 0, width: size, height: size))
        NSGraphicsContext.restoreGraphicsState()
        var best: (score: CGFloat, color: NSColor)?
        for x in 0..<size {
            for y in 0..<size {
                guard let pixel = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                      pixel.alphaComponent > 0.8 else { continue }
                let score = pixel.saturationComponent * pixel.brightnessComponent
                if score > (best?.score ?? 0.15) { best = (score, pixel) }
            }
        }
        guard let color = best?.color else { return nil }
        return NSColor(hue: color.hueComponent, saturation: min(color.saturationComponent, 0.75),
                       brightness: max(color.brightnessComponent, 0.85), alpha: 1)
    }
}

/// 설정에서 켜고 끄는 단위: 이름이 같은 앱(새 Teams · 옛 Teams 등)은 하나로 묶는다.
struct NoticeAppGroup: Identifiable, Equatable {
    let name: String
    let bundleIDs: [String]

    var id: String { name }
    /// 이 맥에 깔린 판을 먼저 쓴다(아이콘 · 이름용).
    var primaryID: String {
        bundleIDs.first { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil } ?? bundleIDs[0]
    }
    var isInstalled: Bool { bundleIDs.contains { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil } }
    var isEnabled: Bool { !Set(bundleIDs).isDisjoint(with: NoticeApp.enabledBundleIDs) }

    static var all: [NoticeAppGroup] {
        var groups: [NoticeAppGroup] = []
        for app in NoticeApp.known {
            if let index = groups.firstIndex(where: { $0.name == app.name }) {
                groups[index] = NoticeAppGroup(name: app.name, bundleIDs: groups[index].bundleIDs + [app.bundleID])
            } else {
                groups.append(NoticeAppGroup(name: app.name, bundleIDs: [app.bundleID]))
            }
        }
        return groups
    }

    static var enabledCount: Int { all.filter(\.isEnabled).count }

    /// 켜고 끈 결과를 UserDefaults "noticeApps" 에 저장한다.
    func setEnabled(_ enabled: Bool) {
        var ids = NoticeApp.enabledBundleIDs.filter { !bundleIDs.contains($0) }
        if enabled { ids += bundleIDs }
        UserDefaults.standard.set(ids, forKey: NoticeApp.defaultsKey)
    }
}
