import SwiftUI

/// 5-1、5-2、5-3 共用的左右分栏。左栏比首页的 64% 更宽。
struct CelebrationSplit<Right: View>: View {
    let headline: String
    let pose: String
    var note: String = ""
    @ViewBuilder var right: (CGFloat) -> Right

    var body: some View {
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            HStack(spacing: 0) {
                ZStack {
                    AppTheme.mascot
                    VStack(spacing: 0) {
                        Text(headline)
                            .font(.system(size: 100 * scale, weight: .black))
                            .foregroundStyle(.black)
                            .multilineTextAlignment(.center)
                            .minimumScaleFactor(0.7)
                            .padding(.top, 120 * scale)
                            .padding(.horizontal, 36 * scale)
                        if !note.isEmpty {
                            Text(note)
                                .font(.system(size: 32 * scale, weight: .medium))
                                .foregroundStyle(.black)
                                .multilineTextAlignment(.center)
                                .padding(.top, 16 * scale)
                                .padding(.horizontal, 36 * scale)
                        }
                        Spacer(minLength: 12 * scale)
                        PaipaiSlot(pose: pose)
                            .frame(width: 500 * scale, height: 400 * scale)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .padding(.trailing, 100 * scale)
                            .padding(.bottom, 80 * scale)
                    }
                }
                .frame(width: 874 * scale, height: geo.size.height)

                ZStack {
                    AppTheme.paper
                    right(scale)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .ignoresSafeArea()
    }
}

/// 一段或二段队列走完进入 5-1，跟写通过进入 5-3。有答错的题也进 5-1。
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
        CelebrationSplit(headline: headline, pose: pose) { scale in
            SnapZiCircleButton(assetName: "IconCorrect", size: SnapZiCanvas.SideRail.diameter * scale, accessibilityTitle: "完成") {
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
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
            .padding(.trailing, 60 * scale)
        }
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
