import AppKit
import CoreText
import SwiftUI

/// 앱에 넣은 SUIT(SIL OFL) 글꼴을 등록한다. 등록에 실패하면 시스템 글꼴로 대신한다.
enum FontRegistry {
    private(set) static var suitAvailable = false

    static func registerBundledFonts() {
        let urls = Bundle.main.urls(forResourcesWithExtension: "otf", subdirectory: nil) ?? []
        for url in urls {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        suitAvailable = NSFont(name: SUITWeight.bold.postScriptName, size: 12) != nil
    }
}

/// SUIT 굵기 500 · 600 · 700 · 800
enum SUITWeight {
    case medium, semibold, bold, extrabold

    var postScriptName: String {
        switch self {
        case .medium: "SUIT-Medium"
        case .semibold: "SUIT-SemiBold"
        case .bold: "SUIT-Bold"
        case .extrabold: "SUIT-ExtraBold"
        }
    }

    var systemWeight: Font.Weight {
        switch self {
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        case .extrabold: .heavy
        }
    }
}

extension Font {
    static func suit(_ size: CGFloat, _ weight: SUITWeight = .medium) -> Font {
        if FontRegistry.suitAvailable {
            return .custom(weight.postScriptName, fixedSize: size)
        }
        return .system(size: size, weight: weight.systemWeight)
    }
}
