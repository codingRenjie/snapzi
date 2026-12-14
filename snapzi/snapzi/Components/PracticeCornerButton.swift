import SwiftUI

/// 三段练习左上角返回、右上角下一题。规格和 1-2 的两颗圆按钮一样。
enum PracticeCornerButton {
    static func back(scale: CGFloat, action: @escaping () -> Void) -> some View {
        SnapZiCircleButton(
            assetName: "IconBack",
            size: SnapZiCanvas.CornerButton.diameter * scale,
            accessibilityTitle: "返回",
            action: action
        )
        .padding(.top, SnapZiCanvas.CornerButton.top * scale)
        .padding(.leading, SnapZiCanvas.CornerButton.edge * scale)
    }

    static func next(
        scale: CGFloat,
        playsTap: Bool = false,
        title: String = "下一题",
        action: @escaping () -> Void
    ) -> some View {
        SnapZiCircleButton(
            systemName: "arrow.right",
            size: SnapZiCanvas.CornerButton.diameter * scale,
            accessibilityTitle: title,
            playsTap: playsTap,
            action: action
        )
        .padding(.top, SnapZiCanvas.CornerButton.top * scale)
        .padding(.trailing, SnapZiCanvas.CornerButton.edge * scale)
    }
}
