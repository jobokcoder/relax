import AppKit

/// 화면 하나의 노치 위치. 좌표는 모두 전역 화면 좌표(왼쪽 아래 원점)다.
struct NotchGeometry: Equatable {
    enum Kind: Equatable {
        /// 실제 카메라 노치가 있는 화면(맥북)
        case hardware
        /// 노치 없는 외장 모니터 — 가상 노치를 띄운다
        case virtual
    }

    let kind: Kind
    /// 노치 가운데 x
    let centerX: CGFloat
    /// 화면 위쪽 가장자리 y (= screen.frame.maxY)
    let topY: CGFloat
    /// 실제 노치(카메라 자리) 폭. 가상 노치는 0.
    let cameraWidth: CGFloat
    /// 실제 노치 높이(= safeAreaInsets.top).
    /// 가상 노치는 연결된 맥북 화면의 노치 높이를 빌려 써서 두 화면의 노치 크기를 맞춘다(없으면 0).
    let cameraHeight: CGFloat

    var isVirtual: Bool { kind == .virtual }

    /// 실제 노치 폭은 `auxiliaryTopLeftArea` / `auxiliaryTopRightArea` 로 계산한다.
    /// 두 영역의 좌표계가 문서에 분명하지 않아서 폭만 쓰고, 위치는 화면 frame 기준으로 잡는다.
    static func detect(on screen: NSScreen) -> NotchGeometry {
        let frame = screen.frame
        if screen.safeAreaInsets.top > 0,
           let leftArea = screen.auxiliaryTopLeftArea,
           let rightArea = screen.auxiliaryTopRightArea {
            let minX = frame.minX + leftArea.width
            let maxX = frame.maxX - rightArea.width
            if maxX > minX {
                return NotchGeometry(
                    kind: .hardware,
                    centerX: (minX + maxX) / 2,
                    topY: frame.maxY,
                    cameraWidth: maxX - minX,
                    cameraHeight: screen.safeAreaInsets.top
                )
            }
        }
        let hardwareHeight = NSScreen.screens.map(\.safeAreaInsets.top).max() ?? 0
        return NotchGeometry(kind: .virtual, centerX: frame.midX, topY: frame.maxY, cameraWidth: 0, cameraHeight: hardwareHeight)
    }
}
