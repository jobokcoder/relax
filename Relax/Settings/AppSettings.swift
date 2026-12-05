import Foundation
import Observation
import ServiceManagement
import SwiftUI

/// 강조색 네 가지 (개발 지시문 2-2): 주황 · 라임 · 분홍 · 흰색
enum AccentChoice: String, CaseIterable, Identifiable {
    case orange, lime, pink, white

    static let storageKey = "accentColor"

    var id: String { rawValue }

    var hex: UInt32 {
        switch self {
        case .orange: 0xFF7A1A
        case .lime: 0xC6F05A
        case .pink: 0xFF6FA8
        case .white: 0xFFFFFF
        }
    }

    var name: String {
        switch self {
        case .orange: "주황"
        case .lime: "라임"
        case .pink: "분홍"
        case .white: "흰색"
        }
    }

    static var saved: AccentChoice {
        UserDefaults.standard.string(forKey: storageKey).flatMap(Self.init(rawValue:)) ?? .orange
    }
}

/// 지금 강조색. `Theme.accent` 가 이 값을 읽으므로, 바꾸면 그 색을 쓰는 화면이 모두 바로 다시 그려진다
/// (Observation 은 화면을 그릴 때 읽은 값을 따라가서 다시 그린다).
@MainActor @Observable
final class AccentStore {
    static let shared = AccentStore()
    private(set) var choice = AccentChoice.saved

    /// 설정 화면이 `@AppStorage` 값을 바꾼 뒤 부른다.
    func reload() {
        let saved = AccentChoice.saved
        if saved != choice { choice = saved }
    }
}

/// 접힌 노치에 보일 알림 종류별 스위치 (설정 3-9). 기본은 모두 켬.
enum CollapsedNoticeSetting: String, CaseIterable, Identifiable {
    case eventSoon, timer, notices, music

    var id: String { rawValue }
    var storageKey: String { "collapsed." + rawValue }

    var title: String {
        switch self {
        case .eventSoon: "일정 10분 전"
        case .timer: "타이머"
        case .notices: "메신저 알림"
        case .music: "음악 재생"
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
        case .copy: "복사"
        case .move: "이동"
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
