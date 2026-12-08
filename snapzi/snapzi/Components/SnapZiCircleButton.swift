import SwiftUI

struct SnapZiCircleButton: View {
    var systemName: String = ""
    /// 用切好的白图标。有这项时不再画系统符号。
    var assetName: String? = nil
    var size: CGFloat = 72
    var color: Color = AppTheme.button
    var disabled: Bool = false
    /// 阴影，以及按下时缩小下沉的反馈。
    var raised: Bool = true
    var iconScale: CGFloat = 0.38
    var accessibilityTitle: String?
    /// 灰色按钮、喇叭、以及会直接进入庆祝页的那一下，不播轻点。
    var playsTap: Bool = true
    var action: () -> Void

    var body: some View {
        let button = Button {
            if playsTap, !disabled {
                FeedbackSound.shared.playTap()
            }
            action()
        } label: {
            Group {
                if let assetName {
                    Image(assetName)
                        .resizable()
                        .scaledToFit()
                        .padding(size * 0.26)
                } else {
                    Image(systemName: systemName)
                        .font(.system(size: size * iconScale, weight: .bold))
                }
            }
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(disabled ? Color.gray.opacity(0.4) : color, in: Circle())
        }
        .disabled(disabled)
        .accessibilityLabel(accessibilityTitle ?? systemName)

        if raised {
            button.buttonStyle(RaisedPressButtonStyle())
        } else {
            button
        }
    }
}

/// 圆形按钮按下：略缩小并下沉，阴影变浅，松手弹回。
struct RaisedPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .offset(y: configuration.isPressed ? 3 : 0)
            .shadow(
                color: .black.opacity(configuration.isPressed ? 0.16 : 0.28),
                radius: configuration.isPressed ? 2 : 7,
                x: 0,
                y: configuration.isPressed ? 1 : 6
            )
            .animation(.spring(response: 0.22, dampingFraction: 0.62), value: configuration.isPressed)
    }
}

struct SnapZiPillButton: View {
    let title: String
    var assetName: String
    var color: Color = AppTheme.button
    var disabled: Bool = false
    var playsTap: Bool = true
    var action: () -> Void

    var body: some View {
        Button {
            if playsTap, !disabled {
                FeedbackSound.shared.playTap()
            }
            action()
        } label: {
            HStack(spacing: 12) {
                Image(assetName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 36, height: 36)
                Text(title)
                    .font(.title2.bold())
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 22)
            .frame(minWidth: 220, minHeight: 68)
            .background(disabled ? Color.gray.opacity(0.45) : color, in: Capsule())
        }
        .buttonStyle(RaisedPressButtonStyle())
        .disabled(disabled)
        .accessibilityLabel(title)
    }
}

struct SnapZiWideButton: View {
    let title: String
    let systemName: String
    var color: Color = AppTheme.button
    var disabled: Bool = false
    var playsTap: Bool = true
    var action: () -> Void

    var body: some View {
        Button {
            if playsTap, !disabled {
                FeedbackSound.shared.playTap()
            }
            action()
        } label: {
            HStack(spacing: 16) {
                Image(systemName: systemName)
                    .font(.title.bold())
                Text(title)
                    .font(.title.bold())
            }
            .foregroundStyle(.white)
            .frame(maxWidth: 420, minHeight: 88)
            .background(disabled ? Color.gray.opacity(0.45) : color, in: RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(RaisedPressButtonStyle())
        .disabled(disabled)
    }
}
