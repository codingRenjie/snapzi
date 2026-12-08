import SwiftUI

/// 拍拍动画还没接上。这块黄底上的虚线框标出动作名，以后把对应动画放进来。
struct PaipaiSlot: View {
    var pose: String

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 36, style: .continuous)
                .strokeBorder(
                    Color.black.opacity(0.45),
                    style: StrokeStyle(lineWidth: 3, dash: [10, 7])
                )
            Text("拍拍\n\(pose)")
                .font(.title3.bold())
                .multilineTextAlignment(.center)
                .foregroundStyle(.black)
        }
        .accessibilityLabel("拍拍，\(pose)")
    }
}
