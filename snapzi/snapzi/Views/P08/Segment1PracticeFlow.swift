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

    enum Phase { case waiting, recording, correct, wrong }

    init(path: Binding<NavigationPath>, character: String, photos: [CapturedWordPhoto]) {
        _path = path
        self.character = character
        _session = State(initialValue: PracticeRouter.segment1Session(character: character, photos: photos))
    }

    /// 与页面 03 拍照按钮一致。
    private let recordButtonSize: CGFloat = 132
    /// 原 220，放大 30%。
    private let photoSide: CGFloat = 286

    var body: some View {
        let item = session.current
        ZStack {
            AppTheme.sky.ignoresSafeArea()
            if let item {
                VStack(spacing: 0) {
                    HStack {
                        if phase == .waiting || phase == .recording {
                            SnapZiCircleButton(systemName: "arrow.left", size: 72, accessibilityTitle: "返回") {
                                PracticeReplay.cancel()
                                SpeechService.shared.stop()
                                path.removeLast()
                            }
                        }
                        Spacer()
                        if phase == .correct || phase == .wrong {
                            SnapZiCircleButton(systemName: "arrow.right", size: 72, accessibilityTitle: "下一题", playsTap: false) {
                                goNext(afterSuccess: phase == .correct)
                            }
                        }
                    }
                    .padding(.horizontal, 24)

                    Spacer(minLength: 0)

                    HStack(alignment: .top, spacing: 28) {
                        VStack(spacing: 16) {
                            if let ui = PhotoStorage.load(relativePath: item.path) {
                                Image(uiImage: ui)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: photoSide, height: photoSide)
                                    .clipShape(RoundedRectangle(cornerRadius: 21))
                            }
                            speakButton(word: item.word)
                        }

                        WordCharBoxes(word: item.word, matched: matched, success: phase == .correct)
                            .padding(.top, (photoSide - 80) / 2)

                        Spacer(minLength: 0)

                        statusIcon
                            .padding(.top, (photoSide - recordButtonSize) / 2)
                    }
                    .padding(.leading, 40)
                    .padding(.trailing, 36)

                    Spacer(minLength: 0)
                }
            }
        }
        .navigationBarHidden(true)
        .task(id: PracticeReplay.viewInstanceID) { beginQuestion() }
        .onDisappear {
            invalidateListening()
            SpeechRecognitionService.shared.stopListening()
        }
    }

    private func speakButton(word: String) -> some View {
        let locked = phase == .recording
        return Button {
            SpeechService.shared.speak(word, screen: .segment1)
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
        switch phase {
        case .waiting:
            BreathingMicButton(size: recordButtonSize) {
                guard let word = session.current?.word else { return }
                startRecording(word: word)
            }
        case .recording:
            RecordingMicIndicator(size: recordButtonSize)
        case .correct:
            SnapZiCircleButton(systemName: "checkmark", size: recordButtonSize, color: .green) {}
                .disabled(true)
        case .wrong:
            SnapZiCircleButton(systemName: "xmark", size: recordButtonSize, color: .red) {}
                .disabled(true)
        }
    }

    private func beginQuestion() {
        invalidateListening()
        SpeechRecognitionService.shared.stopListening()
        phase = .waiting
        matched = []
        guard session.current != nil else { return }
        SpeechService.shared.speak("这张图是什么？", screen: .segment1)
        Task { _ = await SpeechRecognitionService.shared.requestAuthorization() }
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
            try? await Task.sleep(for: .seconds(15))
            guard generation == listenGeneration, phase == .recording else { return }
            finishQuestion(success: false)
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
                if matched.count == word.count { return }
                try? await Task.sleep(for: .milliseconds(300))
                await listen(word: word, generation: generation)
            }
        }
    }

    private func applyMatch(_ recognition: String, word: String) {
        guard !recognition.isEmpty else { return }
        let next = SpeechRecognitionService.matchedCharacterIndices(in: word, recognition: recognition)
        let gained = next.subtracting(matched)
        matched = next
        if matched.count == word.count {
            finishQuestion(success: true)
            return
        }
        if !gained.isEmpty {
            FeedbackSound.shared.playGlyphMatch()
        }
    }

    private func finishQuestion(success: Bool) {
        guard phase == .recording else { return }
        phase = success ? .correct : .wrong
        invalidateListening()
        if success {
            FeedbackSound.shared.playCorrectAfterRecording()
        } else {
            FeedbackSound.shared.playWrongAfterRecording()
        }
    }

    @discardableResult
    private func invalidateListening() -> Int {
        listenGeneration += 1
        return listenGeneration
    }

    private func goNext(afterSuccess: Bool) {
        let opensCelebration = afterSuccess && session.isLast
        if !opensCelebration {
            FeedbackSound.shared.playTap()
        }
        guard afterSuccess else {
            beginQuestion()
            return
        }
        if session.isLast {
            let record = CharacterProgressStore.record(for: character, in: modelContext)
            record.segment1Complete = true
            record.mastery = .recognizing
            try? modelContext.save()
            path.append(SnapZiRoute.segmentCelebration(character, 1))
        } else {
            session.advance()
            beginQuestion()
        }
    }
}

/// 等待点按时，整颗麦克风按钮缓慢放大缩小。
struct BreathingMicButton: View {
    var size: CGFloat
    var action: () -> Void
    @State private var expanded = false

    var body: some View {
        SnapZiCircleButton(
            systemName: "mic.fill",
            size: size,
            color: AppTheme.orange,
            raised: true,
            iconScale: 0.44,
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

/// 收音中：橙色不变，中间换成一段来回抖动的音波。
struct RecordingMicIndicator: View {
    var size: CGFloat
    @State private var jittering = false

    var body: some View {
        ZStack {
            Circle()
                .fill(AppTheme.orange)
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.28), radius: 7, x: 0, y: 6)
            Image(systemName: "waveform")
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(.white)
                .symbolEffect(.variableColor.iterative.reversing, options: .repeating)
                .offset(x: jittering ? 2 : -2)
        }
        .accessibilityLabel("正在收音")
        .onAppear {
            withAnimation(.easeInOut(duration: 0.16).repeatForever(autoreverses: true)) {
                jittering = true
            }
        }
    }
}

struct WordCharBoxes: View {
    let word: String
    let matched: Set<Int>
    var success: Bool = false

    var body: some View {
        HStack(spacing: 12) {
            ForEach(Array(word.enumerated()), id: \.offset) { index, char in
                Text(String(char))
                    .font(.system(size: 56, weight: .bold))
                    .frame(width: 80, height: 80)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(Color.black.opacity(0.08), lineWidth: 1)
                    )
                    .foregroundStyle(color(for: index))
            }
        }
    }

    private func color(for index: Int) -> Color {
        if success { return .green }
        return matched.contains(index) ? .green : .black
    }
}

struct Segment1PracticeFlowLoader: View {
    @Environment(\.modelContext) private var modelContext
    @Binding var path: NavigationPath
    let character: String

    var body: some View {
        let photos = CharacterProgressStore.photos(for: character, in: modelContext)
        Segment1PracticeFlow(path: $path, character: character, photos: photos)
    }
}
