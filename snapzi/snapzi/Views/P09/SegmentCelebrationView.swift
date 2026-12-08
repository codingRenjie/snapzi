import SwiftUI

/// 某一段练习全部答对后，回到 Hub 前的鼓励页。
struct SegmentCelebrationView: View {
    @Binding var path: NavigationPath
    let character: String
    let finishedSegment: Int

    @State private var didPlaySound = false

    private var headline: String {
        finishedSegment == 3 ? "你太棒了～" : "干得漂亮，继续"
    }

    private var spokenLine: String {
        finishedSegment == 3 ? "你太棒了" : "干得漂亮"
    }

    private var pose: String {
        finishedSegment == 3 ? "success" : "thumbs-up"
    }

    var body: some View {
        HStack(spacing: 0) {
            ZStack {
                AppTheme.mascot
                VStack(spacing: 20) {
                    Text(headline)
                        .font(.system(size: 52, weight: .black))
                        .foregroundStyle(.black)
                    PaipaiSlot(pose: pose)
                        .frame(width: 260, height: 210)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            ZStack {
                AppTheme.paper
                SnapZiCircleButton(assetName: "IconCorrect", size: 112, accessibilityTitle: "完成") {
                    SpeechService.shared.stop(screen: .celebration)
                    PracticeReplay.finishAfterCelebration(
                        path: &path,
                        character: character,
                        finished: finishedSegment
                    )
                    if finishedSegment == 3, ReviewPromptCenter.take() {
                        path.append(SnapZiRoute.reviewOffer)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .ignoresSafeArea()
        .navigationBarHidden(true)
        .onAppear {
            guard !didPlaySound else { return }
            didPlaySound = true
            SpeechService.shared.speak(spokenLine, screen: .celebration, onFinish: {
                FeedbackSound.shared.playCelebration()
            })
        }
        .onDisappear {
            SpeechService.shared.stop(screen: .celebration)
        }
    }
}
