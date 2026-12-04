import SwiftUI

/// 노치 모양 전체를 하나로 그린다: 위쪽 가장자리에 붙은 몸통 + 양쪽 어깨 곡선(오목) + 둥근 바닥.
///
/// `rect` 의 위쪽 가운데에 붙어서 그려진다. 폭 · 높이 · 바닥 반지름 · 어깨 반지름이
/// 모두 `animatableData` 라서 접힘 ↔ 펼침이 하나의 모양으로 자연스럽게 변한다.
/// 어깨는 몸통 바깥(왼쪽 L−rs ~ L, 오른쪽 R ~ R+rs)에 붙는다.
struct NotchShape: Shape {
    var width: CGFloat
    var height: CGFloat
    var bottomRadius: CGFloat
    var shoulderRadius: CGFloat

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(AnimatablePair(width, height), AnimatablePair(bottomRadius, shoulderRadius)) }
        set {
            width = newValue.first.first
            height = newValue.first.second
            bottomRadius = newValue.second.first
            shoulderRadius = newValue.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        // 원호를 3차 베지어로 근사할 때 쓰는 값
        let k: CGFloat = 0.5523
        let w = max(0, width)
        let h = max(0, height)
        let rb = max(0, min(bottomRadius, h, w / 2))
        let rs = max(0, min(shoulderRadius, h))

        let top = rect.minY
        let bottom = top + h
        let left = rect.midX - w / 2
        let right = rect.midX + w / 2

        var p = Path()
        // 왼쪽 어깨: 위 가장자리에서 시작해 몸통 옆면으로 오목하게 내려온다.
        p.move(to: CGPoint(x: left - rs, y: top))
        p.addCurve(
            to: CGPoint(x: left, y: top + rs),
            control1: CGPoint(x: left - rs + k * rs, y: top),
            control2: CGPoint(x: left, y: top + rs - k * rs)
        )
        // 왼쪽 옆면 → 왼쪽 아래 둥근 모서리
        p.addLine(to: CGPoint(x: left, y: bottom - rb))
        p.addCurve(
            to: CGPoint(x: left + rb, y: bottom),
            control1: CGPoint(x: left, y: bottom - rb + k * rb),
            control2: CGPoint(x: left + rb - k * rb, y: bottom)
        )
        // 바닥 → 오른쪽 아래 둥근 모서리
        p.addLine(to: CGPoint(x: right - rb, y: bottom))
        p.addCurve(
            to: CGPoint(x: right, y: bottom - rb),
            control1: CGPoint(x: right - rb + k * rb, y: bottom),
            control2: CGPoint(x: right, y: bottom - rb + k * rb)
        )
        // 오른쪽 옆면 → 오른쪽 어깨
        p.addLine(to: CGPoint(x: right, y: top + rs))
        p.addCurve(
            to: CGPoint(x: right + rs, y: top),
            control1: CGPoint(x: right, y: top + rs - k * rs),
            control2: CGPoint(x: right + rs - k * rs, y: top)
        )
        p.closeSubpath()
        return p
    }
}

#Preview("노치 모양") {
    VStack(spacing: 40) {
        NotchShape(width: 360, height: 32, bottomRadius: 14, shoulderRadius: 22)
            .fill(.black)
            .frame(width: 500, height: 40)
        NotchShape(width: 360, height: 6, bottomRadius: 6, shoulderRadius: 6)
            .fill(.black)
            .frame(width: 500, height: 10)
        NotchShape(width: 780, height: 256, bottomRadius: 56, shoulderRadius: 48)
            .fill(.black)
            .frame(width: 900, height: 260)
    }
    .padding()
    .background(Color(hex: 0xE9EBEF))
}
