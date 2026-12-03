import Speech
import AVFoundation

@MainActor
final class SpeechRecognitionService: NSObject {
    static let shared = SpeechRecognitionService()

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN"))
    /// 每次停止都递增。被取消的旧回调不再往外送结果。
    private var sessionToken = 0
    private var capture: SpeechCapture?
    private var isDrainingCapture = false
    private var drainWaiters: [CheckedContinuation<Void, Never>] = []

    func requestAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }

    func startListening(onPartial: @escaping (String) -> Void, onFinish: @escaping (String) -> Void) async throws {
        sessionToken += 1
        let token = sessionToken
        await finishPreviousCapture()

        guard let recognizer else { return }
        let sink = RecognitionSink(onPartial: onPartial, onFinish: onFinish)
        let started = SpeechCapture()
        try await started.start(recognizer: recognizer, sink: sink)

        capture = started
        guard token == sessionToken else {
            await finishPreviousCapture()
            return
        }
    }

    func stopListening() {
        sessionToken += 1
        scheduleRelease(nil)
    }

    /// 录音引擎还在跑。停掉之后会话可能仍是 `.playAndRecord`，那时不能再往引擎里送声效。
    var isEngineLive: Bool { capture != nil }

    /// 等录音引擎停干净，并把会话交回播放，再播短音效。
    func awaitCaptureIdle() async {
        await withCheckedContinuation { scheduleRelease($0) }
    }

    /// 跟读过程中插一句短效果音，不关掉麦克风。
    func playCaptureCue(named name: String, volume: Float) -> Bool {
        capture?.playCue(named: name, volume: volume) ?? false
    }

    /// 读音题答对/答错前：停引擎并切到播放会话，再播短音效。
    func drainRecordingForFeedback() async {
        stopListening()
        await awaitCaptureIdle()
        try? await AudioSessionActivation.prepareForFeedbackPlayback()
    }

    private func finishPreviousCapture() async {
        await awaitCaptureIdle()
    }

    private func scheduleRelease(_ continuation: CheckedContinuation<Void, Never>?) {
        if let continuation {
            drainWaiters.append(continuation)
        }
        guard let current = capture else {
            if !isDrainingCapture {
                resumeDrainWaiters()
            }
            return
        }
        capture = nil
        isDrainingCapture = true
        Task.detached { @concurrent in
            current.stopEngine()
            let session = AVAudioSession.sharedInstance()
            if session.category == .record || session.category == .playAndRecord {
                try? await AudioSessionActivation.prepareForFeedbackPlayback()
            }
            await MainActor.run {
                self.isDrainingCapture = false
                self.resumeDrainWaiters()
            }
        }
    }

    private func resumeDrainWaiters() {
        let pending = drainWaiters
        drainWaiters.removeAll()
        pending.forEach { $0.resume() }
    }

    static func matchedCharacterIndices(in phrase: String, recognition: String) -> Set<Int> {
        let chars = Array(phrase)
        var matched = Set<Int>()
        guard !recognition.isEmpty else { return matched }
        for (index, char) in chars.enumerated() {
            if recognition.contains(char) {
                matched.insert(index)
            }
        }
        return matched
    }
}

/// 识别回调回到主线程后再改界面。
private final class RecognitionSink: @unchecked Sendable {
    nonisolated(unsafe) private let onPartial: (String) -> Void
    nonisolated(unsafe) private let onFinish: (String) -> Void

    nonisolated init(onPartial: @escaping (String) -> Void, onFinish: @escaping (String) -> Void) {
        self.onPartial = onPartial
        self.onFinish = onFinish
    }

    nonisolated func deliver(text: String, isFinal: Bool) {
        let partial = onPartial
        let finish = onFinish
        Task { @MainActor in
            partial(text)
            if isFinal { finish(text) }
        }
    }

    nonisolated func fail() {
        let finish = onFinish
        Task { @MainActor in
            finish("")
        }
    }
}

/// 引擎的创建、启动和销毁都离开主线程。这些调用会同步触发 `setActive`。
private final class SpeechCapture: @unchecked Sendable {
    private let gate = NSLock()
    private nonisolated(unsafe) var engine: AVAudioEngine?
    private nonisolated(unsafe) var task: SFSpeechRecognitionTask?
    private nonisolated(unsafe) var tapInstalled = false
    private nonisolated(unsafe) var cuePlayer: AVAudioPlayerNode?
    private nonisolated(unsafe) var cueBuffers: [String: AVAudioPCMBuffer] = [:]

    nonisolated init() {}

    nonisolated func start(recognizer: SFSpeechRecognizer, sink: RecognitionSink) async throws {
        try await AudioSessionActivation.activate(
            category: .playAndRecord,
            mode: .measurement,
            options: [.defaultToSpeaker, .duckOthers]
        )
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            Task.detached { @concurrent in
                continuation.resume(with: Result {
                    try self.startEngine(recognizer: recognizer, sink: sink)
                })
            }
        }
    }

    private nonisolated func startEngine(recognizer: SFSpeechRecognizer, sink: RecognitionSink) throws {
        gate.lock()
        defer { gate.unlock() }
        try begin(recognizer: recognizer, sink: sink)
    }

    /// 已离开主线程。停掉引擎并丢掉最后一次引用。
    fileprivate nonisolated func stopEngine() {
        gate.lock()
        defer { gate.unlock() }
        end()
    }

    /// 录音引擎还在时播木琴短音。成功就不要再改音频会话。
    fileprivate nonisolated func playCue(named name: String, volume: Float) -> Bool {
        gate.lock()
        defer { gate.unlock() }
        guard let cuePlayer, let engine, engine.isRunning else { return false }
        guard let buffer = buffer(named: name) else { return false }
        cuePlayer.volume = volume
        cuePlayer.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        if !cuePlayer.isPlaying {
            cuePlayer.play()
        }
        return true
    }

    private nonisolated func buffer(named name: String) -> AVAudioPCMBuffer? {
        if let cached = cueBuffers[name] { return cached }
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav"),
              let file = try? AVAudioFile(forReading: url),
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil
        else { return nil }
        cueBuffers[name] = buffer
        return buffer
    }

    private nonisolated func end() {
        task?.cancel()
        task = nil
        cuePlayer?.stop()
        cuePlayer = nil
        guard let engine else { return }
        if engine.isRunning {
            engine.stop()
        }
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        self.engine = nil
    }

    fileprivate nonisolated func begin(recognizer: SFSpeechRecognizer, sink: RecognitionSink) throws {
        let engine = AVAudioEngine()
        self.engine = engine
        let player = AVAudioPlayerNode()
        engine.attach(player)
        if let cueFormat = buffer(named: "glyph-match")?.format ?? buffer(named: "ui-tap")?.format {
            engine.connect(player, to: engine.mainMixerNode, format: cueFormat)
            cuePlayer = player
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
        tapInstalled = true
        engine.prepare()
        do {
            try engine.start()
            cuePlayer?.play()
        } catch {
            end()
            throw error
        }

        guard recognizer.isAvailable else { return }
        task = recognizer.recognitionTask(with: request) { result, error in
            if let result {
                sink.deliver(text: result.bestTranscription.formattedString, isFinal: result.isFinal)
            } else if error != nil {
                sink.fail()
            }
        }
    }
}
