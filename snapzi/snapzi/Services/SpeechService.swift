import AVFoundation

enum SpeechScreen {
    case home
    case keyword
    case library
    case hub
    case intro
    case segment1
    case segment2
    case segment3
    case review
    case celebration
}

@MainActor
final class SpeechService: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = SpeechService()

    private var synthesizer = AVSpeechSynthesizer()
    private var playbackGeneration = 0
    private var screenGeneration: [SpeechScreen: Int] = [:]
    private var spokenGeneration = 0
    private var spokenText = ""
    private var startedGeneration = 0
    private var onSpeakRange: ((NSRange, String) -> Void)?
    private var onSpeakFinish: (() -> Void)?
    private var cachedZhVoice: AVSpeechSynthesisVoice?
    private var rejectedYue = false
    private var didRetryCurrent = false
    private var hasPrewarmed = false
    private var prewarmTask: Task<Void, Never>?
    private var activeSpeakTask: Task<Void, Never>?
    private var startWatch: Task<Void, Never>?
    private var finishWatch: Task<Void, Never>?

    private override init() {
        super.init()
        synthesizer.delegate = self
    }

    var isSpeaking: Bool {
        synthesizer.isSpeaking
    }

    func prewarmForPractice() async {
        if hasPrewarmed { return }
        if let prewarmTask {
            await prewarmTask.value
            return
        }
        let task = Task { @MainActor in
            defer { hasPrewarmed = true }
            guard cachedZhVoice == nil else { return }
            let voice = await Task.detached(priority: .userInitiated) {
                let resolved = Self.yueVoice(allowVoiceList: false) ?? AVSpeechSynthesisVoice(language: "zh-CN")
                await Self.warmEngine(voice: resolved)
                return resolved
            }.value
            if cachedZhVoice == nil {
                cachedZhVoice = voice
            }
        }
        prewarmTask = task
        await task.value
        prewarmTask = nil
    }

    /// 切段后调用，等合成器与音频会话释放，避免上一段尾音/迟到任务干扰下一段。
    /// 页面已经离开、任务被取消时返回 false，调用方不要再开口。
    func flushOutput() async -> Bool {
        stop()
        do {
            try await Task.sleep(for: .milliseconds(150))
        } catch {
            return false
        }
        return !Task.isCancelled
    }

    func speak(
        _ text: String,
        screen: SpeechScreen,
        onRange: ((NSRange, String) -> Void)? = nil,
        onFinish: (() -> Void)? = nil
    ) {
        let speechEpoch = PracticeReplay.speechEpoch
        activeSpeakTask?.cancel()
        startWatch?.cancel()
        finishWatch?.cancel()
        playbackGeneration += 1
        let generation = playbackGeneration
        screenGeneration[screen] = generation
        onSpeakRange = onRange
        onSpeakFinish = onFinish
        didRetryCurrent = false
        startedGeneration = 0
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        activeSpeakTask = Task {
            await prewarmForPractice()
            guard !Task.isCancelled, generation == playbackGeneration else { return }
            guard speechEpoch == PracticeReplay.speechEpoch else { return }
            let session = AVAudioSession.sharedInstance()
            let ready = session.category == .playback && session.mode == .default
            if !ready {
                _ = try? await AudioSessionActivation.prepareForFeedbackPlayback()
            }
            guard !Task.isCancelled, generation == playbackGeneration else { return }
            guard speechEpoch == PracticeReplay.speechEpoch else { return }
            await Task.yield()
            guard !Task.isCancelled, generation == playbackGeneration else { return }
            speakNow(text, voice: chineseVoice(), generation: generation)
        }
    }

    private func speakNow(_ text: String, voice: AVSpeechSynthesisVoice?, generation: Int) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = speechRate(for: voice)
        spokenGeneration = generation
        spokenText = text
        synthesizer.speak(utterance)
        armStartWatch(generation: generation, text: text)
    }

    func stop(screen: SpeechScreen) {
        guard screenGeneration[screen] == playbackGeneration else { return }
        stop()
    }

    func stop() {
        activeSpeakTask?.cancel()
        activeSpeakTask = nil
        startWatch?.cancel()
        finishWatch?.cancel()
        playbackGeneration += 1
        onSpeakRange = nil
        onSpeakFinish = nil
        synthesizer.stopSpeaking(at: .immediate)
    }

    /// 优先用 App 能朗读的「月」。Siri 语音在设置里看得到，但第三方朗读播不出来，也不能用来卡住后续页面。
    private func chineseVoice() -> AVSpeechSynthesisVoice? {
        if let cachedZhVoice { return cachedZhVoice }
        let voice = AVSpeechSynthesisVoice(language: "zh-CN")
        cachedZhVoice = voice
        return voice
    }

    /// 在单独线程把「月」载入内存。不占用主线程，也不播出声音。
    private nonisolated static func warmEngine(voice: AVSpeechSynthesisVoice?) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let thread = Thread {
                let synthesizer = AVSpeechSynthesizer()
                let utterance = AVSpeechUtterance(string: "嗯")
                utterance.voice = voice
                utterance.volume = 0
                let gate = VoiceWarmGate(synthesizer: synthesizer, continuation: continuation)
                synthesizer.write(utterance) { buffer in
                    guard let pcm = buffer as? AVAudioPCMBuffer, pcm.frameLength == 0 else { return }
                    gate.finish()
                }
                let deadline = Date().addingTimeInterval(3)
                while !gate.isFinished, Date() < deadline {
                    RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.05))
                }
                gate.finish()
            }
            thread.name = "snapzi.voice-warm"
            thread.stackSize = 512 * 1024
            thread.qualityOfService = .userInitiated
            thread.start()
        }
    }

    private func armStartWatch(generation: Int, text: String) {
        startWatch?.cancel()
        startWatch = Task {
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled, generation == playbackGeneration, spokenText == text else { return }
            if startedGeneration == generation || synthesizer.isSpeaking { return }
            guard !didRetryCurrent else {
                completeCurrent()
                return
            }
            didRetryCurrent = true
            rejectedYue = true
            cachedZhVoice = AVSpeechSynthesisVoice(language: "zh-CN")
            if synthesizer.isSpeaking {
                synthesizer.stopSpeaking(at: .immediate)
            }
            synthesizer.delegate = nil
            synthesizer = AVSpeechSynthesizer()
            synthesizer.delegate = self
            speakNow(text, voice: cachedZhVoice, generation: generation)
        }
    }

    private func armFinishWatch(generation: Int, text: String) {
        finishWatch?.cancel()
        let seconds = min(20, max(6, Double(text.count) * 0.55 + 2.5))
        finishWatch = Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, generation == playbackGeneration, spokenText == text else { return }
            guard onSpeakFinish != nil else { return }
            synthesizer.stopSpeaking(at: .immediate)
            completeCurrent()
        }
    }

    private func completeCurrent() {
        guard spokenGeneration == playbackGeneration else { return }
        let finish = onSpeakFinish
        onSpeakFinish = nil
        onSpeakRange = nil
        finish?()
    }

    private func speechRate(for voice: AVSpeechSynthesisVoice?) -> Float {
        if voice?.quality == .premium {
            return AVSpeechUtteranceDefaultSpeechRate
        }
        return AVSpeechUtteranceDefaultSpeechRate * 0.85
    }

    private nonisolated static func yueVoice(allowVoiceList: Bool) -> AVSpeechSynthesisVoice? {
        let known = [
            "com.apple.voice.premium.zh-CN.Yue",
            "com.apple.voice.enhanced.zh-CN.Yue",
        ]
        for identifier in known {
            if let voice = AVSpeechSynthesisVoice(identifier: identifier), isSpeakable(voice) {
                return voice
            }
        }
        guard allowVoiceList else { return nil }
        return AVSpeechSynthesisVoice.speechVoices()
            .filter { voice in
                guard isSpeakable(voice) else { return false }
                if voice.name.hasPrefix("月") || voice.name.hasPrefix("Yue") { return true }
                return voice.identifier.localizedCaseInsensitiveContains("Yue")
            }
            .max { $0.quality.rawValue < $1.quality.rawValue }
    }

    /// Siri 和个人语音会出现在系统列表里，但 AVSpeechSynthesizer 往往没有声音，也不会回调说完。
    private nonisolated static func isSpeakable(_ voice: AVSpeechSynthesisVoice) -> Bool {
        let identifier = voice.identifier.lowercased()
        if identifier.contains("siri") { return false }
        if voice.voiceTraits.contains(.isPersonalVoice) { return false }
        return voice.language.hasPrefix("zh-CN") || voice.language.hasPrefix("zh-Hans")
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        let text = utterance.speechString
        Task { @MainActor in
            guard text == self.spokenText, self.spokenGeneration == self.playbackGeneration else { return }
            self.startedGeneration = self.spokenGeneration
            self.armFinishWatch(generation: self.spokenGeneration, text: text)
        }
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
            self.finishWatch?.cancel()
            self.completeCurrent()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {}
}

private final class VoiceWarmGate: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Never>?
    private var synthesizer: AVSpeechSynthesizer?

    init(synthesizer: AVSpeechSynthesizer, continuation: CheckedContinuation<Void, Never>) {
        self.synthesizer = synthesizer
        self.continuation = continuation
    }

    var isFinished: Bool {
        lock.lock()
        defer { lock.unlock() }
        return continuation == nil
    }

    func finish() {
        lock.lock()
        let continuation = self.continuation
        self.continuation = nil
        synthesizer = nil
        lock.unlock()
        continuation?.resume()
    }
}
