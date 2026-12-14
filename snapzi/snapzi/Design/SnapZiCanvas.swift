import CoreGraphics

/// 1-1 画布（`docs/measure/1-1.png`）定下的共用尺寸。
/// 宽 1194 点，和 11 英寸 iPad 横屏一致。其他页面用 `scale` 按自己的屏幕宽缩放。
enum SnapZiCanvas {
    static let width: CGFloat = 1194
    /// 1-1 和 1-4 左黄右米的宽度比。
    static let yellowShare: CGFloat = 0.64

    static func scale(for screenWidth: CGFloat) -> CGFloat {
        screenWidth / width
    }

    /// 靠在屏幕角上的圆按钮。比页面中部的首页、拍照小一号。
    enum CornerButton {
        static let diameter: CGFloat = 100
        /// 离屏幕顶边。
        static let top: CGFloat = 28
        /// 离屏幕侧边。
        static let edge: CGFloat = 60
    }

    /// 带图标和文字的腰形按钮。1-1 的「学新字」「复习」。
    enum Pill {
        static let width: CGFloat = 363
        static let height: CGFloat = 88
        static let icon: CGFloat = 64
        static let font: CGFloat = 36
        /// 两颗腰形按钮叠放时的间距。
        static let gap: CGFloat = 67
    }

    /// 1-3 右侧那一列。136 的圆在 168 的练习环里居中。
    enum SideRail {
        static let diameter: CGFloat = 136
        static let gap: CGFloat = 32
        static let ring: CGFloat = 168
        static let center: CGFloat = 111
        /// 整列（以练习环为准）离屏幕右边。
        static let columnTrailing: CGFloat = 102
        /// 学过按钮底边到这一列顶边。
        static let belowCorner: CGFloat = 64

        static var top: CGFloat {
            CornerButton.top + CornerButton.diameter + belowCorner
        }

        /// 136 的圆本身离屏幕右边。
        static var buttonTrailing: CGFloat {
            columnTrailing + (ring - diameter) / 2
        }
    }
}
