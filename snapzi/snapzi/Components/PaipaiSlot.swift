import SwiftUI

/// 拍拍切图。黄底由所在页面铺，这里只放整张透明图，不裁四周，也不另加投影。
/// 弹跳压的是这一张图：起跳和落地各扁一下，空中和停住后恢复圆润。
struct PaipaiSlot: View {
    var pose: String
    /// 错题过渡页只要静图。其余页面仍是出现时弹一下。
    var animated: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hopToken = 0

    var body: some View {
        GeometryReader { geo in
            posed(width: geo.size.width, height: geo.size.height)
        }
        .accessibilityLabel("拍拍，\(spoken)")
        .onAppear {
            guard animated, !reduceMotion else { return }
            hopToken += 1
        }
    }

    @ViewBuilder
    private func posed(width: CGFloat, height: CGFloat) -> some View {
        let framed = image.frame(width: width, height: height)
        if animated {
            framed.keyframeAnimator(initialValue: Hop(), trigger: hopToken) { view, hop in
                    view
                        .scaleEffect(x: hop.scaleX, y: hop.scaleY, anchor: UnitPoint(x: 0.5, y: ground))
                        .offset(y: hop.lift * height)
                } keyframes: { _ in
                    KeyframeTrack(\.scaleX) {
                        LinearKeyframe(1, duration: HopBeat.settle)
                        CubicKeyframe(HopBeat.widen, duration: HopBeat.squash)
                        CubicKeyframe(1, duration: HopBeat.release)
                        LinearKeyframe(1, duration: HopBeat.air)
                        CubicKeyframe(HopBeat.widen, duration: HopBeat.land)
                        CubicKeyframe(1, duration: HopBeat.recover)
                    }
                    KeyframeTrack(\.scaleY) {
                        LinearKeyframe(1, duration: HopBeat.settle)
                        CubicKeyframe(HopBeat.flatten, duration: HopBeat.squash)
                        CubicKeyframe(1, duration: HopBeat.release)
                        LinearKeyframe(1, duration: HopBeat.air)
                        CubicKeyframe(HopBeat.flatten, duration: HopBeat.land)
                        CubicKeyframe(1, duration: HopBeat.recover)
                    }
                    KeyframeTrack(\.lift) {
                        LinearKeyframe(0, duration: HopBeat.planted)
                        CubicKeyframe(HopBeat.height, duration: HopBeat.rise)
                        CubicKeyframe(0, duration: HopBeat.fall)
                        LinearKeyframe(0, duration: HopBeat.afterLanding)
                    }
                }
        } else {
            framed
        }
    }

    @ViewBuilder
    private var image: some View {
        if let name = Self.assets[pose] {
            Image(name)
                .resizable()
                .scaledToFit()
        } else {
            RoundedRectangle(cornerRadius: 36, style: .continuous)
                .strokeBorder(
                    Color.black.opacity(0.45),
                    style: StrokeStyle(lineWidth: 3, dash: [10, 7])
                )
                .overlay {
                    Text("拍拍\n\(pose)")
                        .font(.title3.bold())
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.black)
                }
        }
    }

    /// 和页面里已经写上的动作名对齐。设定稿里有、页面还没用的姿态不放进来。
    private static let assets: [String: String] = [
        "camera": "PaipaiCamera",
        "chin": "PaipaiChin",
        "cheer": "PaipaiCheer",
        "stumble": "PaipaiStumble",
        "thumbs-up": "PaipaiThumbsUp",
        "success": "PaipaiSuccess",
        "loading": "PaipaiLoading",
    ]

    /// 2048 图里最低一行不透明像素。压扁时锚在这里，接地线留在脚下。
    private var ground: CGFloat {
        switch pose {
        case "camera": 1637.0 / 2048
        case "chin": 1709.0 / 2048
        case "cheer": 1753.0 / 2048
        case "stumble": 1781.0 / 2048
        case "thumbs-up": 1669.0 / 2048
        case "success": 1563.0 / 2048
        case "loading": 1670.0 / 2048
        default: 0.82
        }
    }

    private var spoken: String {
        switch pose {
        case "camera": "举机拍照"
        case "chin": "托腮"
        case "cheer": "开心"
        case "stumble": "画图"
        case "thumbs-up": "点赞"
        case "success": "成功"
        case "loading": "加载"
        default: pose
        }
    }
}

private struct Hop {
    var scaleX: CGFloat = 1
    var scaleY: CGFloat = 1
    var lift: CGFloat = 0
}

/// 起跳压扁、升起时变圆、落地再压扁，然后停住。三条轨道一样长。
private enum HopBeat {
    static let settle: Double = 0.12
    static let squash: Double = 0.10
    static let release: Double = 0.12
    static let rise: Double = 0.20
    static let fall: Double = 0.16
    static let land: Double = 0.10
    static let recover: Double = 0.18

    static var air: Double { rise + fall - release }
    static var planted: Double { settle + squash }
    static var afterLanding: Double { land + recover }

    static let widen: CGFloat = 1.08
    static let flatten: CGFloat = 0.88
    static let height: CGFloat = -0.05
}
