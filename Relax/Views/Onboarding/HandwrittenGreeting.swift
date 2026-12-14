import CoreText
import SwiftUI

/// 손글씨로 써지는 인사("안녕하세요"): 글자 테두리를 따라 그린 뒤 속을 채우고, 강조색 밑줄을 긋는다.
/// 글꼴은 맥에 들어 있는 '나눔손글씨 펜'을 켜서 쓴다. 못 켜면 SUIT 로 쓴다.
struct HandwrittenGreeting: View {
    let text: String
    @State private var font: CTFont = HandwritingFont.current
    @State private var stroke: CGFloat = 0
    @State private var fill: Double = 0
    @State private var swash: CGFloat = 0

    var body: some View {
        let glyphs = GlyphPath(text: text, font: font)
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                glyphs.fill(Theme.textWhite).opacity(fill)
                glyphs.trim(from: 0, to: stroke).stroke(Theme.textWhite, lineWidth: 1.3)
            }
            .frame(width: glyphs.size.width, height: glyphs.size.height)
            SwashLine()
                .trim(from: 0, to: swash)
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .frame(width: glyphs.size.width + 8, height: 8)
                .offset(x: 2, y: -2)
        }
        .accessibilityElement()
        .accessibilityLabel(text)
        .accessibilityAddTraits(.isHeader)
        .onAppear(perform: play)
        .task {
            // 글꼴을 켜는 데 시간이 걸리면 켜진 뒤 다시 쓴다.
            guard await HandwritingFont.activate() else { return }
            let next = HandwritingFont.current
            guard CTFontCopyPostScriptName(next) != CTFontCopyPostScriptName(font) else { return }
            font = next
            play()
        }
    }

    private func play() {
        guard !Motion.reduceMotion else {
            stroke = 1; fill = 1; swash = 1
            return
        }
        stroke = 0; fill = 0; swash = 0
        withAnimation(.timingCurve(0.45, 0.1, 0.3, 1, duration: 1.6).delay(0.3)) { stroke = 1 }
        withAnimation(.easeOut(duration: 0.45).delay(1.7)) { fill = 1 }
        withAnimation(.timingCurve(0.45, 0.1, 0.3, 1, duration: 0.6).delay(1.8)) { swash = 1 }
    }
}

/// 글자 모양을 그대로 Path 로 바꾼 것(왼쪽부터 순서대로 그려진다).
private struct GlyphPath: Shape {
    let glyphs: Path
    let size: CGSize

    init(text: String, font: CTFont) {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
        let ascent = CTFontGetAscent(font)
        let descent = CTFontGetDescent(font)
        let width = CTLineGetTypographicBounds(line, nil, nil, nil)
        let result = CGMutablePath()
        for run in (CTLineGetGlyphRuns(line) as? [CTRun]) ?? [] {
            let attributes = CTRunGetAttributes(run) as NSDictionary
            let runFont = attributes[kCTFontAttributeName] as! CTFont // swiftlint:disable:this force_cast
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetPositions(run, CFRange(), &positions)
            for index in 0..<count {
                guard let glyph = CTFontCreatePathForGlyph(runFont, glyphs[index], nil) else { continue }
                // 글꼴 좌표(위가 +)를 화면 좌표(아래가 +)로 뒤집는다.
                let flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: positions[index].x, ty: ascent - positions[index].y)
                result.addPath(glyph, transform: flip)
            }
        }
        glyphs = Path(result)
        size = CGSize(width: ceil(width), height: ceil(ascent + descent))
    }

    func path(in rect: CGRect) -> Path { glyphs }
}

/// 글씨 아래 살짝 휘어진 밑줄
private struct SwashLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        path.move(to: CGPoint(x: w * 0.02, y: rect.maxY - 1))
        path.addCurve(
            to: CGPoint(x: w * 0.98, y: rect.maxY - 2),
            control1: CGPoint(x: w * 0.32, y: rect.minY + 1),
            control2: CGPoint(x: w * 0.7, y: rect.minY + 1)
        )
        return path
    }
}

/// '나눔손글씨 펜'(NanumPen). macOS 에 내려받기 글꼴로 들어 있어 켜기만 하면 된다.
enum HandwritingFont {
    static let postScriptName = "NanumPen"

    @MainActor static var current: CTFont {
        if let font = NSFont(name: postScriptName, size: 64) { return font as CTFont }
        return (NSFont(name: SUITWeight.extrabold.postScriptName, size: 40) ?? .boldSystemFont(ofSize: 40)) as CTFont
    }

    /// 글꼴을 켠다. 이미 켜져 있거나 켜지면 true.
    @MainActor static func activate() async -> Bool {
        if NSFont(name: postScriptName, size: 12) != nil { return true }
        let descriptor = CTFontDescriptorCreateWithAttributes([kCTFontNameAttribute: postScriptName] as CFDictionary)
        return await withCheckedContinuation { continuation in
            var resumed = false
            let lock = NSLock()
            func finish(_ ok: Bool) {
                lock.lock(); defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: ok)
            }
            let started = CTFontDescriptorMatchFontDescriptorsWithProgressHandler([descriptor] as CFArray, nil) { state, _ in
                switch state {
                case .didFinish:
                    finish(NSFont(name: postScriptName, size: 12) != nil)
                case .didFailWithError:
                    finish(false)
                default:
                    break
                }
                return true
            }
            if !started { finish(false) }
        }
    }
}
