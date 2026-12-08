import SwiftUI

enum AppTheme {
    /// 配色1，主要界面底色 #FAF5ED
    static let paper = Color(red: 250.0 / 255, green: 245.0 / 255, blue: 237.0 / 255)
    /// 配色2，拍拍所在的区域 #FFD052
    static let mascot = Color(red: 255.0 / 255, green: 208.0 / 255, blue: 82.0 / 255)
    /// 配色3，可以按的按钮 #FF7C4C
    static let button = Color(red: 255.0 / 255, green: 124.0 / 255, blue: 76.0 / 255)
    /// 配色4，汉字边框和选中 #49D4B7
    static let hanzi = Color(red: 73.0 / 255, green: 212.0 / 255, blue: 183.0 / 255)

    /// 练习里字块、笔顺这些不是按钮的橙色，仍是原来的 #f08201
    static let orange = Color(red: 240.0 / 255, green: 130.0 / 255, blue: 1.0 / 255)
    static let orangeDark = Color(red: 0.82, green: 0.45, blue: 0.12)
    static let brown = Color(red: 0.55, green: 0.38, blue: 0.22)
    static let card = Color.white.opacity(0.55)
    static let gridLine = Color.white.opacity(0.9)

    static let sky = paper
    static let hubCyan = paper
    static let hubOrange = button

    /// 练习环未完成的三段
    static let hubRing = Color(red: 0.62, green: 0.58, blue: 0.55)

    static let photoSquareSize: CGFloat = 1024
}
