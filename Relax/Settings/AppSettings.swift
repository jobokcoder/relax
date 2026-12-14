import Foundation
import Observation
import ServiceManagement
import SwiftUI

/// 추천 강조색 (개발 지시문 2-2 의 네 가지 + 추가 네 가지). 앞 네 개는 설정 카드에 바로 보인다.
/// 그 밖의 색은 "직접 고르기"(색상 · 진하기)로 정하고 "#RRGGBB" 로 저장한다.
enum AccentChoice: String, CaseIterable, Identifiable {
    case orange, lime, pink, white, sky, violet, mint, yellow

    static let storageKey = "accentColor"
    /// 설정 카드에 바로 보이는 추천 색
    static let cardChoices: [AccentChoice] = [.orange, .lime, .pink, .white]

    var id: String { rawValue }

    var hex: UInt32 {
        switch self {
        case .orange: 0xFF7A1A
        case .lime: 0xC6F05A
        case .pink: 0xFF6FA8
        case .white: 0xFFFFFF
        case .sky: 0x5AB8FF
        case .violet: 0xB69CFF
        case .mint: 0x4FE3B5
        case .yellow: 0xFFD23F
        }
    }

    var name: String {
        switch self {
        case .orange: L("주황")
        case .lime: L("라임")
        case .pink: L("분홍")
        case .white: L("흰색")
        case .sky: L("하늘")
        case .violet: L("보라")
        case .mint: L("민트")
        case .yellow: L("노랑")
        }
    }
}

/// 강조색 저장 값 ↔ 색. 저장 값은 추천 색 이름("orange") 또는 직접 고른 색("#4FE3B5").
enum AccentColor {
    static let fallback: UInt32 = AccentChoice.orange.hex

    nonisolated static func hex(from stored: String?) -> UInt32 {
        guard let stored else { return fallback }
        if let choice = AccentChoice(rawValue: stored) { return choice.hex }
        if stored.hasPrefix("#"), stored.count == 7, let value = UInt32(stored.dropFirst(), radix: 16) { return value }
        return fallback
    }

    /// 추천 색과 같으면 그 이름으로, 아니면 "#RRGGBB" 로 저장한다.
    nonisolated static func stored(for hex: UInt32) -> String {
        AccentChoice.allCases.first { $0.hex == hex }?.rawValue ?? String(format: "#%06X", hex)
    }

    nonisolated static var savedHex: UInt32 { hex(from: UserDefaults.standard.string(forKey: AccentChoice.storageKey)) }

    /// 직접 고르기: 색상(0~1) · 진하기(0~1). 검은 노치 위에서 잘 보이게 밝기는 1로 둔다.
    nonisolated static func hex(hue: Double, saturation: Double) -> UInt32 {
        let h = (hue.truncatingRemainder(dividingBy: 1) + 1).truncatingRemainder(dividingBy: 1) * 6
        let s = min(max(saturation, 0), 1)
        let c = s, x = c * (1 - abs(h.truncatingRemainder(dividingBy: 2) - 1)), m = 1 - c
        let (r, g, b): (Double, Double, Double) = switch Int(h) {
        case 0: (c, x, 0)
        case 1: (x, c, 0)
        case 2: (0, c, x)
        case 3: (0, x, c)
        case 4: (x, 0, c)
        default: (c, 0, x)
        }
        func byte(_ v: Double) -> UInt32 { UInt32(((v + m) * 255).rounded()) }
        return byte(r) << 16 | byte(g) << 8 | byte(b)
    }

    /// 색 → (색상, 진하기). 슬라이더를 지금 색에 맞춰 놓을 때 쓴다.
    nonisolated static func hueSaturation(of hex: UInt32) -> (hue: Double, saturation: Double) {
        let r = Double((hex >> 16) & 0xFF) / 255, g = Double((hex >> 8) & 0xFF) / 255, b = Double(hex & 0xFF) / 255
        let maxV = max(r, g, b), minV = min(r, g, b), delta = maxV - minV
        let saturation = maxV == 0 ? 0 : delta / maxV
        guard delta > 0 else { return (0, saturation) }
        var hue: Double
        if maxV == r { hue = ((g - b) / delta).truncatingRemainder(dividingBy: 6) }
        else if maxV == g { hue = (b - r) / delta + 2 }
        else { hue = (r - g) / delta + 4 }
        hue /= 6
        if hue < 0 { hue += 1 }
        return (hue, saturation)
    }
}

/// 지금 강조색. `Theme.accent` 가 이 값을 읽으므로, 바꾸면 그 색을 쓰는 화면이 모두 바로 다시 그려진다
/// (Observation 은 화면을 그릴 때 읽은 값을 따라가서 다시 그린다).
@MainActor @Observable
final class AccentStore {
    static let shared = AccentStore()
    private(set) var hex = AccentColor.savedHex

    /// 저장하고 바로 반영한다.
    func set(_ hex: UInt32) {
        UserDefaults.standard.set(AccentColor.stored(for: hex), forKey: AccentChoice.storageKey)
        if hex != self.hex { self.hex = hex }
    }

    /// 다른 곳에서 UserDefaults 값을 바꾼 뒤 부른다.
    func reload() {
        let saved = AccentColor.savedHex
        if saved != hex { hex = saved }
    }
}

/// 접힌 노치에 보일 알림 종류별 스위치 (설정 3-9). 기본은 모두 켬.
enum CollapsedNoticeSetting: String, CaseIterable, Identifiable {
    case eventSoon, timer, notices, music

    var id: String { rawValue }
    var storageKey: String { "collapsed." + rawValue }

    var title: String {
        switch self {
        case .eventSoon: L("일정 10분 전")
        case .timer: L("타이머")
        case .notices: L("메신저 알림")
        case .music: L("음악 재생")
        }
    }

    var isOn: Bool { UserDefaults.standard.object(forKey: storageKey) as? Bool ?? true }
}

/// 보관함에 넣을 때: 복사(원본은 그 자리에 남음, 기본) · 이동(원본을 보관함으로 옮김)
enum ShelfAddMode: String, CaseIterable, Identifiable {
    case copy, move

    static let storageKey = "shelf.addMode"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .copy: L("복사")
        case .move: L("이동")
        }
    }

    nonisolated static var saved: ShelfAddMode {
        UserDefaults.standard.string(forKey: storageKey).flatMap(Self.init(rawValue:)) ?? .copy
    }
}

/// 로그인 시 자동 실행 (설정 3-9). 시스템에 등록된 상태가 기준이라 따로 저장하지 않는다.
enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// 바꾼 뒤의 실제 상태를 돌려준다(시스템이 거절하면 그대로).
    @discardableResult
    static func set(_ enabled: Bool) -> Bool {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            // 승인이 필요하면 시스템 설정의 로그인 항목 화면을 연다.
            if enabled, SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        }
        return isEnabled
    }
}

// MARK: 더 보기 (노치 열기 · 단축키 · 알림 탭 · 날씨)

/// 노치 여는 방식: 올리면 바로(기본) · 잠깐 머무르면 · 눌러야
enum NotchOpenMode: String, CaseIterable, Identifiable {
    case instant, dwell, click

    static let storageKey = "notch.openMode"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .instant: "cursorarrow.rays"
        case .dwell: "hourglass"
        case .click: "cursorarrow.click"
        }
    }

    var title: String {
        switch self {
        case .instant: L("바로")
        case .dwell: L("머무르면")
        case .click: L("누르면")
        }
    }

    var caption: String {
        switch self {
        case .instant: L("마우스를 올리면 바로 열려요")
        case .dwell: L("마우스를 0.6초 올려 두면 열려요")
        case .click: L("노치를 눌러야 열려요")
        }
    }

    /// 마우스를 올린 뒤 펼치기까지 기다리는 시간. 누르기면 nil(올려도 펼치지 않음).
    var hoverDelay: TimeInterval? {
        switch self {
        case .instant: 0.15
        case .dwell: 0.6
        case .click: nil
        }
    }

    nonisolated static var saved: NotchOpenMode {
        UserDefaults.standard.string(forKey: storageKey).flatMap(Self.init(rawValue:)) ?? .instant
    }
}

/// 노치를 열고 닫는 단축키(어디서든). 기본은 끔.
enum NotchShortcut: String, CaseIterable, Identifiable {
    case off, optionSpace, shiftCommandSpace

    static let storageKey = "notch.shortcut"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: L("끔")
        case .optionSpace: "⌥ Space"
        case .shiftCommandSpace: "⇧⌘ Space"
        }
    }

    var spokenTitle: String {
        switch self {
        case .off: L("단축키 끔")
        case .optionSpace: L("옵션 스페이스")
        case .shiftCommandSpace: L("시프트 커맨드 스페이스")
        }
    }

    nonisolated static var saved: NotchShortcut {
        UserDefaults.standard.string(forKey: storageKey).flatMap(Self.init(rawValue:)) ?? .off
    }
}

/// 메신저 알림이 접힌 노치에 보이는 시간(초): 3 · 5(기본) · 8
enum NoticeShowDuration: Int, CaseIterable, Identifiable {
    case short = 3, normal = 5, long = 8

    static let storageKey = "notices.showSeconds"

    var id: Int { rawValue }
    var title: String { L("\(rawValue)초") }
    var seconds: TimeInterval { TimeInterval(rawValue) }

    nonisolated static var saved: NoticeShowDuration {
        NoticeShowDuration(rawValue: UserDefaults.standard.integer(forKey: storageKey)) ?? .normal
    }
}

/// 알림 탭 목록에 남기는 기간: 6시간 · 하루(기본) · 3일
enum NoticeKeepWindow: Int, CaseIterable, Identifiable {
    case sixHours = 6, day = 24, threeDays = 72

    static let storageKey = "notices.keepHours"

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .sixHours: L("6시간")
        case .day: L("하루")
        case .threeDays: L("3일")
        }
    }

    var interval: TimeInterval { TimeInterval(rawValue) * 60 * 60 }

    nonisolated static var saved: NoticeKeepWindow {
        NoticeKeepWindow(rawValue: UserDefaults.standard.integer(forKey: storageKey)) ?? .day
    }
}

/// 날씨: 보이기(기본 켬) · 온도 단위(기본 °C)
enum WeatherSetting {
    static let enabledKey = "weather.enabled"
    static let unitKey = "weather.unit"

    enum Unit: String, CaseIterable, Identifiable {
        case celsius, fahrenheit
        var id: String { rawValue }
        var title: String { self == .celsius ? "°C" : "°F" }
    }

    nonisolated static var isEnabled: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }

    nonisolated static var unit: Unit {
        UserDefaults.standard.string(forKey: unitKey).flatMap(Unit.init(rawValue:)) ?? .celsius
    }

    /// 섭씨 값을 고른 단위의 반올림 정수로
    nonisolated static func degrees(_ celsius: Double, unit: Unit = unit) -> Int {
        let value = unit == .celsius ? celsius : celsius * 9 / 5 + 32
        return Int(value.rounded())
    }
}

/// 앱 정보: "1.0 (1)"
enum AppInfo {
    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "–"
        let build = info?["CFBundleVersion"] as? String
        return build.map { "\(short) (\($0))" } ?? short
    }
}
