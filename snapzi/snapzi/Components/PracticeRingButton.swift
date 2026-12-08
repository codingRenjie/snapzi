import SwiftUI

/// 页面 03/07：三段练习外圈 + 中央铅笔图标。
/// 外圈三段环整体做轻微呼吸缩放；中心按钮不跟着缩放。
struct PracticeRingButton: View {
    var segment1Done: Bool
    var segment2Done: Bool
    var segment3Done: Bool
    var enabled: Bool
    /// 1-3 画布上外圈约 168，中间圆约 111。
    var ringDiameter: CGFloat = 168
    var centerDiameter: CGFloat = 111
    var action: () -> Void

    private var lineWidth: CGFloat { ringDiameter * 12 / 116 }

    @State private var ringContracted = false

    var body: some View {
        Button {
            if enabled {
                FeedbackSound.shared.playTap()
            }
            action()
        } label: {
            ZStack {
                PracticeRingArcs(
                    segment1Done: enabled && segment1Done,
                    segment2Done: enabled && segment2Done,
                    segment3Done: enabled && segment3Done,
                    lineWidth: lineWidth
                )
                .frame(width: ringDiameter, height: ringDiameter)
                .scaleEffect(ringContracted ? 0.92 : 1)
                .onAppear {
                    withAnimation(.easeInOut(duration: 1.45).repeatForever(autoreverses: true)) {
                        ringContracted = true
                    }
                }

                Circle()
                    .fill(enabled ? AppTheme.button : AppTheme.hubRing)
                    .frame(width: centerDiameter, height: centerDiameter)
                Image("IconPractice")
                    .resizable()
                    .scaledToFit()
                    .padding(centerDiameter * 0.12)
                    .frame(width: centerDiameter, height: centerDiameter)
                    .opacity(enabled ? 1 : 0.85)
            }
            .frame(width: ringDiameter, height: ringDiameter)
        }
        .buttonStyle(RaisedPressButtonStyle())
        .accessibilityLabel("练习")
        .accessibilityHint(enabled ? "开始当前阶段的练习" : "请先拍至少一张照片")
    }
}

private struct PracticeRingArcs: View {
    let segment1Done: Bool
    let segment2Done: Bool
    let segment3Done: Bool
    var lineWidth: CGFloat = 12

    var body: some View {
        ZStack {
            ringSegment(index: 0, filled: segment1Done)
            ringSegment(index: 1, filled: segment2Done)
            ringSegment(index: 2, filled: segment3Done)
        }
    }

    private func ringSegment(index: Int, filled: Bool) -> some View {
        let gap: CGFloat = 0.05
        let span = (1 - gap * 3) / 3
        let start = gap / 2 + CGFloat(index) * (span + gap)
        return Circle()
            .trim(from: start, to: start + span)
            .stroke(
                filled ? AppTheme.button : AppTheme.hubRing,
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
            )
            .rotationEffect(.degrees(-90))
    }
}
