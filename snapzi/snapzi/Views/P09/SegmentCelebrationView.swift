import SwiftUI

private struct HopMascot {
    var image: String
    var sideFactor: CGFloat
    var ground: CGFloat
    var opaqueRight: CGFloat
    var hit: PaipaiHitBox
}

/// 5-1、5-2、5-3 共用的左右分栏。左栏比首页的 64% 更宽。
struct CelebrationSplit<Right: View>: View {
    let headline: String
    let pose: String
    var note: String = ""
    /// 5-1、5-2 进页自动念的那句。没有这句时不念、不播庆祝声。
    var spokenLine: String? = nil
    /// 念完后播的庆祝声，不含扩展名。5-1 是 `well done`，5-2 是 `great job`。
    var cheerSound: String? = nil
    @ViewBuilder var right: (CGFloat) -> Right

    @State private var paipaiRun = 0
    @State private var paipaiLanded = false
    @State private var voiceReady = false
    @State private var didStartVoice = false

    var body: some View {
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            HStack(spacing: 0) {
                ZStack {
                    AppTheme.mascot
                    VStack(spacing: 0) {
                        Text(headline)
                            .font(.system(size: 100 * scale, weight: .black))
                            .foregroundStyle(.black)
                            .multilineTextAlignment(.center)
                            .minimumScaleFactor(0.7)
                            .padding(.top, 120 * scale)
                            .padding(.horizontal, 36 * scale)
                        if !note.isEmpty {
                            Text(note)
                                .font(.system(size: 32 * scale, weight: .medium))
                                .foregroundStyle(.black)
                                .multilineTextAlignment(.center)
                                .padding(.top, 16 * scale)
                                .padding(.horizontal, 36 * scale)
                        }
                        Spacer(minLength: 12 * scale)
                        if let hop = Self.hopMascot(for: pose) {
                            let side = PaipaiHop.side(scale) * hop.sideFactor
                            PaipaiEntrance(
                                scale: scale,
                                side: side,
                                panelWidth: 874 * scale,
                                kind: .hop,
                                runID: paipaiRun,
                                ground: hop.ground,
                                opaqueRight: hop.opaqueRight,
                                hit: hop.hit,
                                onTap: { playVoice(unlock: false) },
                                landed: $paipaiLanded
                            ) {
                                if pose == "thumbs-up" {
                                    ThumbsPaipaiLayers(scale: scale, landed: paipaiLanded)
                                } else if pose == "celebrate" {
                                    CelebratePaipaiLayers(scale: scale, landed: paipaiLanded)
                                } else {
                                    Image(hop.image)
                                        .resizable()
                                        .scaledToFit()
                                }
                            }
                            .frame(width: side, height: side)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .padding(.trailing, 100 * scale)
                            .padding(.bottom, 80 * scale)
                            .allowsHitTesting(voiceReady)
                        } else {
                            PaipaiSlot(pose: pose)
                                .frame(width: 500 * scale, height: 400 * scale)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                                .padding(.trailing, 100 * scale)
                                .padding(.bottom, 80 * scale)
                        }
                    }
                }
                .frame(width: 874 * scale, height: geo.size.height)

                ZStack {
                    AppTheme.paper
                    right(scale)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .ignoresSafeArea()
        .onAppear {
            guard Self.hopMascot(for: pose) != nil else { return }
            if paipaiRun == 0 { paipaiRun = 1 }
            guard !didStartVoice else { return }
            didStartVoice = true
            playVoice(unlock: true)
        }
    }

    private static func hopMascot(for pose: String) -> HopMascot? {
        switch pose {
        case "thumbs-up":
            HopMascot(
                image: "PaipaiThumbsUp",
                sideFactor: 1250.0 / 1284.0,
                ground: 1669.0 / 2048,
                opaqueRight: 1844.0 / 2048,
                hit: .thumbsUp
            )
        case "celebrate":
            HopMascot(
                image: "PaipaiCelebrate",
                sideFactor: 1250.0 / 1127.0,
                ground: 1574.0 / 2048,
                opaqueRight: 1814.0 / 2048,
                hit: .celebrate
            )
        default:
            nil
        }
    }

    /// 进页和点拍拍用同一段：先念这句，再播庆祝声。
    private func playVoice(unlock: Bool) {
        guard let spokenLine, !spokenLine.isEmpty else {
            if unlock { voiceReady = true }
            return
        }
        let soundName = cheerSound
        SpeechService.shared.speak(spokenLine, screen: .celebration, onFinish: {
            if let soundName {
                FeedbackSound.shared.playCheer(soundName)
            }
            let wait = (soundName.map { FeedbackSound.shared.cheerDuration($0) } ?? 0) + 0.25
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(wait))
                if unlock { voiceReady = true }
            }
        })
    }
}

/// 一段或二段队列走完进入 5-1，跟写通过进入 5-3。有答错的题也进 5-1。
struct SegmentCelebrationView: View {
    @Binding var path: NavigationPath
    let character: String
    let finishedSegment: Int

    private var headline: String {
        finishedSegment == 3 ? "你太棒了～" : "干得漂亮，继续"
    }

    private var spokenLine: String {
        finishedSegment == 3 ? "你太棒了" : "干得漂亮"
    }

    private var pose: String {
        finishedSegment == 3 ? "celebrate" : "thumbs-up"
    }

    private var cheerSoundName: String {
        finishedSegment == 3 ? "great job" : "well done"
    }

    var body: some View {
        CelebrationSplit(
            headline: headline,
            pose: pose,
            spokenLine: spokenLine,
            cheerSound: cheerSoundName
        ) { scale in
            SnapZiCircleButton(assetName: "IconCorrect", size: SnapZiCanvas.SideRail.diameter * scale, accessibilityTitle: "完成") {
                SpeechService.shared.stop(screen: .celebration)
                PracticeReplay.finishAfterCelebration(
                    path: &path,
                    character: character,
                    finished: finishedSegment
                )
                if finishedSegment == 3, ReviewPromptCenter.take() {
                    path.append(SnapZiRoute.reviewOffer)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
            .padding(.trailing, 60 * scale)
        }
        .navigationBarHidden(true)
        .onDisappear {
            SpeechService.shared.stop(screen: .celebration)
        }
    }
}

/// 5-1、5-2 落稳后：快门呼吸，眼睛偶尔眨一下，点赞手臂绕身体连接点上下轻转。
private struct ThumbsPaipaiLayers: View {
    var scale: CGFloat
    var landed: Bool

    @State private var shutterScale: CGFloat = 1
    @State private var blinking = false
    @State private var armAngle: Double = 0

    var body: some View {
        ZStack {
            Image(blinking ? "PaipaiThumbsBodyBlink" : "PaipaiThumbsBody")
                .resizable()
                .scaledToFit()
            Image("PaipaiThumbsArm")
                .resizable()
                .scaledToFit()
                .rotationEffect(.degrees(landed ? armAngle : 0), anchor: Self.shoulderAnchor)
            Image("PaipaiThumbsShutter")
                .resizable()
                .scaledToFit()
                .scaleEffect(landed ? shutterScale : 1, anchor: Self.shutterAnchor)
        }
        .task(id: landed) {
            guard landed else {
                shutterScale = 1
                blinking = false
                armAngle = 0
                return
            }
            await withTaskGroup(of: Void.self) { group in
                group.addTask { @MainActor in await breathe() }
                group.addTask { @MainActor in await blinkLoop() }
                group.addTask { @MainActor in await swingArm() }
            }
        }
    }

    private func breathe() async {
        var big = true
        while !Task.isCancelled {
            withAnimation(.easeInOut(duration: 1.2)) {
                shutterScale = big ? 1.3 : 1
            }
            big.toggle()
            do {
                try await Task.sleep(for: .seconds(1.2))
            } catch {
                return
            }
        }
    }

    private func blinkLoop() async {
        while !Task.isCancelled {
            let wait = Double.random(in: 1...3)
            do {
                try await Task.sleep(for: .seconds(wait))
            } catch {
                return
            }
            blinking = true
            do {
                try await Task.sleep(for: .milliseconds(120))
            } catch {
                return
            }
            blinking = false
        }
    }

    private func swingArm() async {
        var dir = -8.0
        while !Task.isCancelled {
            withAnimation(.easeInOut(duration: 0.9)) {
                armAngle = dir
            }
            dir = dir == -8 ? 8 : -8
            do {
                try await Task.sleep(for: .seconds(0.9))
            } catch {
                return
            }
        }
    }

    /// thumbs-layers.md：快门中心、手臂和身体的连接点。
    private static let shutterAnchor = UnitPoint(x: 1415.5 / 2048, y: 523.0 / 2048)
    private static let shoulderAnchor = UnitPoint(x: 505.0 / 2048, y: 1172.0 / 2048)
}

/// 5-3 落稳后：快门呼吸，眼睛偶尔眨一下，两只举起的手各绕身体连接点左右轻摆。
private struct CelebratePaipaiLayers: View {
    var scale: CGFloat
    var landed: Bool

    @State private var shutterScale: CGFloat = 1
    @State private var blinking = false
    @State private var armAngle: Double = 0

    var body: some View {
        ZStack {
            Image(blinking ? "PaipaiCelebrateBodyBlink" : "PaipaiCelebrateBody")
                .resizable()
                .scaledToFit()
            Image("PaipaiCelebrateArmLeft")
                .resizable()
                .scaledToFit()
                .rotationEffect(.degrees(landed ? armAngle : 0), anchor: Self.leftShoulder)
            Image("PaipaiCelebrateArmRight")
                .resizable()
                .scaledToFit()
                .rotationEffect(.degrees(landed ? armAngle : 0), anchor: Self.rightShoulder)
            Image("PaipaiCelebrateShutter")
                .resizable()
                .scaledToFit()
                .scaleEffect(landed ? shutterScale : 1, anchor: Self.shutterAnchor)
        }
        .task(id: landed) {
            guard landed else {
                shutterScale = 1
                blinking = false
                armAngle = 0
                return
            }
            await withTaskGroup(of: Void.self) { group in
                group.addTask { @MainActor in await breathe() }
                group.addTask { @MainActor in await blinkLoop() }
                group.addTask { @MainActor in await swingArms() }
            }
        }
    }

    private func breathe() async {
        var big = true
        while !Task.isCancelled {
            withAnimation(.easeInOut(duration: 1.2)) {
                shutterScale = big ? 1.3 : 0.9
            }
            big.toggle()
            do {
                try await Task.sleep(for: .seconds(1.2))
            } catch {
                return
            }
        }
    }

    private func blinkLoop() async {
        while !Task.isCancelled {
            let wait = Double.random(in: 1...3)
            do {
                try await Task.sleep(for: .seconds(wait))
            } catch {
                return
            }
            blinking = true
            do {
                try await Task.sleep(for: .milliseconds(120))
            } catch {
                return
            }
            blinking = false
        }
    }

    private func swingArms() async {
        var dir = -8.0
        while !Task.isCancelled {
            withAnimation(.easeInOut(duration: 0.9)) {
                armAngle = dir
            }
            dir = dir == -8 ? 8 : -8
            do {
                try await Task.sleep(for: .seconds(0.9))
            } catch {
                return
            }
        }
    }

    /// celebrate-layers.md：快门中心、左右手臂和身体的连接点。
    private static let shutterAnchor = UnitPoint(x: 1317.5 / 2048, y: 567.0 / 2048)
    private static let leftShoulder = UnitPoint(x: 485.0 / 2048, y: 991.0 / 2048)
    private static let rightShoulder = UnitPoint(x: 1646.0 / 2048, y: 970.0 / 2048)
}
