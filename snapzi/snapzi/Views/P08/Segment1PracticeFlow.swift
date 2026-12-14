import SwiftUI
import SwiftData

struct Segment1PracticeFlow: View {
    @Environment(\.modelContext) private var modelContext
    @Binding var path: NavigationPath
    let character: String

    @State private var session: Segment1Session
    @State private var phase: Phase = .waiting
    @State private var matched = Set<Int>()
    @State private var listenGeneration = 0
    @State private var glyphChoices: [String] = []
    @State private var speakAttempts = 0
    @State private var pickedGlyph: String?
    private let roundPaths: [String]

    enum Phase { case waiting, recording, correct, released }

    init(path: Binding<NavigationPath>, character: String, photos: [CapturedWordPhoto]) {
        _path = path
        self.character = character
        roundPaths = photos.map(\.relativePath)
        let restored = PracticeMemory.segment1Restore(for: character)
        _session = State(initialValue: Segment1Session(
            character: character,
            items: photos.map { ($0.wordPhrase, $0.relativePath) },
            speakingLimited: restored == nil && PracticeReplay.limitSpeakingThisRound,
            restored: restored
        ))
    }


    var body: some View {
        let step = session.current
        Group {
            switch step {
            case let .read(word, path, _):
                readPage(word: word, path: path)
            case let .listen(word, path):
                readPage(word: word, path: path)
            case let .tap(path, _):
                tapShell(path: path)
            case nil:
                AppTheme.paper.ignoresSafeArea()
            }
        }
        .navigationBarHidden(true)
        .task(id: PracticeReplay.viewInstanceID) { beginQuestion() }
        .onDisappear {
            invalidateListening()
            SpeechRecognitionService.shared.stopListening()
        }
    }

    private func readPage(word: String, path: String) -> some View {
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            let photoSide = 459 * scale
            let recordSide = 176 * scale
            ZStack(alignment: .topLeading) {
                AppTheme.paper
                photo(path, side: photoSide, corner: 50 * scale)
                    .padding(.leading, 90 * scale)
                    .padding(.top, 160 * scale)

                HStack(alignment: .center, spacing: 34 * scale) {
                    WordCharBoxes(word: word, matched: shownMatches(in: word), scale: scale)
                    speakButton(word: word, scale: scale)
                }
                .padding(.leading, 126 * scale)
                .padding(.top, (160 + 459 + 16) * scale)

            }
            .frame(width: geo.size.width, height: geo.size.height)
            .overlay(alignment: .topLeading) {
                if showsBack {
                    PracticeCornerButton.back(scale: scale) { leaveToHub() }
                }
            }
            .overlay(alignment: .topTrailing) {
                if !lookAndListen {
                    statusIcon(side: recordSide)
                        .padding(.trailing, 86 * scale)
                        .offset(y: 306 * scale)
                }
            }
            .overlay(alignment: .topTrailing) {
                if showsNext {
                    PracticeCornerButton.next(scale: scale) { goNext() }
                }
            }
        }
        .ignoresSafeArea()
    }

    private func tapShell(path: String) -> some View {
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            ZStack {
                AppTheme.sky.ignoresSafeArea()
                tapPage(path: path, scale: scale)
            }
            .overlay(alignment: .topLeading) {
                if showsBack {
                    PracticeCornerButton.back(scale: scale) { leaveToHub() }
                }
            }
            .overlay(alignment: .topTrailing) {
                if showsNext {
                    PracticeCornerButton.next(scale: scale) { goNext() }
                }
            }
        }
        .ignoresSafeArea()
    }

    private func tapPage(path: String, scale: CGFloat) -> some View {
        let photoTop: CGFloat = 80
        let photoSide: CGFloat = 430
        let tile: CGFloat = 160
        let rowTop = photoTop + (photoSide - tile) / 2
        return ZStack(alignment: .topLeading) {
            photo(path, side: photoSide * scale, corner: 50 * scale)
                .padding(.leading, 56 * scale)
                .padding(.top, photoTop * scale)
            HStack(spacing: 26 * scale) {
                ForEach(glyphChoices, id: \.self) { text in
                    Button {
                        chooseGlyph(text)
                    } label: {
                        glyphFace(text, scale: scale)
                    }
                    .buttonStyle(.plain)
                    .disabled(phase != .waiting)
                }
            }
            .padding(.leading, 599 * scale)
            .padding(.top, rowTop * scale)
        }
    }

    private func photo(_ path: String, side: CGFloat, corner: CGFloat) -> some View {
        Group {
            if let ui = PhotoStorage.load(relativePath: path) {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
                    .frame(width: side, height: side)
                    .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            }
        }
    }

    private func glyphFace(_ text: String, scale: CGFloat) -> some View {
        let showCorrect = phase == .correct && text == character
        let showWrong = phase == .released && text == pickedGlyph && text != character
        let showCorrectPlain = phase == .released && text == character
        let outlined = !showCorrect && !showCorrectPlain && !showWrong
        let fill: Color = showCorrect || showCorrectPlain
            ? ReadMark.green
            : (showWrong ? ReadMark.red : Color.white)
        return ZStack {
            if showCorrect {
                Image(systemName: "checkmark")
                    .font(.system(size: 72 * scale, weight: .bold))
                    .foregroundStyle(.white)
            } else if showWrong {
                Image(systemName: "xmark")
                    .font(.system(size: 72 * scale, weight: .bold))
                    .foregroundStyle(.white)
            } else {
                Text(text)
                    .font(.system(size: 64 * scale, weight: .bold))
                    .foregroundStyle(.black)
            }
        }
        .frame(width: 160 * scale, height: 160 * scale)
        .background(fill, in: RoundedRectangle(cornerRadius: 28 * scale, style: .continuous))
        .overlay {
            if outlined {
                RoundedRectangle(cornerRadius: 28 * scale, style: .continuous)
                    .strokeBorder(AppTheme.hanzi, lineWidth: 4 * scale)
            }
        }
    }

    private func chooseGlyph(_ text: String) {
        guard phase == .waiting else { return }
        SpeechService.shared.stop()
        pickedGlyph = text
        if text == character {
            phase = .correct
            FeedbackSound.shared.playCorrect()
        } else {
            phase = .released
        }
    }

    private func speakButton(word: String, scale: CGFloat) -> some View {
        let locked = phase == .recording
        let height = 73 * scale
        return Button {
            SpeechService.shared.speak(word, screen: .segment1)
        } label: {
            Image("IconVoice")
                .resizable()
                .scaledToFit()
                .frame(width: 48 * scale, height: 40 * scale)
                .frame(width: 173 * scale, height: height)
                .background(locked ? Color.gray.opacity(0.4) : AppTheme.button, in: Capsule())
        }
        .buttonStyle(RaisedPressButtonStyle())
        .disabled(locked)
        .accessibilityLabel("读音")
    }

    private var lookAndListen: Bool {
        if case .listen = session.current { return true }
        return false
    }

    /// 出题时可以回 1-3。开口题一开始收音，返回就收起。点选题没有单独的答题阶段。
    private var showsBack: Bool {
        if lookAndListen { return true }
        return phase == .waiting
    }

    private func leaveToHub() {
        rememberPlace()
        PracticeReplay.cancel()
        SpeechService.shared.stop()
        invalidateListening()
        SpeechRecognitionService.shared.stopListening()
        PracticeReplay.returnToHub(path: &path)
    }

    private var showsNext: Bool {
        lookAndListen || phase == .correct || phase == .released
    }

    @ViewBuilder
    private func statusIcon(side: CGFloat) -> some View {
        switch phase {
        case .waiting:
            BreathingMicButton(size: side) {
                guard case let .read(word, _, _) = session.current else { return }
                startRecording(word: word)
            }
        case .recording:
            RecordingMicIndicator(size: side)
        case .correct:
            SnapZiCircleButton(systemName: "checkmark", size: side, color: ReadMark.green, playsTap: false) {}
                .allowsHitTesting(false)
        case .released:
            SnapZiCircleButton(systemName: "xmark", size: side, color: ReadMark.red, playsTap: false) {}
                .allowsHitTesting(false)
        }
    }

    /// 看图听读音时，目标字亮出来。判对时目标字一定在 matched 里。判错时目标字保持黑色，其余字按实际读到的显示。
    private func shownMatches(in word: String) -> Set<Int> {
        if lookAndListen {
            var set = matched
            for (index, char) in word.enumerated() where String(char) == character {
                set.insert(index)
            }
            return set
        }
        if phase == .released {
            var set = matched
            for (index, char) in word.enumerated() where String(char) == character {
                set.remove(index)
            }
            return set
        }
        return matched
    }

    private func beginQuestion() {
        invalidateListening()
        SpeechRecognitionService.shared.stopListening()
        phase = .waiting
        matched = []
        glyphChoices = []
        pickedGlyph = nil
        speakAttempts = 0
        guard session.current != nil else { return }
        rememberPlace()
        switch session.current {
        case let .read(_, _, isReturn):
            let prompt = isReturn ? "我们再看一次这张" : "这张图是什么？"
            SpeechService.shared.speak(prompt, screen: .segment1)
            Task { _ = await SpeechRecognitionService.shared.requestAuthorization() }
        case let .listen(word, _):
            phase = .released
            SpeechService.shared.speak(word, screen: .segment1)
        case let .tap(_, word):
            glyphChoices = Self.glyphChoices(character: character, word: word)
            SpeechService.shared.speak("点一点\(character)", screen: .segment1)
        case nil:
            return
        }
    }

    private func rememberPlace() {
        PracticeMemory.saveSegment1(
            character: character,
            photoPaths: roundPaths,
            steps: session.steps,
            index: session.index,
            pending: session.pendingSpeaking
        )
    }

    private func startRecording(word: String) {
        guard phase == .waiting else { return }
        SpeechService.shared.stop()
        phase = .recording
        let generation = invalidateListening()
        Task {
            await FeedbackSound.shared.playListenOpen()
            guard generation == listenGeneration, phase == .recording else { return }
            let authorized = await SpeechRecognitionService.shared.requestAuthorization()
            guard generation == listenGeneration, phase == .recording else { return }
            guard authorized else {
                phase = .waiting
                return
            }
            await listen(word: word, generation: generation)
            try? await Task.sleep(for: .seconds(8))
            guard generation == listenGeneration, phase == .recording else { return }
            noteSpeakingMiss()
        }
    }

    private func listen(word: String, generation: Int) async {
        guard generation == listenGeneration, phase == .recording else { return }
        try? await SpeechRecognitionService.shared.startListening { partial in
            Task { @MainActor in
                guard generation == listenGeneration, phase == .recording else { return }
                applyMatch(partial, word: word)
            }
        } onFinish: { final in
            Task { @MainActor in
                guard generation == listenGeneration, phase == .recording else { return }
                applyMatch(final, word: word)
                guard phase == .recording else { return }
                if final.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    try? await Task.sleep(for: .milliseconds(300))
                    await listen(word: word, generation: generation)
                    return
                }
                noteSpeakingMiss()
            }
        }
    }

    private func applyMatch(_ recognition: String, word: String) {
        guard !recognition.isEmpty else { return }
        let next = SpeechRecognitionService.matchedCharacterIndices(in: word, recognition: recognition)
        let gained = next.subtracting(matched)
        matched = next
        if PronunciationMatch.accepts(character: character, recognition: recognition) {
            revealTarget(in: word)
            finishQuestion(success: true)
            return
        }
        if !gained.isEmpty {
            FeedbackSound.shared.playGlyphMatch()
        }
    }

    private func revealTarget(in word: String) {
        for (index, char) in word.enumerated() where String(char) == character {
            matched.insert(index)
        }
    }

    /// 一次开口没对上先回到麦克风。两次都没对上打红叉，并播正确读音。
    private func noteSpeakingMiss() {
        guard phase == .recording else { return }
        invalidateListening()
        SpeechRecognitionService.shared.stopListening()
        speakAttempts += 1
        if speakAttempts >= 2 {
            releaseSpeaking()
        } else {
            phase = .waiting
        }
    }

    private func finishQuestion(success: Bool) {
        guard phase == .recording else { return }
        invalidateListening()
        SpeechRecognitionService.shared.stopListening()
        if success {
            phase = .correct
            FeedbackSound.shared.playCorrectAfterRecording()
            return
        }
        releaseSpeaking()
    }

    private func releaseSpeaking() {
        phase = .released
        if case let .read(word, _, _) = session.current {
            Task {
                await SpeechRecognitionService.shared.drainRecordingForFeedback()
                guard phase == .released else { return }
                SpeechService.shared.speak(word, screen: .segment1)
            }
        }
    }

    @discardableResult
    private func invalidateListening() -> Int {
        listenGeneration += 1
        return listenGeneration
    }

    private func goNext() {
        SpeechService.shared.stop()
        let step = session.current
        let passed = phase == .correct
        let releasedPronunciation = session.resolve(passed: passed)
        if case .read = step {
            if passed {
                PracticeMemory.setNeedsPractice(character, false)
            } else if releasedPronunciation {
                PracticeMemory.setNeedsPractice(character, true)
                PracticeReplay.notePronunciationReleased()
            }
        }
        guard session.current != nil else {
            PracticeMemory.clearBookmark(character)
            let record = CharacterProgressStore.record(for: character, in: modelContext)
            record.segment1Complete = true
            record.mastery = .recognizing
            try? modelContext.save()
            path.append(SnapZiRoute.segmentCelebration(character, 1))
            return
        }
        FeedbackSound.shared.playTap()
        beginQuestion()
    }

    private static func glyphChoices(character: String, word: String) -> [String] {
        var banned = Set(word.map { String($0) })
        banned.insert(character)
        let others = KeywordCatalog.shared.distractors(excluding: banned, count: 2)
        return ([character] + others).shuffled()
    }
}

/// 等待点按时，整颗麦克风按钮缓慢放大缩小。
private enum ReadMark {
    static let green = Color(red: 114.0 / 255, green: 185.0 / 255, blue: 99.0 / 255)
    static let red = Color(red: 208.0 / 255, green: 77.0 / 255, blue: 61.0 / 255)
}

struct BreathingMicButton: View {
    var size: CGFloat
    var action: () -> Void
    @State private var expanded = false

    var body: some View {
        SnapZiCircleButton(
            assetName: "IconMic",
            size: size,
            color: AppTheme.button,
            raised: true,
            accessibilityTitle: "录音",
            playsTap: false,
            action: action
        )
        .scaleEffect(expanded ? 1.08 : 0.94)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                expanded = true
            }
        }
    }
}

/// 收音中：橙色圆不变，中间的声波各自伸缩。
struct RecordingMicIndicator: View {
    var size: CGFloat

    private let levels: [CGFloat] = [0.28, 0.42, 0.62, 0.9, 0.5, 0.36, 0.7, 0.32]

    var body: some View {
        TimelineView(.animation) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                Circle()
                    .fill(AppTheme.button)
                    .frame(width: size, height: size)
                    .shadow(color: .black.opacity(0.28), radius: 7, x: 0, y: 6)
                HStack(alignment: .center, spacing: size * 0.032) {
                    ForEach(Array(levels.enumerated()), id: \.offset) { index, level in
                        let wave = 0.45 + 0.55 * abs(sin(time * 5.5 + Double(index) * 0.7))
                        Capsule()
                            .fill(Color.white)
                            .frame(width: size * 0.05, height: size * level * wave)
                    }
                }
            }
        }
        .accessibilityLabel("正在收音")
    }
}

struct WordCharBoxes: View {
    let word: String
    let matched: Set<Int>
    var scale: CGFloat = 1

    var body: some View {
        HStack(spacing: 2 * scale) {
            ForEach(Array(word.enumerated()), id: \.offset) { index, char in
                Text(String(char))
                    .font(.system(size: 36 * scale, weight: .bold))
                    .foregroundStyle(matched.contains(index) ? ReadMark.green : .black)
            }
        }
        .padding(.horizontal, 28 * scale)
        .frame(height: 83 * scale)
        .background(Color.white, in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(AppTheme.hanzi, lineWidth: 4 * scale)
        )
    }
}

struct Segment1PracticeFlowLoader: View {
    @Environment(\.modelContext) private var modelContext
    @Binding var path: NavigationPath
    let character: String

    var body: some View {
        let photos = PracticeReplay.roundPhotos(
            for: character,
            in: CharacterProgressStore.photos(for: character, in: modelContext)
        )
        Segment1PracticeFlow(path: $path, character: character, photos: photos)
    }
}
