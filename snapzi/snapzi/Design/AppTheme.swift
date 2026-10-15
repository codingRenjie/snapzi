import SwiftUI

enum AppTheme {
    /// 全 App 底色，与页面 03 一致 #8cfdfd
    static let sky = Color(red: 140.0 / 255, green: 253.0 / 255, blue: 253.0 / 255)
    /// 全 App 主按钮，与页面 03 一致 #f08201
    static let orange = Color(red: 240.0 / 255, green: 130.0 / 255, blue: 1.0 / 255)
    static let orangeDark = Color(red: 0.82, green: 0.45, blue: 0.12)
    static let brown = Color(red: 0.55, green: 0.38, blue: 0.22)
    static let card = Color.white.opacity(0.55)
    static let gridLine = Color.white.opacity(0.9)

    static let hubCyan = sky
    static let hubOrange = orange
    /// 练习环未完成的三段
    static let hubRing = Color(red: 0.62, green: 0.58, blue: 0.55)

    static let photoSquareSize: CGFloat = 1024
}
