import AVFoundation

/// 全 App 效果音。一套木琴，三层响度。缺文件时不播系统音。
/// 新的一声会停掉上一声。结果声先停朗读；触碰声不打断朗读。
@MainActor
final class FeedbackSound {
    static let shared = FeedbackSound()

    private enum Cue: String {
        case tap = "ui-tap"
        case listenOpen = "listen-open"
        case glyphMatch = "glyph-match"
        case correct = "answer-correct"
        case wrong = "answer-wrong"
        case stroke = "stroke-tick"
        case balloon = "balloon-pop"
        case dragReturn = "drag-return"
        case celebration = "stage-celebration"

        var volume: Float {
            switch self {
            case .tap: return 0.22
            case .stroke: return 0.18
            case .listenOpen: return 0.28
            case .glyphMatch: return 0.30
            case .dragReturn, .balloon: return 0.32
            case .wrong: return 0.40
            case .correct: return 0.55
            case .celebration: return 0.62
            }
        }

        /// 答对、答错、庆祝要先离开朗读（跟读还要离开录音）。
        var stopsSpeech: Bool {
            switch self {
            case .correct, .wrong, .celebration: return true
            default: return false
            }
        }
    }

    private var players: [Cue: AVAudioPlayer] = [:]
    private var cheerPlayers: [String: AVAudioPlayer] = [:]
    private var active: AVAudioPlayer?
    private var token = 0
    private var lastStrokeTick: ContinuousClock.Instant?

    private init() {
        for cue in [Cue.tap, .listenOpen, .glyphMatch, .correct, .wrong, .stroke, .balloon, .dragReturn, .celebration] {
            players[cue] = makePlayer(named: cue.rawValue)
        }
    }

    func playTap() {
        play(.tap)
    }

    /// 按下麦克风。播完再开录音，避免切会话把这一声截掉。
    func playListenOpen() async {
        let expected = beginExclusive()
        if !startNow(.listenOpen) {
            try? await AudioSessionActivation.prepareForFeedbackPlayback()
            guard expected == token else { return }
            _ = startNow(.listenOpen)
        }
        try? await Task.sleep(for: .milliseconds(200))
    }

    /// 跟读里新变绿的字。最后一个字不走这里。
    func playGlyphMatch() {
        let expected = beginExclusive()
        if SpeechRecognitionService.shared.playCaptureCue(named: Cue.glyphMatch.rawValue, volume: Cue.glyphMatch.volume) {
            return
        }
        guard expected == token else { return }
        startNow(.glyphMatch)
    }

    func playCorrect() {
        play(.correct)
    }

    func playWrong() {
        play(.wrong)
    }

    /// 跟读判完：先离开录音会话，再只播一声 wav。
    func playCorrectAfterRecording() {
        play(.correct, afterRecording: true)
    }

    func playWrongAfterRecording() {
        play(.wrong, afterRecording: true)
    }

    /// 没有触感马达时的笔尖。朗读期间不播，大约每 120 毫秒最多一声。
    func playStrokeTick() {
        if SpeechService.shared.isSpeaking { return }
        let now = ContinuousClock.now
        if let lastStrokeTick, now - lastStrokeTick < .milliseconds(120) { return }
        lastStrokeTick = now
        play(.stroke)
    }

    func playBalloon() {
        play(.balloon)
    }

    func playDragReturn() {
        play(.dragReturn)
    }

    func playCelebration() {
        play(.celebration)
    }

    /// 庆祝声的长度。用来等它播完再允许点拍拍。
    var celebrationDuration: TimeInterval {
        players[.celebration]?.duration ?? 1.4
    }

    /// 5-1、5-2 的庆祝声。文件名不含扩展名，例如 `well done`。
    func playCheer(_ name: String) {
        guard let player = cheerPlayer(named: name) else { return }
        player.volume = Cue.celebration.volume
        player.currentTime = 0
        player.play()
    }

    func cheerDuration(_ name: String) -> TimeInterval {
        cheerPlayer(named: name)?.duration ?? 1.4
    }

    private func cheerPlayer(named name: String) -> AVAudioPlayer? {
        if let existing = cheerPlayers[name] { return existing }
        guard let url = Bundle.main.url(forResource: name, withExtension: "mp3"),
              let made = try? AVAudioPlayer(contentsOf: url) else { return nil }
        made.prepareToPlay()
        cheerPlayers[name] = made
        return made
    }

    private func play(_ cue: Cue, afterRecording: Bool = false) {
        let expected = beginExclusive()
        if cue.stopsSpeech {
            SpeechService.shared.stop()
        }
        let session = AVAudioSession.sharedInstance()
        let capturing = session.category == .record || session.category == .playAndRecord
        if !cue.stopsSpeech {
            if capturing {
                if SpeechRecognitionService.shared.playCaptureCue(named: cue.rawValue, volume: cue.volume) {
                    return
                }
                // 生图语音停掉后引擎已经没了，会话却还停在录音。这一声不能吞掉。
                if SpeechRecognitionService.shared.isEngineLive {
                    return
                }
            }
            // 刚装好时会话还是环境音。这时 play() 会返回成功，但静音开关下实际没有声音，也不能就此停下。
            let ready = session.category == .playback && session.mode == .default
            if ready, startNow(cue) { return }
            Task {
                try? await AudioSessionActivation.prepareForFeedbackPlayback()
                guard expected == token else { return }
                let now = AVAudioSession.sharedInstance()
                if now.category == .record || now.category == .playAndRecord { return }
                _ = startNow(cue)
            }
            return
        }
        Task {
            if afterRecording {
                await SpeechRecognitionService.shared.drainRecordingForFeedback()
            } else {
                await SpeechRecognitionService.shared.awaitCaptureIdle()
                try? await AudioSessionActivation.prepareForFeedbackPlayback()
            }
            try? await Task.sleep(for: .milliseconds(50))
            guard expected == token else { return }
            startNow(cue)
        }
    }

    private func beginExclusive() -> Int {
        token += 1
        active?.stop()
        active = nil
        return token
    }

    @discardableResult
    private func startNow(_ cue: Cue) -> Bool {
        guard let player = players[cue] else { return false }
        player.volume = cue.volume
        player.currentTime = 0
        player.prepareToPlay()
        guard player.play() else { return false }
        active = player
        return true
    }

    private func makePlayer(named name: String) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else { return nil }
        let player = try? AVAudioPlayer(contentsOf: url)
        player?.prepareToPlay()
        return player
    }
}
