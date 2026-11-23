import SwiftUI

/// 某一段练习全部答对后，回到 Hub 前的鼓励页。
struct SegmentCelebrationView: View {
    @Binding var path: NavigationPath
    let character: String
    let finishedSegment: Int

    @State private var didPlaySound = false

    var body: some View {
        ZStack {
            AppTheme.sky.ignoresSafeArea()
            GeometryReader { geo in
                let trailingInset = max(geo.safeAreaInsets.trailing, 28)
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    thumbsUp
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    confirmRail
                        .frame(width: 188)
                        .padding(.trailing, trailingInset)
                }
            }
            .ignoresSafeArea()
        }
        .navigationBarHidden(true)
        .onAppear {
            guard !didPlaySound else { return }
            didPlaySound = true
            FeedbackSound.shared.playCelebration()
        }
    }

    private var thumbsUp: some View {
        Image(systemName: "hand.thumbsup.fill")
            .font(.system(size: 280, weight: .bold))
            .foregroundStyle(AppTheme.hubOrange)
            .shadow(color: .black.opacity(0.12), radius: 16, x: 0, y: 8)
            .accessibilityLabel("太棒了")
    }

    private var confirmRail: some View {
        VStack {
            Spacer(minLength: 0)
            SnapZiCircleButton(
                systemName: "checkmark",
                size: 132,
                color: AppTheme.hubOrange,
                raised: true,
                iconScale: 0.44,
                accessibilityTitle: "完成"
            ) {
                PracticeReplay.finishAfterCelebration(
                    path: &path,
                    character: character,
                    finished: finishedSegment
                )
                if finishedSegment == 3, ReviewPromptCenter.take() {
                    path.append(SnapZiRoute.reviewOffer)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity)
    }
}
