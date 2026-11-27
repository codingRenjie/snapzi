import SwiftUI
import SwiftData

struct Segment2PracticeFlowLoader: View {
    @Environment(\.modelContext) private var modelContext
    @Binding var path: NavigationPath
    let character: String

    var body: some View {
        let photos = CharacterProgressStore.photos(for: character, in: modelContext)
        Segment2PracticeFlow(path: $path, character: character, photos: photos)
    }
}

struct Segment2PracticeFlow: View {
    @Environment(\.modelContext) private var modelContext
    @Binding var path: NavigationPath
    let character: String

    @State private var session: Segment2Session
    @State private var feedback: Feedback?
    /// 答错后点「下一题」重练同一题时递增，用于重建题目视图。
    @State private var questionAttempt = 0

    enum Feedback { case correct, wrong }

    init(path: Binding<NavigationPath>, character: String, photos: [CapturedWordPhoto]) {
        _path = path
        self.character = character
        _session = State(initialValue: Segment2Session.build(character: character, photos: photos))
    }

    /// 判定后只留右上角下一题。
    private var hidesBackAfterAnswer: Bool {
        session.current != nil
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if !hidesBackAfterAnswer || feedback == nil {
                    SnapZiCircleButton(systemName: "arrow.left", size: 72, accessibilityTitle: "返回") {
                        PracticeReplay.cancel()
                        SpeechService.shared.stop()
                        path.removeLast()
                    }
                }
                Spacer()
                if feedback != nil {
                    SnapZiCircleButton(
                        systemName: "arrow.right",
                        size: hidesBackAfterAnswer ? 72 : 78,
                        accessibilityTitle: "下一题",
                        playsTap: false
                    ) {
                        advance()
                    }
                }
            }
            .padding(.horizontal, 24)

            if let question = session.current {
                questionView(question)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppTheme.sky.ignoresSafeArea())
        .navigationBarHidden(true)
        .task(id: segment2PromptTaskID) {
            guard feedback == nil, session.current != nil else { return }
            await SpeechService.shared.flushOutput()
            guard feedback == nil, session.current != nil else { return }
            speakSegment2Prompt(for: session.current)
        }
        .onDisappear {
            SpeechRecognitionService.shared.stopListening()
            SpeechService.shared.stop(screen: .segment2)
        }
    }

    private var segment2PromptTaskID: String {
        "\(PracticeReplay.viewInstanceID)-\(session.index)-\(questionAttempt)"
    }

    private func speakSegment2Prompt(for question: Segment2Kind?) {
        guard let question else { return }
        switch question {
        case let .listenPickPhoto(word, _):
            SpeechService.shared.speak("哪一张图是\(word)？", screen: .segment2)
        case .threePhotosPickChar:
            SpeechService.shared.speak("这三张图同时包含了哪一个字？", screen: .segment2)
        case .readCharacter:
            SpeechService.shared.speak("这个字读什么？", screen: .segment2)
        }
    }

    @ViewBuilder
    private func questionView(_ question: Segment2Kind) -> some View {
        switch question {
        case let .listenPickPhoto(word, correctPath):
            ListenPickPhotoView(
                word: word,
                correctPath: correctPath,
                photos: allPhotoPaths(),
                distractors: distractorPhotoPaths(),
                feedback: feedback
            ) { success in
                feedback = success ? .correct : .wrong
                if success {
                    FeedbackSound.shared.playCorrect()
                } else {
                    FeedbackSound.shared.playWrong()
                }
            }
            .id("listen-\(session.index)-\(questionAttempt)")
        case let .threePhotosPickChar(paths, words):
            ThreePickCharView(
                character: character,
                paths: paths,
                words: words,
                feedback: feedback
            ) { success in
                feedback = success ? .correct : .wrong
                if success {
                    FeedbackSound.shared.playCorrect()
                } else {
                    FeedbackSound.shared.playWrong()
                }
            }
            .id("three-\(session.index)-\(questionAttempt)")
        case .readCharacter:
            ReadCharacterView(character: character, feedback: feedback) { success in
                feedback = success ? .correct : .wrong
            }
            .id("read-\(session.index)-\(questionAttempt)")
        }
    }

    private func allPhotoPaths() -> [(String, String)] {
        CharacterProgressStore.photos(for: character, in: modelContext)
            .map { ($0.relativePath, $0.wordPhrase) }
    }

    private func distractorPhotoPaths() -> [(String, String)] {
        CharacterProgressStore.allPhotos(in: modelContext)
            .filter { $0.keywordCharacter != character }
            .map { ($0.relativePath, $0.wordPhrase) }
    }

    private func advance() {
        guard let feedback else { return }
        let opensCelebration = feedback == .correct && session.isLast
        if !opensCelebration {
            FeedbackSound.shared.playTap()
        }
        guard feedback == .correct else {
            self.feedback = nil
            questionAttempt += 1
            return
        }
        self.feedback = nil
        if session.isLast {
            let record = CharacterProgressStore.record(for: character, in: modelContext)
            record.segment2Complete = true
            try? modelContext.save()
            path.append(SnapZiRoute.segmentCelebration(character, 2))
        } else {
            session.advance()
        }
    }
}

private struct ListenPickPhotoView: View {
    let word: String
    let correctPath: String
    let photos: [(String, String)]
    let distractors: [(String, String)]
    let feedback: Segment2PracticeFlow.Feedback?
    var onAnswer: (Bool) -> Void

    @State private var choices: [(String, String)]
    @State private var pickedPath: String?

    private let tile: CGFloat = 168

    init(
        word: String,
        correctPath: String,
        photos: [(String, String)],
        distractors: [(String, String)],
        feedback: Segment2PracticeFlow.Feedback?,
        onAnswer: @escaping (Bool) -> Void
    ) {
        self.word = word
        self.correctPath = correctPath
        self.photos = photos
        self.distractors = distractors
        self.feedback = feedback
        self.onAnswer = onAnswer
        _choices = State(initialValue: Self.makeOptions(
            correctPath: correctPath,
            word: word,
            photos: photos,
            distractors: distractors
        ))
    }

    private var prompt: String { "哪一张图是\(word)？" }

    var body: some View {
        HStack(alignment: .center, spacing: 56) {
            VStack(spacing: 18) {
                Button {
                    SpeechService.shared.speak(prompt, screen: .segment2)
                } label: {
                    Image(systemName: "waveform")
                        .font(.system(size: 64, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 300, height: 132)
                        .background(AppTheme.orange, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                        .padding(10)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 36, style: .continuous))
                }
                .buttonStyle(RaisedPressButtonStyle())
                .accessibilityLabel("再听一遍")

                if feedback == .correct {
                    Text(word)
                        .font(.system(size: 40, weight: .bold))
                        .foregroundStyle(.black)
                }
            }

            LazyVGrid(
                columns: [GridItem(.fixed(tile), spacing: 18), GridItem(.fixed(tile), spacing: 18)],
                spacing: 18
            ) {
                ForEach(choices, id: \.0) { path, _ in
                    Button {
                        guard feedback == nil else { return }
                        SpeechService.shared.stop()
                        pickedPath = path
                        onAnswer(path == correctPath)
                    } label: {
                        choiceFace(path: path)
                            .frame(width: tile - 16, height: tile - 16)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .padding(6)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .allowsHitTesting(feedback == nil)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func choiceFace(path: String) -> some View {
        if feedback == .correct, path == correctPath {
            markFace(systemName: "checkmark", color: .green)
        } else if feedback == .wrong, path == pickedPath {
            markFace(systemName: "xmark", color: .red)
        } else if let ui = PhotoStorage.load(relativePath: path) {
            Image(uiImage: ui)
                .resizable()
                .scaledToFill()
        } else {
            AppTheme.card
        }
    }

    private func markFace(systemName: String, color: Color) -> some View {
        ZStack {
            color
            Image(systemName: systemName)
                .font(.system(size: 72, weight: .bold))
                .foregroundStyle(.white)
        }
    }

    private static func makeOptions(
        correctPath: String,
        word: String,
        photos: [(String, String)],
        distractors: [(String, String)]
    ) -> [(String, String)] {
        var result = [(correctPath, word)]
        for item in photos.shuffled() where result.count < 4 {
            if !result.contains(where: { $0.0 == item.0 }) {
                result.append(item)
            }
        }
        for item in distractors.shuffled() where result.count < 4 {
            if !result.contains(where: { $0.0 == item.0 }) {
                result.append(item)
            }
        }
        return result.shuffled()
    }
}

private struct ThreePickCharView: View {
    let character: String
    let paths: [String]
    let words: [String]
    let feedback: Segment2PracticeFlow.Feedback?
    var onAnswer: (Bool) -> Void

    @State private var options: [String]
    @State private var picked: String?

    private let prompt = "这三张图同时包含了哪一个字？"

    init(
        character: String,
        paths: [String],
        words: [String],
        feedback: Segment2PracticeFlow.Feedback?,
        onAnswer: @escaping (Bool) -> Void
    ) {
        self.character = character
        self.paths = paths
        self.words = words
        self.feedback = feedback
        self.onAnswer = onAnswer
        _options = State(initialValue: Self.makeOptions(character: character))
    }

    var body: some View {
        GeometryReader { geo in
            let metrics = Self.metrics(for: geo.size)
            HStack(alignment: .center, spacing: metrics.groupGap) {
                HStack(alignment: .top, spacing: metrics.photoGap) {
                    ForEach(Array(paths.enumerated()), id: \.offset) { index, path in
                        let word = words.indices.contains(index) ? words[index] : ""
                        VStack(spacing: 12) {
                            photo(path, side: metrics.photo)
                            speakButton(word: word, width: metrics.speakerWidth)
                            if feedback == .correct {
                                Text(word)
                                    .font(.system(size: 24, weight: .bold))
                                    .foregroundStyle(.red)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                            }
                        }
                        .frame(width: metrics.photo)
                    }
                }

                LazyVGrid(
                    columns: [
                        GridItem(.fixed(metrics.char), spacing: metrics.charGap),
                        GridItem(.fixed(metrics.char), spacing: metrics.charGap),
                    ],
                    spacing: metrics.charGap
                ) {
                    ForEach(Array(options.enumerated()), id: \.offset) { _, char in
                        Button {
                            guard feedback == nil else { return }
                            SpeechService.shared.stop()
                            picked = char
                            onAnswer(char == character)
                        } label: {
                            charFace(char, side: metrics.char)
                        }
                        .buttonStyle(.plain)
                        .allowsHitTesting(feedback == nil)
                    }
                }
                .frame(width: metrics.char * 2 + metrics.charGap)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private struct Metrics {
        var photo: CGFloat
        var char: CGFloat
        var photoGap: CGFloat
        var groupGap: CGFloat
        var charGap: CGFloat
        var speakerWidth: CGFloat
    }

    /// 三张图加田字格按当前宽度排开，左右留出边，避免把返回按钮和最左一张图推出屏幕。
    private static func metrics(for size: CGSize) -> Metrics {
        let sideInset: CGFloat = 32
        let photoGap: CGFloat = 20
        let groupGap: CGFloat = 40
        let charGap: CGFloat = 16
        let usable = max(0, size.width - sideInset * 2)
        let fixed = photoGap * 2 + groupGap + charGap
        var photo = floor((usable - fixed) / 5)
        let maxPhotoByHeight = size.height - 12 - 56 - 40
        let maxCharByHeight = (size.height - charGap - 24) / 2
        photo = min(168, max(96, photo), max(96, maxPhotoByHeight))
        let char = min(photo, max(96, maxCharByHeight))
        return Metrics(
            photo: photo,
            char: char,
            photoGap: photoGap,
            groupGap: groupGap,
            charGap: charGap,
            speakerWidth: min(132, photo)
        )
    }

    private func photo(_ path: String, side: CGFloat) -> some View {
        Group {
            if let ui = PhotoStorage.load(relativePath: path) {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
            } else {
                AppTheme.card
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func speakButton(word: String, width: CGFloat) -> some View {
        Button {
            SpeechService.shared.speak(word, screen: .segment2)
        } label: {
            Image(systemName: "speaker.wave.2.fill")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: width, height: 56)
                .background(AppTheme.orange, in: Capsule())
        }
        .buttonStyle(RaisedPressButtonStyle())
        .accessibilityLabel("读音")
    }

    private func charFace(_ char: String, side: CGFloat) -> some View {
        let showCorrect = feedback == .correct && char == character
        let showWrong = feedback == .wrong && char == picked
        let mark = side * 0.44
        return ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(showCorrect ? Color.green : (showWrong ? Color.red : Color.white))
            if showCorrect {
                Image(systemName: "checkmark")
                    .font(.system(size: mark, weight: .bold))
                    .foregroundStyle(.white)
            } else if showWrong {
                Image(systemName: "xmark")
                    .font(.system(size: mark, weight: .bold))
                    .foregroundStyle(.white)
            } else {
                Text(char)
                    .font(.system(size: mark, weight: .bold))
                    .foregroundStyle(.black)
            }
        }
        .frame(width: side, height: side)
    }

    private static func makeOptions(character: String) -> [String] {
        var chars = [character]
        chars.append(contentsOf: KeywordCatalog.shared.randomDistractors(excluding: character, count: 3))
        return chars.shuffled()
    }
}

private struct ReadCharacterView: View {
    let character: String
    let feedback: Segment2PracticeFlow.Feedback?
    var onAnswer: (Bool) -> Void

    @State private var phase: Phase = .waiting
    @State private var listenGeneration = 0

    private enum Phase { case waiting, recording }

    /// 与页面 08、页面 03 拍照按钮一致。
    private let recordButtonSize: CGFloat = 132
    private let tile: CGFloat = 268
    private let prompt = "这个字读什么？"

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            characterColumn
            Spacer(minLength: 48)
            statusIcon
        }
        .padding(.leading, 80)
        .padding(.trailing, 64)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: PracticeReplay.viewInstanceID) { await prepareReadCharacter() }
        .onDisappear {
            listenGeneration += 1
            SpeechRecognitionService.shared.stopListening()
        }
    }

    private var characterColumn: some View {
        VStack(spacing: 16) {
            Text(character)
                .font(.system(size: tile * 0.68, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: tile, height: tile)
                .background(AppTheme.orange, in: RoundedRectangle(cornerRadius: 40, style: .continuous))
                .padding(12)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 52, style: .continuous))

            pronunciationHintButton
        }
    }

    private var pronunciationHintButton: some View {
        let locked = phase == .recording || feedback != nil
        return Button {
            SpeechService.shared.speak(character, screen: .segment2)
        } label: {
            Image(systemName: "speaker.wave.2.fill")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 132, height: 56)
                .background(locked ? Color.gray.opacity(0.4) : AppTheme.orange, in: Capsule())
        }
        .buttonStyle(RaisedPressButtonStyle())
        .disabled(locked)
        .accessibilityLabel("读音")
    }

    @ViewBuilder
    private var statusIcon: some View {
        if feedback == .correct {
            SnapZiCircleButton(systemName: "checkmark", size: recordButtonSize, color: .green) {}
                .disabled(true)
        } else if feedback == .wrong {
            SnapZiCircleButton(systemName: "xmark", size: recordButtonSize, color: .red) {}
                .disabled(true)
        } else if phase == .recording {
            RecordingMicIndicator(size: recordButtonSize)
        } else {
            BreathingMicButton(size: recordButtonSize) {
                startRecording()
            }
        }
    }

    private func prepareReadCharacter() async {
        listenGeneration += 1
        SpeechRecognitionService.shared.stopListening()
        phase = .waiting
        _ = await SpeechRecognitionService.shared.requestAuthorization()
    }

    private func startRecording() {
        guard phase == .waiting, feedback == nil else { return }
        SpeechService.shared.stop()
        phase = .recording
        let generation = listenGeneration + 1
        listenGeneration = generation
        Task {
            await FeedbackSound.shared.playListenOpen()
            guard generation == listenGeneration, phase == .recording, feedback == nil else { return }
            let authorized = await SpeechRecognitionService.shared.requestAuthorization()
            guard generation == listenGeneration, phase == .recording, feedback == nil else { return }
            guard authorized else {
                phase = .waiting
                return
            }
            await listen(generation: generation)
            try? await Task.sleep(for: .seconds(15))
            guard generation == listenGeneration, phase == .recording, feedback == nil else { return }
            finish(success: false)
        }
    }

    private func listen(generation: Int) async {
        guard generation == listenGeneration, phase == .recording, feedback == nil else { return }
        try? await SpeechRecognitionService.shared.startListening { partial in
            Task { @MainActor in
                guard generation == listenGeneration, phase == .recording, feedback == nil else { return }
                if PronunciationMatch.accepts(character: character, recognition: partial) {
                    finish(success: true)
                }
            }
        } onFinish: { final in
            Task { @MainActor in
                guard generation == listenGeneration, phase == .recording, feedback == nil else { return }
                if PronunciationMatch.accepts(character: character, recognition: final) {
                    finish(success: true)
                    return
                }
                try? await Task.sleep(for: .milliseconds(300))
                await listen(generation: generation)
            }
        }
    }

    private func finish(success: Bool) {
        guard phase == .recording, feedback == nil else { return }
        listenGeneration += 1
        let ok = success
        onAnswer(ok)
        if ok {
            FeedbackSound.shared.playCorrectAfterRecording()
        } else {
            FeedbackSound.shared.playWrongAfterRecording()
        }
    }
}
