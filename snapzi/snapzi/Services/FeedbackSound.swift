import AVFoundation
import AudioToolbox

/// 进入答对 / 答错页时播放的短提示音。
@MainActor
final class FeedbackSound {
    static let shared = FeedbackSound()

    private var correctPlayer: AVAudioPlayer?
    private var wrongPlayer: AVAudioPlayer?

    /// 与 `AudioServicesPlaySystemSound` 对应的短促提示（答对 / 答错）。
    private let correctSystemSound: SystemSoundID = 1114
    private let wrongSystemSound: SystemSoundID = 1053

    private init() {
        correctPlayer = makePlayer(named: "answer-correct")
        wrongPlayer = makePlayer(named: "answer-wrong")
    }

    func playCorrect() {
        play(player: correctPlayer, systemFallback: correctSystemSound)
    }

    func playWrong() {
        play(player: wrongPlayer, systemFallback: wrongSystemSound)
    }

    /// 读音题答对：先立刻播系统音（不依赖 AVAudioSession 切换），再异步尝试 wav。
    func playCorrectAfterRecording() {
        playImmediate(system: correctSystemSound)
        playWavAfterRecording(player: correctPlayer, system: correctSystemSound)
    }

    func playWrongAfterRecording() {
        playImmediate(system: wrongSystemSound)
        playWavAfterRecording(player: wrongPlayer, system: wrongSystemSound)
    }

    func playPop() {
        AudioServicesPlaySystemSound(1104)
    }

    func playStrokeTick() {
        if Bundle.main.url(forResource: "stroke-tick", withExtension: "wav") != nil {
            play(named: "stroke-tick", volume: 0.35, systemFallback: 1104)
            return
        }
        AudioServicesPlaySystemSound(1104)
    }

    func playCelebration() {
        if Bundle.main.url(forResource: "segment-celebration", withExtension: "wav") != nil {
            play(named: "segment-celebration", systemFallback: correctSystemSound)
            return
        }
        playCorrect()
        Task {
            try? await Task.sleep(for: .milliseconds(320))
            playCorrect()
        }
    }

    private func playImmediate(system: SystemSoundID) {
        AudioServicesPlaySystemSound(system)
    }

    private func playWavAfterRecording(player: AVAudioPlayer?, system: SystemSoundID) {
        guard let player else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(80))
            try? await AudioSessionActivation.prepareForFeedbackPlayback()
            playPlayerNow(player, systemFallback: system)
        }
    }

    private func play(named name: String, volume: Float = 1, systemFallback: SystemSoundID) {
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else {
            AudioServicesPlaySystemSound(systemFallback)
            return
        }
        guard let player = try? AVAudioPlayer(contentsOf: url) else {
            AudioServicesPlaySystemSound(systemFallback)
            return
        }
        player.volume = volume
        playPrepared(player: player, systemFallback: systemFallback)
    }

    private func play(player: AVAudioPlayer?, systemFallback: SystemSoundID) {
        guard let player else {
            AudioServicesPlaySystemSound(systemFallback)
            return
        }
        playPrepared(player: player, systemFallback: systemFallback)
    }

    private func playPrepared(player: AVAudioPlayer, systemFallback: SystemSoundID) {
        Task {
            await SpeechRecognitionService.shared.awaitCaptureIdle()
            SpeechService.shared.stop()
            try? await Task.sleep(for: .milliseconds(100))
            try? await AudioSessionActivation.prepareForFeedbackPlayback()
            try? await Task.sleep(for: .milliseconds(40))
            playPlayerNow(player, systemFallback: systemFallback)
        }
    }

    private func playPlayerNow(_ player: AVAudioPlayer, systemFallback: SystemSoundID) {
        player.currentTime = 0
        player.prepareToPlay()
        if player.play() { return }
        player.prepareToPlay()
        if player.play() { return }
        AudioServicesPlaySystemSound(systemFallback)
    }

    private func makePlayer(named name: String) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else { return nil }
        let player = try? AVAudioPlayer(contentsOf: url)
        player?.prepareToPlay()
        return player
    }
}
