import AppKit
import SwiftUI

/// 디자인 토큰 (개발 지시문 2-2).
enum Theme {
    static let panel = Color(hex: 0x000000)
    static let card = Color(hex: 0x161618)
    static let pill = Color(hex: 0x232326)
    static let pressedTab = Color(hex: 0x2E2E33)
    static let subCircle = Color(hex: 0x2A2A2E)
    static let tickOff = Color(hex: 0x45454B)
    static let switchOff = Color(hex: 0x3A3A3F)

    static let textWhite = Color(hex: 0xFFFFFF)
    static let textGray = Color(hex: 0xA8A8AE)
    static let textLightGray = Color(hex: 0xC4C4CA)

    static let accentDefault = Color(hex: 0xFF7A1A)
    /// 지금 쓰는 강조색(설정에서 고름). 바꾸면 이 값을 읽은 화면이 바로 다시 그려진다.
    @MainActor static var accent: Color { Color(hex: AccentStore.shared.choice.hex) }
    static let file = Color(hex: 0xFFD04D)
    static let clipboard = Color(hex: 0x6DB2FF)
    static let slack = Color(hex: 0xB69CFF)
    static let success = Color(hex: 0x7EE0A1)
}

/// 크기 · 모서리 (개발 지시문 2-2, 2-3).
enum Metrics {
    // 접힌 노치 — 폭 360 고정. 내용이 많아도 아래로만 늘어난다.
    static let collapsedWidth: CGFloat = 360
    static let collapsedHeight: CGFloat = 32
    static let collapsedBottomRadius: CGFloat = 14
    static let collapsedShoulder: CGFloat = 22

    // 노치 없는 화면의 가상 노치(쉬는 동안 보이는 턱)
    static let virtualRestHeight: CGFloat = 6
    static let virtualRestRadius: CGFloat = 6

    // 펼친 패널
    static let expandedWidth: CGFloat = 780
    static let expandedBottomRadius: CGFloat = 56
    static let expandedShoulder: CGFloat = 48
    static let topRowHeight: CGFloat = 46
    static let inset: CGFloat = 16
    static let cardGap: CGFloat = 10
    static let cardRadius: CGFloat = 36

    /// 패널 창 크기: 가장 큰 펼침(달력 342) + 어깨 + 그림자 여유.
    static let windowWidth: CGFloat = expandedWidth + expandedShoulder * 2 + 160
    static let windowHeight: CGFloat = 440 + 140
}

/// 움직임 규칙 (개발 지시문 5장). "동작 줄이기"가 켜져 있으면 짧은 페이드로 바꾼다.
enum Motion {
    static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// 펼침 · 커짐: 탄력 있는 스프링(살짝 넘쳤다 돌아옴)
    static var expand: Animation {
        reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.45, dampingFraction: 0.72)
    }

    /// 접힘: 넘침 없이 빠르게
    static var collapse: Animation {
        reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.38, dampingFraction: 0.9)
    }

    /// 색 · 배경 전환: cubic-bezier(.32,.72,0,1)
    static var ease: Animation {
        reduceMotion ? .easeOut(duration: 0.2) : .timingCurve(0.32, 0.72, 0, 1, duration: 0.45)
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}
