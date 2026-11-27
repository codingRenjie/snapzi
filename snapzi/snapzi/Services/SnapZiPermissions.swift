import AVFoundation
import Speech

/// 首次打开 App 时依次请求相机、麦克风与语音识别，避免练习/拍照流程中弹窗打断节奏。
enum SnapZiPermissions {
    static func warmUpOnLaunch() async {
        try? await AudioSessionActivation.prepareForFeedbackPlayback()
        async let audioPrewarm: Void = SpeechService.shared.prewarmForPractice()
        await requestCameraIfNeeded()
        await requestMicrophoneIfNeeded()
        _ = await SpeechRecognitionService.shared.requestAuthorization()
        await audioPrewarm
    }

    private static func requestCameraIfNeeded() async {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        guard status == .notDetermined else { return }
        await withCheckedContinuation { continuation in
            AVCaptureDevice.requestAccess(for: .video) { _ in
                continuation.resume()
            }
        }
    }

    private static func requestMicrophoneIfNeeded() async {
        if #available(iOS 17.0, *) {
            let status = AVAudioApplication.shared.recordPermission
            guard status == .undetermined else { return }
            await withCheckedContinuation { continuation in
                AVAudioApplication.requestRecordPermission { _ in
                    continuation.resume()
                }
            }
        } else {
            let session = AVAudioSession.sharedInstance()
            guard session.recordPermission == .undetermined else { return }
            await withCheckedContinuation { continuation in
                session.requestRecordPermission { _ in
                    continuation.resume()
                }
            }
        }
    }
}
