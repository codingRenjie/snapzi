import AudioToolbox
import CoreHaptics
import UIKit

/// 书写跟笔时的触感。iPad 多数机型没有 Taptic，`UIImpactFeedbackGenerator` 无效，需 Core Haptics 或替代反馈。
@MainActor
enum PracticeStrokeHaptics {
    private static var engine: CHHapticEngine?

    static var supportsCoreHaptics: Bool {
        CHHapticEngine.capabilitiesForHardware().supportsHaptics
    }

    static func warmUp() {
        guard supportsCoreHaptics else { return }
        guard engine == nil else {
            try? engine?.start()
            return
        }
        do {
            let created = try CHHapticEngine()
            created.playsHapticsOnly = true
            created.resetHandler = {
                try? engine?.start()
            }
            created.stoppedHandler = { _ in
                try? engine?.start()
            }
            try created.start()
            engine = created
        } catch {
            engine = nil
        }
    }

    /// 沿笔顺推进时调用。有硬件则震；否则极短提示音模拟「笔锋」。
    static func tick(intensity: Float = 0.62) {
        if playCoreHaptic(intensity: intensity) { return }
        let impact = UIImpactFeedbackGenerator(style: .medium)
        impact.prepare()
        impact.impactOccurred(intensity: CGFloat(intensity))
        if !supportsCoreHaptics {
            FeedbackSound.shared.playStrokeTick()
        }
    }

    private static func playCoreHaptic(intensity: Float) -> Bool {
        guard supportsCoreHaptics else { return false }
        warmUp()
        guard let engine else { return false }
        let clamped = min(max(intensity, 0.2), 1)
        let event = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: clamped),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.42),
            ],
            relativeTime: 0
        )
        do {
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
            return true
        } catch {
            return false
        }
    }
}
