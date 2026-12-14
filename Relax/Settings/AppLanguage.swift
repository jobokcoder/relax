import Foundation

/// 앱 언어(설정 › 더 보기): 시스템 따라가기(기본) · 한국어 · English.
/// SwiftUI 글자는 루트의 `.environment(\.locale, AppLanguage.locale)` 로, 코드에서 만드는 글자는 `L(_:)` 로 바뀐다.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, ko, en

    static let storageKey = "appLanguage"

    var id: String { rawValue }

    /// 고르기 칸 이름: 시스템만 번역하고, 언어 이름은 그 언어로 쓴다.
    var title: String {
        switch self {
        case .system: L("시스템")
        case .ko: "한국어"
        case .en: "English"
        }
    }

    nonisolated static var saved: AppLanguage {
        UserDefaults.standard.string(forKey: storageKey).flatMap(Self.init(rawValue:)) ?? .system
    }

    /// 실제로 쓰는 언어 코드("ko" 또는 "en"). 시스템이면 맥 언어 순서에서 앱이 가진 언어를 고른다.
    nonisolated static var code: String { code(for: saved) }

    nonisolated static func code(for language: AppLanguage) -> String {
        switch language {
        case .ko: return "ko"
        case .en: return "en"
        case .system:
            // 단위 테스트는 맥 언어와 상관없이 한국어(기준 언어)로 돌린다.
            if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return "ko" }
            let preferred = Bundle.preferredLocalizations(from: ["ko", "en"], forPreferences: Locale.preferredLanguages)
            return preferred.first ?? "ko"
        }
    }

    nonisolated static var isEnglish: Bool { code == "en" }

    /// 날짜 · 숫자 형식에 쓰는 Locale. 지역은 맥 설정을 따른다(영어 + 한국 → en_KR).
    nonisolated static var locale: Locale { locale(for: code) }

    nonisolated static func locale(for code: String) -> Locale {
        if let region = Locale.current.region?.identifier {
            return Locale(identifier: "\(code)_\(region)")
        }
        return Locale(identifier: code == "en" ? "en_US" : "ko_KR")
    }

    /// 고른 언어의 번역 묶음(ko.lproj · en.lproj). 없으면 앱 묶음.
    nonisolated static var bundle: Bundle { bundle(for: code) }

    nonisolated static func bundle(for code: String) -> Bundle {
        lock.lock()
        defer { lock.unlock() }
        if let cached = bundles[code] { return cached }
        let found = Bundle.main.path(forResource: code, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
        bundles[code] = found
        return found
    }

    private nonisolated(unsafe) static var bundles: [String: Bundle] = [:]
    private nonisolated static let lock = NSLock()
}

/// 코드에서 만드는 화면 글자(String)를 고른 언어로. 키는 한국어 원문, 번역은 Localizable.xcstrings.
nonisolated func L(_ key: String.LocalizationValue) -> String {
    String(localized: key, bundle: AppLanguage.bundle, locale: AppLanguage.locale)
}

/// 고른 언어로 날짜 쓰기. 템플릿("MMMMd" 등)은 언어마다 알맞은 순서로 바뀐다(ko "12월 8일", en "December 8").
enum AppDate {
    nonisolated static func string(_ date: Date, template: String, code: String = AppLanguage.code) -> String {
        formatter(template: template, code: code).string(from: date)
    }

    nonisolated static func formatter(template: String, code: String = AppLanguage.code) -> DateFormatter {
        let key = code + "|" + template
        lock.lock()
        defer { lock.unlock() }
        if let cached = cache[key] { return cached }
        let formatter = DateFormatter()
        formatter.locale = AppLanguage.locale(for: code)
        formatter.setLocalizedDateFormatFromTemplate(template)
        cache[key] = formatter
        return formatter
    }

    /// 언어마다 다른 템플릿을 쓸 때(영어는 짧게 등)
    nonisolated static func formatter(ko: String, en: String) -> DateFormatter {
        let code = AppLanguage.code
        return formatter(template: code == "en" ? en : ko, code: code)
    }

    /// 월요일부터 요일 머리글. 한국어 "월", 영어는 short 면 "Mon", 아니면 "M".
    nonisolated static func weekdayHeaders(short: Bool) -> [String] {
        let code = AppLanguage.code
        let formatter = formatter(template: "EEE", code: code)
        let symbols = (code == "en" && short ? formatter.shortStandaloneWeekdaySymbols : formatter.veryShortStandaloneWeekdaySymbols) ?? []
        guard symbols.count == 7 else { return ["월", "화", "수", "목", "금", "토", "일"] }
        return Array(symbols[1...]) + [symbols[0]]
    }

    private nonisolated(unsafe) static var cache: [String: DateFormatter] = [:]
    private nonisolated static let lock = NSLock()
}
