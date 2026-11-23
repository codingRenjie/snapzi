import AVFoundation

enum SpeechScreen {
    case hub
    case segment1
    case segment2
    case segment3
    case review
}

@MainActor
final class SpeechService: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = SpeechService()

    private let synthesizer = AVSpeechSynthesizer()
    private var playbackGeneration = 0
    private var screenGeneration: [SpeechScreen: Int] = [:]
    private var spokenGeneration = 0
    private var spokenText = ""
    private var onSpeakRange: ((NSRange, String) -> Void)?
    private var onSpeakFinish: (() -> Void)?
    private var cachedZhVoice: AVSpeechSynthesisVoice?
    private var hasPrewarmed = false
    private var prewarmTask: Task<Void, Never>?
    private var activeSpeakTask: Task<Void, Never>?

    private override init() {
        super.init()
        synthesizer.delegate = self
    }

    func prewarmForPractice() async {
        if hasPrewarmed { return }
        if let prewarmTask {
            await prewarmTask.value
            return
        }
        let task = Task { @MainActor in
            defer { hasPrewarmed = true }
            if cachedZhVoice == nil {
                cachedZhVoice = AVSpeechSynthesisVoice(language: "zh-CN")
            }
            let categoryChanged = (try? await AudioSessionActivation.activate(
                category: .playback,
                mode: .spokenAudio,
                options: .duckOthers
            )) ?? false
            if categoryChanged {
                try? await Task.sleep(for: .milliseconds(250))
            }
            let prime = AVSpeechUtterance(string: "。")
            prime.volume = 0.01
            prime.voice = cachedZhVoice
            synthesizer.speak(prime)
        }
        prewarmTask = task
        await task.value
        prewarmTask = nil
    }

    /// 切段后调用，等合成器与音频会话释放，避免上一段尾音/迟到任务干扰下一段。
    func flushOutput() async {
        stop()
        try? await Task.sleep(for: .milliseconds(150))
    }

    func speak(
        _ text: String,
        screen: SpeechScreen,
        onRange: ((NSRange, String) -> Void)? = nil,
        onFinish: (() -> Void)? = nil
    ) {
        let speechEpoch = PracticeReplay.speechEpoch
        activeSpeakTask?.cancel()
        playbackGeneration += 1
        let generation = playbackGeneration
        screenGeneration[screen] = generation
        onSpeakRange = onRange
        onSpeakFinish = onFinish
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        if cachedZhVoice == nil {
            cachedZhVoice = AVSpeechSynthesisVoice(language: "zh-CN")
        }
        utterance.voice = cachedZhVoice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.85
        activeSpeakTask = Task {
            await prewarmForPractice()
            guard !Task.isCancelled, generation == playbackGeneration else { return }
            guard speechEpoch == PracticeReplay.speechEpoch else { return }
            let session = AVAudioSession.sharedInstance()
            let needsCategory = session.category != .playback || session.mode != .spokenAudio
            if needsCategory {
                let categoryChanged = (try? await AudioSessionActivation.activate(
                    category: .playback,
                    mode: .spokenAudio,
                    options: .duckOthers
                )) ?? false
                if categoryChanged {
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
            guard !Task.isCancelled, generation == playbackGeneration else { return }
            guard speechEpoch == PracticeReplay.speechEpoch else { return }
            spokenGeneration = generation
            spokenText = text
            synthesizer.speak(utterance)
        }
    }

    func stop(screen: SpeechScreen) {
        guard screenGeneration[screen] == playbackGeneration else { return }
        stop()
    }

    func stop() {
        activeSpeakTask?.cancel()
        activeSpeakTask = nil
        playbackGeneration += 1
        onSpeakRange = nil
        onSpeakFinish = nil
        synthesizer.stopSpeaking(at: .immediate)
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        willSpeakRangeOfSpeechString characterRange: NSRange,
        utterance: AVSpeechUtterance
    ) {
        let text = utterance.speechString
        let range = characterRange
        Task { @MainActor in
            guard self.spokenGeneration == self.playbackGeneration else { return }
            self.onSpeakRange?(range, text)
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let text = utterance.speechString
        Task { @MainActor in
            guard text == self.spokenText, self.spokenGeneration == self.playbackGeneration else { return }
            let finish = self.onSpeakFinish
            self.onSpeakFinish = nil
            self.onSpeakRange = nil
            finish?()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {}
}
