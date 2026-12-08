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
            HStack(spacing: 0) {
                yellowSide(scale: scale)
                    .frame(width: geo.size.width * SnapZiCanvas.yellowShare)
                paperSide(scale: scale)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .ignoresSafeArea()
        .navigationBarHidden(true)
        .task { await runTour() }
        .onDisappear {
            SpeechService.shared.stop(screen: .intro)
        }
    }

    private func yellowSide(scale: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            AppTheme.mascot
            VStack(spacing: 0) {
                Color.clear.frame(height: 72 * scale)
                characterMark(scale: scale)
                Spacer(minLength: 16 * scale)
                PaipaiSlot(pose: "chin")
                    .frame(width: 380 * scale, height: 360 * scale)
                Spacer(minLength: 16 * scale)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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

    private func runTour() async {
        var pool = photos
        if pool.isEmpty {
            await Task.yield()
            pool = photos
        }
        chosen = Self.pick(from: pool)

        await speak(character)
        if await paused(500) { return }
        await speak("这个字是\(character)")
        if await paused(500) { return }
        await speak(character)
        if Task.isCancelled { return }

        guard !chosen.isEmpty else {
            interactive = true
            return
        }

        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
            showPhotos = true
        }
        if await paused(400) { return }

        for index in chosen.indices {
            if Task.isCancelled { return }
            pulse(index)
            await speak(chosen[index].wordPhrase)
            if index < chosen.count - 1, await paused(700) { return }
        }
        if Task.isCancelled { return }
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

    private func speak(_ text: String) async {
        if Task.isCancelled { return }
        let gate = SpeakGate()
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

    /// 被返回打断时返回 true。
    private func paused(_ milliseconds: Int) async -> Bool {
        do {
            try await Task.sleep(for: .milliseconds(milliseconds))
            return Task.isCancelled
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
