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
    /// 가상 노치는 그 화면의 메뉴 막대 높이 — 맥북 노치처럼 메뉴 막대에 딱 맞게 붙는다.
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
        // 메뉴 막대 높이 = 화면 위 끝 - 쓸 수 있는 영역 위 끝. 메뉴 막대 자동 숨김이면 0 이라 시스템 값을 쓴다.
        let menuBarHeight = frame.maxY - screen.visibleFrame.maxY
        let height = menuBarHeight > 0 ? menuBarHeight : NSStatusBar.system.thickness
        return NotchGeometry(kind: .virtual, centerX: frame.midX, topY: frame.maxY, cameraWidth: 0, cameraHeight: height)
    }
}
