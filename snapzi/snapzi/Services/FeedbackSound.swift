import AVFoundation

/// 进入答对 / 答错页时播放的短提示音。
@MainActor
final class FeedbackSound {
    static let shared = FeedbackSound()

    private var player: AVAudioPlayer?

    func playCorrect() {
        play(named: "answer-correct")
    }

    func playWrong() {
        play(named: "answer-wrong")
    }

    private func play(named name: String) {
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)
        player = try? AVAudioPlayer(contentsOf: url)
        player?.prepareToPlay()
        player?.play()
    }
}
