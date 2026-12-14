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
    /// 开口题正在收音，或拖字题已经可以拖。这两种才有单独的答题阶段。
    @State private var answering = false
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

    private var isHearOnly: Bool {
        if case .hearCharacter = session.current { return true }
        return false
    }

    /// 点选题和看字听读音只有出题。开口题收音中、拖字题开拖之后，返回收起。判完只留下一题。
    private var showsBack: Bool {
        if isHearOnly { return true }
        if feedback != nil { return false }
        if answering { return false }
        return session.current != nil
    }

    private var showsNext: Bool {
        if isHearOnly { return true }
        return feedback != nil
    }

    var body: some View {
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            VStack(spacing: 0) {
                if let question = session.current {
                    questionView(question)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(AppTheme.sky.ignoresSafeArea())
            .overlay(alignment: .topLeading) {
                if showsBack {
                    PracticeCornerButton.back(scale: scale) { leaveToHub() }
                }
            }
            .overlay(alignment: .topTrailing) {
                if showsNext {
                    PracticeCornerButton.next(scale: scale) { advance() }
                }
            }
        }
        .ignoresSafeArea()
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
        case .tapGlyph, .rememberGlyph:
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

    private func leaveToHub() {
        rememberPlace()
        PracticeReplay.cancel()
        SpeechService.shared.stop()
        SpeechRecognitionService.shared.stopListening()
        PracticeReplay.returnToHub(path: &path)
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
        case .tapGlyph:
            EmptyView()
        case let .rememberGlyph(path, word):
            RememberGlyphView(character: character, path: path, word: word, onAnswering: { answering = $0 }) { success in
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
            ReadCharacterView(character: character, feedback: feedback, onAnswering: { answering = $0 }) { success in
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
        answering = false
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

    var body: some View {
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            VStack(spacing: 16 * scale) {
                Text(character)
                    .font(.system(size: 220 * scale, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 388 * scale, height: 388 * scale)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 60 * scale, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 60 * scale, style: .continuous)
                            .strokeBorder(AppTheme.hanzi, lineWidth: 12 * scale)
                    }
                Button {
                    SpeechService.shared.speak(character, screen: .segment2)
                } label: {
                    Image("IconVoice")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 48 * scale, height: 40 * scale)
                        .frame(width: 173 * scale, height: 73 * scale)
                        .background(AppTheme.button, in: Capsule())
                }
                .buttonStyle(RaisedPressButtonStyle())
                .accessibilityLabel("读音")
            }
            .frame(width: 388 * scale)
            .padding(.leading, 222 * scale)
            .padding(.top, 146 * scale)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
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
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            HStack(alignment: .center, spacing: 161 * scale) {
                listenButton(scale: scale)
                VStack(spacing: 40 * scale) {
                    HStack(spacing: 40 * scale) {
                        photoButton(index: 0, scale: scale)
                        photoButton(index: 1, scale: scale)
                    }
                    HStack(spacing: 40 * scale) {
                        photoButton(index: 2, scale: scale)
                        photoButton(index: 3, scale: scale)
                    }
                }
            }
            .padding(.leading, 116 * scale)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .leading)
        }
    }

    private func listenButton(scale: CGFloat) -> some View {
        Button {
            SpeechService.shared.speak(prompt, screen: .segment2)
        } label: {
            Image("IconSound")
                .resizable()
                .scaledToFit()
                .frame(width: 210 * scale, height: 210 * scale)
                .frame(width: 429 * scale, height: 190 * scale)
                .background(
                    AppTheme.button,
                    in: RoundedRectangle(cornerRadius: 48 * scale, style: .continuous)
                )
        }
        .buttonStyle(RaisedPressButtonStyle())
        .accessibilityLabel("再听一遍")
    }

    @ViewBuilder
    private func photoButton(index: Int, scale: CGFloat) -> some View {
        if choices.indices.contains(index) {
            let path = choices[index].0
            Button {
                guard feedback == nil else { return }
                SpeechService.shared.stop()
                pickedPath = path
                onAnswer(path == correctPath)
            } label: {
                choiceFace(path: path, scale: scale)
            }
            .buttonStyle(.plain)
            .allowsHitTesting(feedback == nil)
        }
    }

    private func choiceFace(path: String, scale: CGFloat) -> some View {
        let showCorrect = feedback == .correct && path == correctPath
        let showWrong = feedback == .wrong && path == pickedPath && path != correctPath
        let showCorrectPlain = feedback == .wrong && path == correctPath
        let side = 206 * scale
        return ZStack {
            if let ui = PhotoStorage.load(relativePath: path) {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
            } else {
                AppTheme.card
            }
            if showCorrect || showCorrectPlain {
                Self.markGreen.opacity(0.72)
                if showCorrect {
                    Image(systemName: "checkmark")
                        .font(.system(size: 96 * scale, weight: .bold))
                        .foregroundStyle(.white)
                }
            } else if showWrong {
                Self.markRed.opacity(0.72)
                Image(systemName: "xmark")
                    .font(.system(size: 96 * scale, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 28 * scale, style: .continuous))
    }

    private static let markGreen = Color(red: 114.0 / 255, green: 185.0 / 255, blue: 99.0 / 255)
    private static let markRed = Color(red: 208.0 / 255, green: 77.0 / 255, blue: 61.0 / 255)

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

private struct RememberGlyphView: View {
    let character: String
    let path: String
    let word: String
    var onAnswering: (Bool) -> Void
    var onAnswer: (Bool) -> Void

    private enum Stage { case memorize, drag, answered }

    @State private var stage: Stage = .memorize
    @State private var blink = false
    @State private var tiles: [String]
    @State private var offsets: [String: CGSize] = [:]
    @State private var blankFrames: [CGRect] = []
    @State private var placed: String?
    @State private var wrongMark = false
    @State private var revealCorrect = false
    @State private var corrected = false

    init(
        character: String,
        path: String,
        word: String,
        onAnswering: @escaping (Bool) -> Void = { _ in },
        onAnswer: @escaping (Bool) -> Void
    ) {
        self.character = character
        self.path = path
        self.word = word
        self.onAnswering = onAnswering
        self.onAnswer = onAnswer
        _tiles = State(initialValue: GlyphChoices.make(character: character, word: word, count: 2))
    }

    var body: some View {
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            VStack(spacing: 48 * scale) {
                HStack(alignment: .center, spacing: 40 * scale) {
                    VStack(spacing: 12 * scale) {
                        PracticePhoto(path: path, side: 256 * scale, corner: 28 * scale)
                        speakWord(scale: scale)
                    }
                    .frame(width: 256 * scale)
                    wordRow(scale: scale)
                }
                if stage != .memorize {
                    tileRow(scale: scale)
                } else {
                    Color.clear.frame(height: 160 * scale)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .coordinateSpace(name: "remember")
        .onPreferenceChange(RememberBlankKey.self) { blankFrames = $0 }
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

    private func speakWord(scale: CGFloat) -> some View {
        Button {
            SpeechService.shared.speak(word, screen: .segment2)
        } label: {
            Image("IconVoice")
                .resizable()
                .scaledToFit()
                .frame(width: 48 * scale, height: 40 * scale)
                .frame(width: 173 * scale, height: 73 * scale)
                .background(AppTheme.button, in: Capsule())
        }
        .buttonStyle(RaisedPressButtonStyle())
        .accessibilityLabel("读音")
    }

    private func wordRow(scale: CGFloat) -> some View {
        HStack(alignment: .center, spacing: 12 * scale) {
            ForEach(Array(word.enumerated()), id: \.offset) { _, scalar in
                wordCell(String(scalar), scale: scale)
            }
        }
    }

    @ViewBuilder
    private func wordCell(_ text: String, scale: CGFloat) -> some View {
        let isTarget = text == character
        let showingBlank = isTarget && stage != .memorize
        if isTarget {
            glyphTile(text: placed ?? text, scale: scale, face: blankFace)
                .overlay {
                    if stage == .memorize {
                        Text(text)
                            .font(.system(size: 64 * scale, weight: .bold))
                            .foregroundStyle(Self.markRed)
                            .opacity(blink ? 0.25 : 1)
                    }
                }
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
        } else {
            Text(text)
                .font(.system(size: 64 * scale, weight: .bold))
                .foregroundStyle(.black)
                .frame(height: 160 * scale)
        }
    }

    private var blankFace: BlankFace {
        if revealCorrect { return .correct }
        if wrongMark { return .wrong }
        if corrected { return .settled }
        if stage == .memorize { return .prompt }
        return .empty
    }

    private func tileRow(scale: CGFloat) -> some View {
        HStack(spacing: 26 * scale) {
            ForEach(Array(tiles.enumerated()), id: \.offset) { index, text in
                let tileID = "\(index)-\(text)"
                glyphTile(text: text, scale: scale, face: .choice)
                    .opacity(placed == nil ? 1 : 0)
                    .offset(offsets[tileID] ?? .zero)
                    .gesture(drag(tileID: tileID, text: text))
                    .zIndex(2)
            }
        }
    }

    private enum BlankFace { case prompt, empty, choice, correct, wrong, settled }

    private func glyphTile(text: String, scale: CGFloat, face: BlankFace) -> some View {
        let showMark = face == .correct || face == .wrong
        let fill: Color = switch face {
        case .correct: Self.markGreen
        case .wrong: Self.markRed
        default: .white
        }
        return ZStack {
            if face == .correct {
                Image(systemName: "checkmark")
                    .font(.system(size: 72 * scale, weight: .bold))
                    .foregroundStyle(.white)
            } else if face == .wrong {
                Image(systemName: "xmark")
                    .font(.system(size: 72 * scale, weight: .bold))
                    .foregroundStyle(.white)
            } else if face != .prompt {
                Text(face == .empty ? "" : text)
                    .font(.system(size: 64 * scale, weight: .bold))
                    .foregroundStyle(.black)
            }
        }
        .frame(width: 160 * scale, height: 160 * scale)
        .background(fill, in: RoundedRectangle(cornerRadius: 28 * scale, style: .continuous))
        .overlay {
            if !showMark {
                RoundedRectangle(cornerRadius: 28 * scale, style: .continuous)
                    .strokeBorder(AppTheme.hanzi, lineWidth: 4 * scale)
            }
            if face == .empty {
                RoundedRectangle(cornerRadius: 20 * scale, style: .continuous)
                    .strokeBorder(
                        Self.markRed,
                        style: StrokeStyle(lineWidth: 2 * scale, dash: [6 * scale, 5 * scale])
                    )
                    .padding(14 * scale)
            }
        }
    }

    private static let markGreen = Color(red: 114.0 / 255, green: 185.0 / 255, blue: 99.0 / 255)
    private static let markRed = Color(red: 208.0 / 255, green: 77.0 / 255, blue: 61.0 / 255)

    private func drag(tileID: String, text: String) -> some Gesture {
        DragGesture(coordinateSpace: .named("remember"))
            .onChanged { value in
                guard stage == .drag else { return }
                if (offsets[tileID] ?? .zero) == .zero {
                    onAnswering(true)
                }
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
    var corner: CGFloat = 21

    var body: some View {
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
}

private struct ThreePickCharView: View {
    let character: String
    let paths: [String]
    let words: [String]
    let feedback: Segment2PracticeFlow.Feedback?
    var onAnswer: (Bool) -> Void

    @State private var options: [String]
    @State private var picked: String?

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
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            HStack(alignment: .center, spacing: 100 * scale) {
                HStack(alignment: .top, spacing: 28 * scale) {
                    ForEach(Array(paths.enumerated()), id: \.offset) { index, path in
                        let word = words.indices.contains(index) ? words[index] : ""
                        VStack(spacing: 12 * scale) {
                            photo(path, scale: scale)
                            speakButton(word: word, scale: scale)
                        }
                        .frame(width: 173 * scale)
                    }
                }

                VStack(spacing: 26 * scale) {
                    HStack(spacing: 26 * scale) {
                        glyphButton(options.indices.contains(0) ? options[0] : "", scale: scale)
                        glyphButton(options.indices.contains(1) ? options[1] : "", scale: scale)
                    }
                    HStack(spacing: 26 * scale) {
                        glyphButton(options.indices.contains(2) ? options[2] : "", scale: scale)
                        glyphButton(options.indices.contains(3) ? options[3] : "", scale: scale)
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private func glyphButton(_ text: String, scale: CGFloat) -> some View {
        Button {
            guard feedback == nil, !text.isEmpty else { return }
            SpeechService.shared.stop()
            picked = text
            onAnswer(text == character)
        } label: {
            charFace(text, scale: scale)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(feedback == nil)
    }

    private func photo(_ path: String, scale: CGFloat) -> some View {
        let side = 160 * scale
        return Group {
            if let ui = PhotoStorage.load(relativePath: path) {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
            } else {
                AppTheme.card
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 20 * scale, style: .continuous))
    }

    private func speakButton(word: String, scale: CGFloat) -> some View {
        Button {
            SpeechService.shared.speak(word, screen: .segment2)
        } label: {
            Image("IconVoice")
                .resizable()
                .scaledToFit()
                .frame(width: 48 * scale, height: 40 * scale)
                .frame(width: 173 * scale, height: 73 * scale)
                .background(AppTheme.button, in: Capsule())
        }
        .buttonStyle(RaisedPressButtonStyle())
        .accessibilityLabel("读音")
    }

    private func charFace(_ char: String, scale: CGFloat) -> some View {
        let showCorrect = feedback == .correct && char == character
        let showWrong = feedback == .wrong && char == picked && char != character
        let showCorrectPlain = feedback == .wrong && char == character
        let outlined = !showCorrect && !showCorrectPlain && !showWrong
        let fill = showCorrect || showCorrectPlain
            ? Self.markGreen
            : (showWrong ? Self.markRed : Color.white)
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
                Text(char)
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

    private static let markGreen = Color(red: 114.0 / 255, green: 185.0 / 255, blue: 99.0 / 255)
    private static let markRed = Color(red: 208.0 / 255, green: 77.0 / 255, blue: 61.0 / 255)

    private static func makeOptions(character: String) -> [String] {
        var chars = [character]
        chars.append(contentsOf: KeywordCatalog.shared.randomDistractors(excluding: character, count: 3))
        return chars.shuffled()
    }
}

private struct ReadCharacterView: View {
    let character: String
    let feedback: Segment2PracticeFlow.Feedback?
    var onAnswering: (Bool) -> Void
    var onAnswer: (Bool) -> Void

    @State private var phase: Phase = .waiting
    @State private var listenGeneration = 0
    @State private var speakAttempts = 0

    private enum Phase { case waiting, recording }

    private let prompt = "这个字读什么？"

    var body: some View {
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            characterColumn(scale: scale)
                .padding(.leading, 222 * scale)
                .padding(.top, 146 * scale)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                .overlay(alignment: .topTrailing) {
                    statusIcon(scale: scale)
                        .padding(.top, 290 * scale)
                        .padding(.trailing, 86 * scale)
                }
        }
        .task(id: PracticeReplay.viewInstanceID) { await prepareReadCharacter() }
        .onDisappear {
            listenGeneration += 1
            SpeechRecognitionService.shared.stopListening()
        }
    }

    private func characterColumn(scale: CGFloat) -> some View {
        VStack(spacing: 16 * scale) {
            Text(character)
                .font(.system(size: 220 * scale, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 388 * scale, height: 388 * scale)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 60 * scale, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 60 * scale, style: .continuous)
                        .strokeBorder(AppTheme.hanzi, lineWidth: 12 * scale)
                }
            pronunciationHintButton(scale: scale)
        }
        .frame(width: 388 * scale)
    }

    private func pronunciationHintButton(scale: CGFloat) -> some View {
        let locked = phase == .recording || feedback != nil
        return Button {
            SpeechService.shared.speak(character, screen: .segment2)
        } label: {
            Image("IconVoice")
                .resizable()
                .scaledToFit()
                .frame(width: 48 * scale, height: 40 * scale)
                .frame(width: 173 * scale, height: 73 * scale)
                .background(locked ? Color.gray.opacity(0.4) : AppTheme.button, in: Capsule())
        }
        .buttonStyle(RaisedPressButtonStyle())
        .disabled(locked)
        .accessibilityLabel("读音")
    }

    @ViewBuilder
    private func statusIcon(scale: CGFloat) -> some View {
        let side = 176 * scale
        if feedback == .correct {
            SnapZiCircleButton(systemName: "checkmark", size: side, color: Self.markGreen, playsTap: false) {}
                .allowsHitTesting(false)
        } else if feedback == .released || feedback == .wrong {
            Color.clear.frame(width: side, height: side)
        } else if phase == .recording {
            RecordingMicIndicator(size: side)
        } else {
            BreathingMicButton(size: side) {
                startRecording()
            }
        }
    }

    private static let markGreen = Color(red: 114.0 / 255, green: 185.0 / 255, blue: 99.0 / 255)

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
        onAnswering(true)
        let generation = listenGeneration + 1
        listenGeneration = generation
        Task {
            await FeedbackSound.shared.playListenOpen()
            guard generation == listenGeneration, phase == .recording, feedback == nil else { return }
            let authorized = await SpeechRecognitionService.shared.requestAuthorization()
            guard generation == listenGeneration, phase == .recording, feedback == nil else { return }
            guard authorized else {
                phase = .waiting
                onAnswering(false)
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
                // 单独一个字经常先被认成别的同音字。8 秒还没到就继续听，不把这一次收掉。
                try? await Task.sleep(for: .milliseconds(300))
                await listen(generation: generation)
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
            onAnswering(false)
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
