import SwiftUI
import SwiftData

struct Segment2PracticeFlowLoader: View {
    @Environment(\.modelContext) private var modelContext
    @Binding var path: NavigationPath
    let character: String

    var body: some View {
        let photos = PracticeReplay.roundPhotos(
            for: character,
            in: CharacterProgressStore.photos(for: character, in: modelContext)
        )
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
    private let roundPaths: [String]

    enum Feedback { case correct, wrong, released }

    init(path: Binding<NavigationPath>, character: String, photos: [CapturedWordPhoto]) {
        _path = path
        self.character = character
        roundPaths = photos.map(\.relativePath)
        let restored = PracticeMemory.segment2Restore(for: character)
        let hear = restored == nil
            && (PracticeReplay.limitSpeakingThisRound || PracticeReplay.pronunciationReleasedThisRound)
        _session = State(initialValue: Segment2Session.build(
            character: character,
            photos: photos,
            hearInsteadOfRead: hear,
            restored: restored
        ))
    }

    /// 判定后只留右上角下一题。看字听读音没有闯关，返回一直留着。
    private var hidesBackAfterAnswer: Bool {
        if case .hearCharacter = session.current { return false }
        return session.current != nil
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if !hidesBackAfterAnswer || feedback == nil {
                    SnapZiCircleButton(systemName: "arrow.left", size: 72, accessibilityTitle: "返回") {
                        rememberPlace()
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
            guard session.current != nil else { return }
            rememberPlace()
            if case .hearCharacter = session.current {
                feedback = .released
                guard await SpeechService.shared.flushOutput() else { return }
                guard !Task.isCancelled, session.current != nil else { return }
                SpeechService.shared.speak(character, screen: .segment2)
                return
            }
            guard feedback == nil, session.current != nil else { return }
            guard await SpeechService.shared.flushOutput() else { return }
            guard !Task.isCancelled, feedback == nil, session.current != nil else { return }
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
        case .tapGlyph:
            SpeechService.shared.speak("点一点\(character)", screen: .segment2)
        case .rememberGlyph:
            break
        case .threePhotosPickChar:
            SpeechService.shared.speak("这三张图同时包含了哪一个字？", screen: .segment2)
        case .readCharacter:
            let line = session.readIsReturn ? "我们再读一次这个字" : "这个字读什么？"
            SpeechService.shared.speak(line, screen: .segment2)
        case .hearCharacter:
            SpeechService.shared.speak(character, screen: .segment2)
        }
    }

    private func rememberPlace() {
        PracticeMemory.saveSegment2(
            character: character,
            photoPaths: roundPaths,
            questions: session.questions,
            index: session.index
        )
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
        case let .tapGlyph(path, word):
            GlyphTapView(character: character, path: path, word: word) { success in
                feedback = success ? .correct : .released
            }
            .id("tap-\(session.index)-\(questionAttempt)")
        case let .rememberGlyph(path, word):
            RememberGlyphView(character: character, path: path, word: word) { success in
                feedback = success ? .correct : .wrong
            }
            .id("remember-\(session.index)-\(questionAttempt)")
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
                feedback = success ? .correct : .released
            }
            .id("read-\(session.index)-\(questionAttempt)")
        case .hearCharacter:
            HearCharacterView(character: character)
                .id("hear-\(session.index)-\(questionAttempt)")
        }
    }

    private func allPhotoPaths() -> [(String, String)] {
        PracticeReplay.roundPhotos(
            for: character,
            in: CharacterProgressStore.photos(for: character, in: modelContext)
        )
        .map { ($0.relativePath, $0.wordPhrase) }
    }

    private func distractorPhotoPaths() -> [(String, String)] {
        CharacterProgressStore.allPhotos(in: modelContext)
            .filter { $0.keywordCharacter != character }
            .map { ($0.relativePath, $0.wordPhrase) }
    }

    private func advance() {
        guard let feedback else { return }
        let question = session.current
        let answer: Segment2Session.Answer
        switch feedback {
        case .correct: answer = .correct
        case .released: answer = .released
        case .wrong: answer = .wrong
        }
        if case .readCharacter = question {
            if answer == .correct {
                PracticeMemory.setNeedsPractice(character, false)
            } else if answer == .released {
                PracticeMemory.setNeedsPractice(character, true)
                PracticeReplay.notePronunciationReleased()
            }
        }
        let move = session.take(answer)
        self.feedback = nil
        switch move {
        case .retry:
            questionAttempt += 1
            FeedbackSound.shared.playTap()
        case .next:
            questionAttempt += 1
            FeedbackSound.shared.playTap()
        case .done:
            PracticeMemory.clearBookmark(character)
            let record = CharacterProgressStore.record(for: character, in: modelContext)
            record.segment2Complete = true
            try? modelContext.save()
            path.append(SnapZiRoute.segmentCelebration(character, 2))
        }
    }
}

private struct HearCharacterView: View {
    let character: String

    private let tile: CGFloat = 268

    var body: some View {
        VStack(spacing: 16) {
            Text(character)
                .font(.system(size: tile * 0.68, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: tile, height: tile)
                .background(AppTheme.orange, in: RoundedRectangle(cornerRadius: 40, style: .continuous))
                .padding(12)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 52, style: .continuous))

            Button {
                SpeechService.shared.speak(character, screen: .segment2)
            } label: {
                Image(systemName: "speaker.wave.2.fill")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 132, height: 56)
                    .background(AppTheme.button, in: Capsule())
            }
            .buttonStyle(RaisedPressButtonStyle())
            .accessibilityLabel("读音")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
                        .background(AppTheme.button, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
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
        ZStack {
            if let ui = PhotoStorage.load(relativePath: path) {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
            } else {
                AppTheme.card
            }
            if feedback == .correct, path == correctPath {
                Color.green.opacity(0.45)
                Image(systemName: "checkmark")
                    .font(.system(size: 72, weight: .bold))
                    .foregroundStyle(.white)
            } else if feedback == .wrong, path == pickedPath {
                Color.red.opacity(0.45)
                Image(systemName: "xmark")
                    .font(.system(size: 72, weight: .bold))
                    .foregroundStyle(.white)
            } else if feedback == .wrong, path == correctPath {
                Color.green.opacity(0.45)
            }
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

private struct GlyphTapView: View {
    let character: String
    let path: String
    let word: String
    var onAnswer: (Bool) -> Void

    @State private var choices: [String]
    @State private var picked: String?
    @State private var revealCorrect = false

    init(character: String, path: String, word: String, onAnswer: @escaping (Bool) -> Void) {
        self.character = character
        self.path = path
        self.word = word
        self.onAnswer = onAnswer
        _choices = State(initialValue: GlyphChoices.make(character: character, word: word, count: 1))
    }

    var body: some View {
        HStack(spacing: 36) {
            PracticePhoto(path: path, side: 280)
            GlyphChoiceRow(
                choices: choices,
                character: character,
                picked: picked,
                revealCorrect: revealCorrect
            ) { text in
                guard picked == nil else { return }
                picked = text
                SpeechService.shared.stop()
                if text == character {
                    revealCorrect = true
                    FeedbackSound.shared.playCorrect()
                    onAnswer(true)
                } else {
                    FeedbackSound.shared.playWrong()
                    Task {
                        try? await Task.sleep(for: .milliseconds(900))
                        guard picked == text, !revealCorrect else { return }
                        revealCorrect = true
                        SpeechService.shared.speak(character, screen: .segment2)
                        onAnswer(false)
                    }
                }
            }
        }
        .padding(.horizontal, 40)
    }
}

private struct RememberGlyphView: View {
    let character: String
    let path: String
    let word: String
    var onAnswer: (Bool) -> Void

    private enum Stage { case memorize, drag, answered }

    @State private var stage: Stage = .memorize
    @State private var emphasized = false
    @State private var blink = false
    @State private var tiles: [String]
    @State private var offsets: [String: CGSize] = [:]
    @State private var blankFrames: [CGRect] = []
    @State private var placed: String?
    @State private var wrongMark = false
    @State private var revealCorrect = false
    @State private var corrected = false

    init(character: String, path: String, word: String, onAnswer: @escaping (Bool) -> Void) {
        self.character = character
        self.path = path
        self.word = word
        self.onAnswer = onAnswer
        _tiles = State(initialValue: GlyphChoices.make(character: character, word: word, count: 2))
    }

    var body: some View {
        VStack(spacing: 108) {
            HStack(alignment: .center, spacing: 40) {
                PracticePhoto(path: path, side: 200)
                wordRow
            }
            Group {
                if stage != .memorize {
                    tileRow
                } else {
                    Color.clear.frame(height: 132)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .coordinateSpace(name: "remember")
        .onPreferenceChange(RememberBlankKey.self) { blankFrames = $0 }
        .onAppear {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.62)) {
                emphasized = true
            }
        }
        .task {
            try? await Task.sleep(for: .milliseconds(400))
            guard stage == .memorize else { return }
            SpeechService.shared.speak("记住这个字", screen: .segment2)
        }
        .task {
            let started = Date()
            while !Task.isCancelled, stage == .memorize {
                withAnimation(.easeInOut(duration: 0.22)) { blink.toggle() }
                try? await Task.sleep(for: .milliseconds(280))
                if Date().timeIntervalSince(started) >= 2 { break }
            }
            openDrag()
        }
    }

    private var wordRow: some View {
        HStack(spacing: 8) {
            ForEach(Array(word.enumerated()), id: \.offset) { _, scalar in
                let text = String(scalar)
                wordCell(text)
            }
        }
    }

    @ViewBuilder
    private func wordCell(_ text: String) -> some View {
        let isTarget = text == character
        let showingBlank = isTarget && stage != .memorize
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(cellFill(showingBlank: showingBlank))
            if showingBlank {
                if let placed {
                    Text(placed)
                        .font(.system(size: 52, weight: .bold))
                        .foregroundStyle(corrected ? Color.white : Color.black)
                    if wrongMark {
                        Image(systemName: "xmark")
                            .font(.system(size: 42, weight: .bold))
                            .foregroundStyle(Color.red)
                    } else if revealCorrect {
                        Image(systemName: "checkmark")
                            .font(.system(size: 42, weight: .bold))
                            .foregroundStyle(Color.green)
                    }
                } else {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(AppTheme.orange, style: StrokeStyle(lineWidth: 3, dash: [6, 5]))
                        .padding(10)
                }
            } else {
                Text(text)
                    .font(.system(size: 56, weight: .bold))
                    .foregroundStyle(isTarget && stage == .memorize ? Color.red : Color.black)
                    .opacity(isTarget && stage == .memorize && blink ? 0.2 : 1)
            }
        }
        .frame(width: 100, height: 100)
        .scaleEffect(isTarget && stage == .memorize && emphasized ? 1.5 : 1)
        .zIndex(isTarget && stage == .memorize ? 3 : 0)
        .animation(.spring(response: 0.35, dampingFraction: 0.62), value: emphasized)
        .background {
            if showingBlank {
                GeometryReader { proxy in
                    Color.clear.preference(
                        key: RememberBlankKey.self,
                        value: [proxy.frame(in: .named("remember"))]
                    )
                }
            }
        }
    }

    private var tileRow: some View {
        HStack(spacing: 36) {
            ForEach(Array(tiles.enumerated()), id: \.offset) { index, text in
                let tileID = "\(index)-\(text)"
                Text(text)
                    .font(.system(size: 68, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 132, height: 132)
                    .background(.white, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .shadow(color: .black.opacity(0.12), radius: 6, y: 4)
                    .opacity(placed == nil ? 1 : 0)
                    .offset(offsets[tileID] ?? .zero)
                    .gesture(drag(tileID: tileID, text: text))
                    .zIndex(2)
            }
        }
    }

    private func drag(tileID: String, text: String) -> some Gesture {
        DragGesture(coordinateSpace: .named("remember"))
            .onChanged { value in
                guard stage == .drag else { return }
                offsets[tileID] = value.translation
            }
            .onEnded { value in
                guard stage == .drag else { return }
                if blankFrames.contains(where: { $0.contains(value.location) }) {
                    drop(text)
                } else {
                    withAnimation(.spring(duration: 0.28)) {
                        offsets[tileID] = .zero
                    }
                }
            }
    }

    private func openDrag() {
        guard stage == .memorize else { return }
        stage = .drag
        SpeechService.shared.speak("把正确的字拖到原来的位置", screen: .segment2)
    }

    private func cellFill(showingBlank: Bool) -> Color {
        if showingBlank && corrected { return .green }
        if showingBlank && placed == nil { return Color.white.opacity(0.45) }
        return .white
    }

    private func drop(_ text: String) {
        guard stage == .drag else { return }
        placed = text
        stage = .answered
        if text == character {
            revealCorrect = true
            FeedbackSound.shared.playCorrect()
            onAnswer(true)
            Task {
                try? await Task.sleep(for: .milliseconds(350))
                SpeechService.shared.speak(word, screen: .segment2)
            }
        } else {
            wrongMark = true
            FeedbackSound.shared.playWrong()
            Task {
                try? await Task.sleep(for: .milliseconds(900))
                guard wrongMark, !corrected else { return }
                wrongMark = false
                placed = character
                corrected = true
                SpeechService.shared.speak(word, screen: .segment2)
                onAnswer(false)
            }
        }
    }
}

private struct RememberBlankKey: PreferenceKey {
    static var defaultValue: [CGRect] = []

    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) {
        value.append(contentsOf: nextValue())
    }
}

private enum GlyphChoices {
    static func make(character: String, word: String, count: Int) -> [String] {
        var banned = Set(word.map { String($0) })
        banned.insert(character)
        let others = KeywordCatalog.shared.distractors(excluding: banned, count: count)
        return ([character] + others).shuffled()
    }
}

private struct PracticePhoto: View {
    let path: String
    let side: CGFloat

    var body: some View {
        Group {
            if let ui = PhotoStorage.load(relativePath: path) {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
                    .frame(width: side, height: side)
                    .clipShape(RoundedRectangle(cornerRadius: 21))
            }
        }
    }
}

private struct GlyphChoiceRow: View {
    let choices: [String]
    let character: String
    let picked: String?
    let revealCorrect: Bool
    var onPick: (String) -> Void

    var body: some View {
        HStack(spacing: 22) {
            ForEach(choices, id: \.self) { text in
                let showCorrect = revealCorrect && text == character
                let showWrong = picked == text && text != character
                Button {
                    onPick(text)
                } label: {
                    ZStack {
                        Text(text)
                            .font(.system(size: 72, weight: .bold))
                            .foregroundStyle(showCorrect ? Color.white : Color.black)
                        if showWrong {
                            Image(systemName: "xmark")
                                .font(.system(size: 78, weight: .bold))
                                .foregroundStyle(Color.red)
                        }
                    }
                    .frame(width: 150, height: 150)
                    .background(
                        showCorrect ? Color.green : Color.white,
                        in: RoundedRectangle(cornerRadius: 28, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
                .disabled(picked != nil)
            }
        }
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
                .background(AppTheme.button, in: Capsule())
        }
        .buttonStyle(RaisedPressButtonStyle())
        .accessibilityLabel("读音")
    }

    private func charFace(_ char: String, side: CGFloat) -> some View {
        let showCorrect = feedback == .correct && char == character
        let showCorrectHint = feedback == .wrong && char == character
        let showWrong = feedback == .wrong && char == picked
        let mark = side * 0.44
        return ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(showCorrect || showCorrectHint ? Color.green : (showWrong ? Color.red : Color.white))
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
                    .foregroundStyle(showCorrectHint ? Color.white : Color.black)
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
    @State private var speakAttempts = 0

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
                .background(locked ? Color.gray.opacity(0.4) : AppTheme.button, in: Capsule())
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
        } else if feedback == .released {
            Color.clear.frame(width: recordButtonSize, height: recordButtonSize)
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
        speakAttempts = 0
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
            try? await Task.sleep(for: .seconds(8))
            guard generation == listenGeneration, phase == .recording, feedback == nil else { return }
            noteSpeakingMiss()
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
                if final.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    try? await Task.sleep(for: .milliseconds(300))
                    await listen(generation: generation)
                    return
                }
                noteSpeakingMiss()
            }
        }
    }

    /// 一次没对上先回到麦克风。两次都没对上才播正确读音，不打红叉。
    private func noteSpeakingMiss() {
        guard phase == .recording, feedback == nil else { return }
        listenGeneration += 1
        SpeechRecognitionService.shared.stopListening()
        speakAttempts += 1
        if speakAttempts >= 2 {
            releaseSpeaking()
        } else {
            phase = .waiting
        }
    }

    private func finish(success: Bool) {
        guard phase == .recording, feedback == nil else { return }
        listenGeneration += 1
        SpeechRecognitionService.shared.stopListening()
        if success {
            onAnswer(true)
            FeedbackSound.shared.playCorrectAfterRecording()
            return
        }
        releaseSpeaking()
    }

    private func releaseSpeaking() {
        onAnswer(false)
        Task {
            await SpeechRecognitionService.shared.drainRecordingForFeedback()
            SpeechService.shared.speak(character, screen: .segment2)
        }
    }
}
