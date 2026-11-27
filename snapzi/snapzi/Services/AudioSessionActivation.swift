import AVFoundation

/// 激活音频会话。iOS 27 用异步接口，避免主线程同步 `setActive` 卡住界面。
enum AudioSessionError: Error {
    case notActivated
}

enum AudioSessionActivation {
    /// 返回是否改过会话类别。类别没变时不再 `setCategory`，避免把正在开始的朗读打断。
    @discardableResult
    nonisolated static func activate(
        category: AVAudioSession.Category,
        mode: AVAudioSession.Mode,
        options: AVAudioSession.CategoryOptions = []
    ) async throws -> Bool {
        try await Task.detached { @concurrent in
            let session = AVAudioSession.sharedInstance()
            let changed = session.category != category
                || session.mode != mode
                || session.categoryOptions != options
            if changed {
                try session.setCategory(category, mode: mode, options: options)
            }
            try await Self.activate(session)
            return changed
        }.value
    }

    /// 先放开录音会话，再切到播放。答对 / 答错提示音用这条路径。
    nonisolated static func playbackAfterRecording() async throws {
        try await prepareForFeedbackPlayback()
    }

    /// 反馈短音：若刚从录音回来则先 deactivate，再统一到 playback。
    nonisolated static func prepareForFeedbackPlayback() async throws {
        try await Task.detached { @concurrent in
            let session = AVAudioSession.sharedInstance()
            let inRecord = session.category == .record || session.category == .playAndRecord
            if inRecord {
                try await Self.deactivate(session, notifyOthers: true)
            }
            let needsCategory = session.category != .playback || session.mode != .default
            if needsCategory {
                try session.setCategory(.playback, mode: .default, options: .duckOthers)
            }
            try await Self.activate(session)
            Self.primePlaybackHardware()
        }.value
    }

    /// 第一次真正出声会在调用线程上卡住大约半秒。放在启动时做掉，按钮点击就不用再等。
    private nonisolated static func primePlaybackHardware() {
        guard let url = Bundle.main.url(forResource: "ui-tap", withExtension: "wav"),
              let player = try? AVAudioPlayer(contentsOf: url) else { return }
        player.volume = 0
        player.prepareToPlay()
        guard player.play() else { return }
        Thread.sleep(forTimeInterval: 0.08)
        player.stop()
    }

    private nonisolated static func activate(_ session: AVAudioSession) async throws {
        if #available(iOS 27.0, *) {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                session.activate(options: []) { activated, error in
                    if activated {
                        continuation.resume()
                    } else {
                        continuation.resume(throwing: error ?? AudioSessionError.notActivated)
                    }
                }
            }
        } else {
            try session.setActive(true)
        }
    }

    private nonisolated static func deactivate(_ session: AVAudioSession, notifyOthers: Bool) async throws {
        if #available(iOS 27.0, *) {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                let options: AVAudioSessionDeactivationOptions = notifyOthers ? .notifyOthersOnDeactivation : []
                session.deactivate(options: options) { deactivated, error in
                    if let error, !deactivated {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume()
                    }
                }
            }
        } else if notifyOthers {
            try session.setActive(false, options: .notifyOthersOnDeactivation)
        } else {
            try session.setActive(false)
        }
    }
}
