import AVFoundation
import SwiftUI

/// 从画面左侧跳入、落地反弹，节奏和首页相同。点一下轻轻压扁并播 stop。
struct PaipaiEntrance<Content: View>: View {
    var scale: CGFloat
    /// 整张图的边长。首页用标准边长；身体在图里更大的姿势要传更小的边长，看起来才一样大。
    var side: CGFloat
    var panelWidth: CGFloat
    var kind: PaipaiEntranceKind = .fromLeft
    /// 大于 0 时播入场。改成另一个正数会再跳一次，变成 0 则停掉声音。
    var runID: Int
    /// 接地线在图里的纵向位置，0 在顶、1 在底。
    var ground: CGFloat
    /// 身体最右不透明像素，用来算跳进画面前要藏到多远。
    var opaqueRight: CGFloat
    var hit: PaipaiHitBox
    var onTap: () -> Void
    @Binding var landed: Bool
    @ViewBuilder var content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var jumpToken = 0
    @State private var tapSquash: CGFloat = 1
    @State private var pokeToken = 0
    @State private var sound = PaipaiHopSound()

    var body: some View {
        content()
            .frame(width: side, height: side)
            .keyframeAnimator(initialValue: Pose(x: reduceMotion || kind == .hop ? 0 : offscreenX), trigger: jumpToken) { view, pose in
                view
                    .scaleEffect(x: 1, y: pose.squash, anchor: UnitPoint(x: 0.5, y: ground))
                    .offset(x: pose.x, y: pose.y)
            } keyframes: { _ in
                KeyframeTrack(\.x) {
                    LinearKeyframe(travelX, duration: beat.wait)
                    CubicKeyframe(0, duration: beat.rise + beat.drop)
                    LinearKeyframe(0, duration: PaipaiHop.afterJump)
                }
                KeyframeTrack(\.y) {
                    LinearKeyframe(0, duration: beat.wait)
                    CubicKeyframe(-beat.arc * scale, duration: beat.rise)
                    CubicKeyframe(0, duration: beat.drop)
                    LinearKeyframe(0, duration: PaipaiHop.squash)
                    CubicKeyframe(-PaipaiHop.rebound * scale, duration: PaipaiHop.reboundTime)
                    CubicKeyframe(0, duration: PaipaiHop.settle)
                }
                KeyframeTrack(\.squash) {
                    LinearKeyframe(1, duration: beat.wait + beat.rise + beat.drop)
                    CubicKeyframe(PaipaiHop.flatten, duration: PaipaiHop.squash)
                    CubicKeyframe(1, duration: PaipaiHop.release)
                    LinearKeyframe(1, duration: PaipaiHop.afterRelease)
                }
            }
            .scaleEffect(x: 1, y: tapSquash, anchor: UnitPoint(x: 0.5, y: ground))
            .contentShape(PaipaiBodyHit(box: hit))
            .onTapGesture(perform: poke)
            .opacity(kind == .hop || !reduceMotion || landed ? 1 : 0)
            .allowsHitTesting(landed)
            .accessibilityLabel("拍拍")
            .accessibilityAddTraits(.isButton)
            .task(id: runID) {
                guard runID > 0 else {
                    landed = false
                    tapSquash = 1
                    sound.silence()
                    return
                }
                landed = false
                tapSquash = 1
                if reduceMotion {
                    do {
                        try await Task.sleep(for: .seconds(beat.wait))
                    } catch {
                        return
                    }
                } else if kind == .fromLeft {
                    jumpToken += 1
                    await playEntranceSounds()
                } else {
                    jumpToken += 1
                    await waitForHop()
                }
                guard !Task.isCancelled, runID > 0 else { return }
                landed = true
            }
            .onDisappear {
                landed = false
                sound.silence()
            }
    }

    private func poke() {
        guard landed else { return }
        pokeToken += 1
        let token = pokeToken
        sound.play("stop")
        onTap()
        guard !reduceMotion else { return }
        withAnimation(.easeOut(duration: 0.08)) {
            tapSquash = 0.88
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(80))
            guard token == pokeToken else { return }
            withAnimation(.easeInOut(duration: 0.16)) {
                tapSquash = 1
            }
        }
    }

    private var beat: (wait: Double, rise: Double, drop: Double, arc: CGFloat) {
        switch kind {
        case .fromLeft:
            (PaipaiHop.wait, PaipaiHop.rise, PaipaiHop.drop, PaipaiHop.arc)
        case .hop:
            (PaipaiHop.placeHold, PaipaiHop.placeRise, PaipaiHop.placeDrop, PaipaiHop.placeArc)
        }
    }

    /// 从左侧跳入时的起点。原地跳不用这个值。
    private var travelX: CGFloat {
        kind == .fromLeft ? offscreenX : 0
    }

    private func waitForHop() async {
        let duration = beat.wait + beat.rise + beat.drop + PaipaiHop.afterJump
        do {
            try await Task.sleep(for: .seconds(duration))
        } catch {
            return
        }
    }

    private func playEntranceSounds() async {
        async let ready: Void = {
            try? await AudioSessionActivation.prepareForFeedbackPlayback()
        }()
        do {
            try await Task.sleep(for: .seconds(PaipaiHop.wait))
        } catch {
            return
        }
        guard !Task.isCancelled, runID > 0 else { return }
        _ = await ready
        guard !Task.isCancelled, runID > 0 else { return }
        sound.play("duang")
        do {
            try await Task.sleep(for: .seconds(PaipaiHop.jump))
        } catch {
            return
        }
        guard !Task.isCancelled, runID > 0 else { return }
        sound.play("stop")
        do {
            try await Task.sleep(for: .seconds(PaipaiHop.afterJump))
        } catch {
            return
        }
    }

    private var offscreenX: CGFloat {
        let originX = (panelWidth - side) / 2
        return -(originX + side * opaqueRight) - 16 * scale
    }
}

struct PaipaiHitBox {
    var minX: CGFloat
    var minY: CGFloat
    var maxX: CGFloat
    var maxY: CGFloat

    static let camera = PaipaiHitBox(minX: 394, minY: 388, maxX: 1682, maxY: 1637)
    static let cheer = PaipaiHitBox(minX: 272, minY: 275, maxX: 1782, maxY: 1753)
    static let chin = PaipaiHitBox(minX: 340, minY: 336, maxX: 1754, maxY: 1709)
    static let thumbsUp = PaipaiHitBox(minX: 244, minY: 386, maxX: 1844, maxY: 1669)
    static let celebrate = PaipaiHitBox(minX: 307, minY: 448, maxX: 1814, maxY: 1574)
}

enum PaipaiEntranceKind {
    /// 先在画面外，0.5 秒后跳入，落地反弹，并播 duang、stop。
    case fromLeft
    /// 一开始就在，轻轻跳起再落地反弹。不播声效。
    case hop
}

private struct PaipaiBodyHit: Shape {
    var box: PaipaiHitBox

    func path(in rect: CGRect) -> Path {
        let frame = CGRect(
            x: rect.minX + rect.width * box.minX / 2048,
            y: rect.minY + rect.height * box.minY / 2048,
            width: rect.width * (box.maxX - box.minX) / 2048,
            height: rect.height * (box.maxY - box.minY) / 2048
        )
        return Path(ellipseIn: frame)
    }
}

private struct Pose {
    var x: CGFloat
    var y: CGFloat = 0
    var squash: CGFloat = 1
}

enum PaipaiHop {
    static func side(_ scale: CGFloat) -> CGFloat {
        401 * 1.5 * scale
    }

    static let wait: Double = 0.50
    static let rise: Double = 0.20
    static let drop: Double = 0.20
    static let squash: Double = 0.08
    static let release: Double = 0.10
    static let reboundTime: Double = 0.16
    static let settle: Double = 0.18

    static var jump: Double { rise + drop }
    static var afterJump: Double { squash + reboundTime + settle }
    static var afterRelease: Double { reboundTime + settle - release }

    static let arc: CGFloat = 70
    static let rebound: CGFloat = 50
    /// 原地跳：先停一下让人看见，再跳得比原来的小幅弹跳更高。
    static let placeHold: Double = 0.20
    static let placeRise: Double = 0.24
    static let placeDrop: Double = 0.20
    static let placeArc: CGFloat = 60
    static let flatten: CGFloat = 0.70
    static let sway: CGFloat = 10
}

@MainActor
final class PaipaiHopSound {
    private var players: [String: AVAudioPlayer] = [:]

    func play(_ name: String) {
        let player = player(named: name)
        guard let player else { return }
        player.volume = 0.9
        player.currentTime = 0
        player.play()
    }

    func silence() {
        for player in players.values {
            player.stop()
        }
    }

    private func player(named name: String) -> AVAudioPlayer? {
        if let existing = players[name] { return existing }
        guard let url = Bundle.main.url(forResource: name, withExtension: "mp3"),
              let made = try? AVAudioPlayer(contentsOf: url) else { return nil }
        made.prepareToPlay()
        players[name] = made
        return made
    }
}
