import SwiftData
import SwiftUI

/// 拍过照片之后，先听这个字，再逐张听照片上的词。自动介绍结束前，字和照片都不能点。
struct CharacterIntroView: View {
    @Binding var path: NavigationPath
    let character: String

    @Query private var photos: [CapturedWordPhoto]

    @State private var chosen: [CapturedWordPhoto] = []
    @State private var showPhotos = false
    @State private var emphasized: Int?
    @State private var interactive = false
    @State private var paipaiRun = 0
    @State private var paipaiLanded = false
    @State private var introToken = 0
    @State private var activeGate: SpeakGate?

    init(path: Binding<NavigationPath>, character: String) {
        _path = path
        self.character = character
        let keyword = character
        _photos = Query(
            filter: #Predicate<CapturedWordPhoto> { $0.keywordCharacter == keyword },
            sort: [SortDescriptor(\.createdAt)]
        )
    }

    var body: some View {
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            ZStack(alignment: .topLeading) {
                HStack(alignment: .top, spacing: 0) {
                    yellowSide(scale: scale, panelWidth: geo.size.width * SnapZiCanvas.yellowShare)
                        .frame(
                            width: geo.size.width * SnapZiCanvas.yellowShare,
                            height: geo.size.height,
                            alignment: .top
                        )
                    paperSide(scale: scale)
                        .frame(maxWidth: .infinity)
                        .frame(height: geo.size.height)
                }
                SnapZiCircleButton(
                    assetName: "IconBack",
                    size: SnapZiCanvas.CornerButton.diameter * scale,
                    accessibilityTitle: "返回"
                ) {
                    SpeechService.shared.stop(screen: .intro)
                    path.removeLast()
                }
                .padding(.top, SnapZiCanvas.CornerButton.top * scale)
                .padding(.leading, SnapZiCanvas.CornerButton.edge * scale)
            }
        }
        .ignoresSafeArea()
        .navigationBarHidden(true)
        .onAppear { paipaiRun += 1 }
        .task { await runTour() }
        .onDisappear {
            SpeechService.shared.stop(screen: .intro)
        }
    }

    private func yellowSide(scale: CGFloat, panelWidth: CGFloat) -> some View {
        let side = PaipaiHop.side(scale) * (1250.0 / 1374.0)
        return ZStack(alignment: .topLeading) {
            AppTheme.mascot
            VStack(spacing: 0) {
                Color.clear.frame(height: 102 * scale)
                characterMark(scale: scale)
                Spacer(minLength: 8 * scale)
                PaipaiEntrance(
                    scale: scale,
                    side: side,
                    panelWidth: panelWidth,
                    kind: .hop,
                    runID: paipaiRun,
                    ground: 1709.0 / 2048,
                    opaqueRight: 1754.0 / 2048,
                    hit: .chin,
                    onTap: { replayCharacterLine() },
                    landed: $paipaiLanded
                ) {
                    ChinPaipaiLayers(scale: scale, landed: paipaiLanded)
                }
                .offset(y: -25 * scale)
                .allowsHitTesting(interactive)
                Spacer(minLength: 8 * scale)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private func paperSide(scale: CGFloat) -> some View {
        ZStack {
            AppTheme.paper
            if showPhotos {
                photoGrid(scale: scale)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
    }

    private func characterMark(scale: CGFloat) -> some View {
        Button {
            SpeechService.shared.speak(character, screen: .intro)
        } label: {
            Text(character)
                .font(.system(size: 176 * scale, weight: .black))
                .foregroundStyle(.black)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(interactive)
        .accessibilityLabel(interactive ? "\(character)的读音" : character)
    }

    private func photoGrid(scale: CGFloat) -> some View {
        let tile = 150 * scale
        let columns = [
            GridItem(.fixed(tile), spacing: 56 * scale),
            GridItem(.fixed(tile), spacing: 56 * scale),
        ]
        return LazyVGrid(columns: columns, spacing: 44 * scale) {
            ForEach(Array(chosen.enumerated()), id: \.element.persistentModelID) { index, photo in
                photoCard(photo, index: index, side: tile, scale: scale)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func photoCard(_ photo: CapturedWordPhoto, index: Int, side: CGFloat, scale: CGFloat) -> some View {
        Button {
            SpeechService.shared.speak(photo.wordPhrase, screen: .intro)
        } label: {
            VStack(spacing: 12 * scale) {
                photoImage(photo, side: side, index: index, scale: scale)
                Text(photo.wordPhrase)
                    .font(.system(size: 36 * scale, weight: .bold))
                    .foregroundStyle(.black)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            .frame(width: side)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(interactive)
        .zIndex(emphasized == index ? 1 : 0)
        .accessibilityLabel(photo.wordPhrase)
    }

    @ViewBuilder
    private func photoImage(_ photo: CapturedWordPhoto, side: CGFloat, index: Int, scale: CGFloat) -> some View {
        Group {
            if let ui = PhotoStorage.load(relativePath: photo.relativePath) {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
            } else {
                AppTheme.card
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 24 * scale, style: .continuous))
        .scaleEffect(emphasized == index ? 1.5 : 1)
        .animation(.easeInOut(duration: 0.16), value: emphasized)
    }

    /// 和进页时同一句：字，停 0.5 秒，这个字是字，停 0.5 秒，字。
    private func replayCharacterLine() {
        guard interactive else { return }
        introToken += 1
        let token = introToken
        Task { await speakCharacterLines(token: token) }
    }

    private func speakCharacterLines(token: Int) async {
        await speak(character, token: token)
        if await paused(500, token: token) { return }
        await speak("这个字是\(character)", token: token)
        if await paused(500, token: token) { return }
        await speak(character, token: token)
    }

    private func runTour() async {
        let token = introToken
        var pool = photos
        if pool.isEmpty {
            await Task.yield()
            pool = photos
        }
        guard token == introToken else { return }
        chosen = Self.pick(from: pool)

        await speakCharacterLines(token: token)
        if Task.isCancelled { return }
        if token != introToken {
            interactive = true
            if !chosen.isEmpty { showPhotos = true }
            return
        }

        guard !chosen.isEmpty else {
            interactive = true
            return
        }

        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
            showPhotos = true
        }
        if await paused(400, token: token) {
            if token != introToken { interactive = true }
            return
        }

        for index in chosen.indices {
            if Task.isCancelled { return }
            if token != introToken {
                interactive = true
                return
            }
            pulse(index)
            await speak(chosen[index].wordPhrase, token: token)
            if index < chosen.count - 1, await paused(700, token: token) {
                if token != introToken { interactive = true }
                return
            }
        }
        if Task.isCancelled || token != introToken { return }
        interactive = true
    }

    /// 词还在读的时候，照片很快放大再缩回。
    private func pulse(_ index: Int) {
        emphasized = index
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(160))
            guard emphasized == index else { return }
            emphasized = nil
        }
    }

    private func speak(_ text: String, token: Int) async {
        if Task.isCancelled || token != introToken { return }
        activeGate?.finish()
        let gate = SpeakGate()
        activeGate = gate
        await withTaskCancellationHandler {
            SpeechService.shared.speak(text, screen: .intro, onFinish: {
                gate.finish()
            })
            await gate.wait()
        } onCancel: {
            gate.finish()
            Task { @MainActor in
                SpeechService.shared.stop(screen: .intro)
            }
        }
    }

    /// 被返回或重新点拍拍打断时返回 true。
    private func paused(_ milliseconds: Int, token: Int) async -> Bool {
        do {
            try await Task.sleep(for: .milliseconds(milliseconds))
            return Task.isCancelled || token != introToken
        } catch {
            return true
        }
    }

    private static func pick(from photos: [CapturedWordPhoto]) -> [CapturedWordPhoto] {
        guard photos.count > 4 else { return photos }
        return Array(photos.shuffled().prefix(4))
    }
}

/// 一句读完，或返回把任务取消，都只放行一次。
private final class SpeakGate: @unchecked Sendable {
    private let lock = NSLock()
    nonisolated(unsafe) private var continuation: CheckedContinuation<Void, Never>?
    nonisolated(unsafe) private var finished = false

    nonisolated func wait() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            lock.lock()
            if finished {
                lock.unlock()
                continuation.resume()
            } else {
                self.continuation = continuation
                lock.unlock()
            }
        }
    }

    nonisolated func finish() {
        lock.lock()
        let pending = self.continuation
        self.continuation = nil
        finished = true
        lock.unlock()
        pending?.resume()
    }
}

/// 1-4 落稳后：快门呼吸，眼睛偶尔眨一下，托腮的手掌绕手腕轻转。
private struct ChinPaipaiLayers: View {
    var scale: CGFloat
    var landed: Bool

    @State private var shutterScale: CGFloat = 1
    @State private var blinking = false
    @State private var handAngle: Double = 0

    var body: some View {
        ZStack {
            Image(blinking ? "PaipaiChinBodyBlink" : "PaipaiChinBody")
                .resizable()
                .scaledToFit()
            Image("PaipaiChinHand")
                .resizable()
                .scaledToFit()
                .rotationEffect(.degrees(landed ? handAngle : 0), anchor: Self.wristAnchor)
            Image("PaipaiChinShutter")
                .resizable()
                .scaledToFit()
                .scaleEffect(landed ? shutterScale : 1, anchor: Self.shutterAnchor)
        }
        .task(id: landed) {
            guard landed else {
                shutterScale = 1
                blinking = false
                handAngle = 0
                return
            }
            await withTaskGroup(of: Void.self) { group in
                group.addTask { @MainActor in await breathe() }
                group.addTask { @MainActor in await blinkLoop() }
                group.addTask { @MainActor in await swingHand() }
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

    private func swingHand() async {
        var dir = -8.0
        while !Task.isCancelled {
            withAnimation(.easeInOut(duration: 0.9)) {
                handAngle = dir
            }
            dir = dir == -8 ? 8 : -8
            do {
                try await Task.sleep(for: .seconds(0.9))
            } catch {
                return
            }
        }
    }

    /// chin-layers.md：快门中心、手腕支点。
    private static let shutterAnchor = UnitPoint(x: 1352.0 / 2048, y: 484.5 / 2048)
    private static let wristAnchor = UnitPoint(x: 569.0 / 2048, y: 1316.0 / 2048)
}
