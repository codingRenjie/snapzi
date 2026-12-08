import SwiftUI
import SwiftData

struct ReviewLaunchButton: View {
    @Environment(\.modelContext) private var modelContext
    @Binding var path: NavigationPath
    var title: String = "复习"
    var systemName: String = "arrow.counterclockwise"
    var pill: Bool = false
    var assetName: String? = nil
    var color: Color = AppTheme.button
    var pillWidth: CGFloat? = nil
    var pillHeight: CGFloat = 68
    var pillIcon: CGFloat = 36
    var pillFont: CGFloat? = nil

    @State private var showLearnFirst = false

    var body: some View {
        Group {
            if pill, let assetName {
                SnapZiPillButton(
                    title: title,
                    assetName: assetName,
                    color: color,
                    width: pillWidth,
                    height: pillHeight,
                    iconSide: pillIcon,
                    fontSize: pillFont
                ) {
                    launchReview()
                }
            } else {
                SnapZiWideButton(title: title, systemName: systemName, color: color) {
                    launchReview()
                }
            }
        }
        .alert("先学新字再复习", isPresented: $showLearnFirst) {
            Button("好", role: .cancel) {
                FeedbackSound.shared.playTap()
            }
        }
    }

    private func launchReview() {
        if let route = ReviewEntry.route(in: modelContext) {
            path.append(route)
        } else {
            showLearnFirst = true
        }
    }
}

struct ReviewOfferView: View {
    @Environment(\.modelContext) private var modelContext
    @Binding var path: NavigationPath

    var body: some View {
        ZStack {
            AppTheme.sky.ignoresSafeArea()
            VStack(spacing: 28) {
                Text("有字可以复习，大约 5 分钟")
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                SnapZiWideButton(title: "开始复习", systemName: "arrow.counterclockwise") {
                    startReview()
                }
                SnapZiWideButton(title: "今天先到这", systemName: "checkmark") {
                    leave()
                }
            }
            .padding(32)
        }
        .navigationBarHidden(true)
    }

    private func startReview() {
        ReviewSchedule.prepare(in: modelContext)
        guard !ReviewSchedule.dueRecords(in: modelContext).isEmpty else {
            leave()
            return
        }
        path.removeLast()
        path.append(SnapZiRoute.reviewSession(false))
    }

    private func leave() {
        if !path.isEmpty { path.removeLast() }
    }
}

struct ReviewNotYetView: View {
    @Binding var path: NavigationPath
    let earliest: Date

    var body: some View {
        ZStack {
            AppTheme.sky.ignoresSafeArea()
            VStack(spacing: 20) {
                Text("这些字还没到复习日")
                    .font(.largeTitle.bold())
                Text("最早要到\(ReviewCalendar.dayLabel(earliest))")
                    .font(.title2)
                SnapZiWideButton(title: "提前复习一个", systemName: "arrow.counterclockwise") {
                    path.removeLast()
                    path.append(SnapZiRoute.reviewSession(true))
                }
                .padding(.top, 8)
                SnapZiWideButton(title: "返回", systemName: "arrow.left") {
                    if !path.isEmpty { path.removeLast() }
                }
            }
            .padding(32)
        }
        .navigationBarHidden(true)
    }
}

struct ReviewSessionView: View {
    @Environment(\.modelContext) private var modelContext
    @Binding var path: NavigationPath
    let isEarly: Bool

    @State private var round: ReviewRound?
    @State private var questions: [ReviewQuestion] = []
    @State private var wrongs: [ReviewQuestion] = []
    @State private var index = 0
    @State private var isRetry = false
    @State private var retryMisses = 0
    @State private var locked = false
    @State private var feedback: Feedback?
    @State private var pickedID: String?
    @State private var advanceToken = 0
    @State private var phase: Phase = .asking
    @State private var didCommit = false
    @State private var parentLine = ""
    @State private var didLoad = false
    @State private var flashReadyQuestionID: Int?
    @State private var balloonReleaseQuestionID: Int?

    private let bridgeLine = "最后我们再做一遍刚刚做错的题"

    private enum Phase { case asking, bridge, result }
    private enum Feedback { case correct, wrong }

    var body: some View {
        ZStack {
            if phase == .result {
                resultPage
            } else if phase == .bridge {
                bridgePage
            } else if let question = currentQuestion {
                questionPage(question)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if showsBalloonSky {
                Image("BalloonSky")
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .clipped()
                    .ignoresSafeArea()
            } else {
                AppTheme.sky.ignoresSafeArea()
            }
        }
        .navigationBarHidden(true)
        .onAppear(perform: loadIfNeeded)
        .onDisappear {
            SpeechService.shared.stop(screen: .review)
            SpeechService.shared.stop(screen: .celebration)
        }
        .task(id: advanceToken) {
            let token = advanceToken
            guard token > 0, feedback != nil else { return }
            let pause: Duration = feedback == .wrong ? .milliseconds(1200) : .milliseconds(800)
            try? await Task.sleep(for: pause)
            guard !Task.isCancelled, advanceToken == token else { return }
            advance()
        }
        .task(id: phase) {
            guard phase == .bridge else { return }
            SpeechService.shared.speak(bridgeLine, screen: .review, onFinish: beginRetry)
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            beginRetry()
        }
    }

    private var showsBalloonSky: Bool {
        phase == .asking && currentQuestion?.style == .balloons
    }

    private var currentQuestion: ReviewQuestion? {
        guard questions.indices.contains(index) else { return nil }
        return questions[index]
    }

    private var canContinue: Bool {
        !isEarly && !ReviewSchedule.dueRecords(in: modelContext).isEmpty
    }

    private func loadIfNeeded() {
        guard !didLoad else { return }
        didLoad = true
        guard let round = ReviewQuestionBuilder.load(isEarly: isEarly, in: modelContext) else {
            if !path.isEmpty { path.removeLast() }
            return
        }
        self.round = round
        questions = round.questions
    }

    private func questionPage(_ question: ReviewQuestion) -> some View {
        VStack(spacing: 12) {
            HStack {
                SnapZiCircleButton(systemName: "arrow.left", size: 72, accessibilityTitle: "返回") {
                    SpeechService.shared.stop()
                    if !path.isEmpty { path.removeLast() }
                }
                Spacer()
                progressDots
            }
            HStack(alignment: .center, spacing: 48) {
                if question.style == .balloons {
                    BalloonBoard(
                        choices: question.choices,
                        failedID: feedback == .wrong ? pickedID : nil,
                        locked: locked,
                        released: balloonReleaseQuestionID == question.id,
                        onFinish: answer,
                        onEscape: missBalloon
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if question.style == .deliver {
                    DeliverBoard(
                        glyph: question.glyph ?? "",
                        choices: question.choices,
                        failedID: feedback == .wrong ? pickedID : nil,
                        succeededID: feedback == .correct ? pickedID : nil,
                        locked: locked,
                        onFinish: answer
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if question.style == .flash, flashReadyQuestionID != question.id {
                    flashPreview(question)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    promptSide(question, hidePhoto: question.style == .flash)
                        .frame(maxWidth: 340, maxHeight: .infinity)
                    choicesSide(question)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 18)
        .task(id: question.id) {
            locked = false
            balloonReleaseQuestionID = nil
            if question.style == .balloons {
                let questionID = question.id
                SpeechService.shared.speak(question.spoken, screen: .review, onFinish: {
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(1))
                        guard currentQuestion?.id == questionID, !locked else { return }
                        balloonReleaseQuestionID = questionID
                    }
                })
                return
            }
            SpeechService.shared.speak(question.spoken, screen: .review)
            guard question.style == .flash else { return }
            try? await Task.sleep(for: .milliseconds(1200))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.35)) {
                flashReadyQuestionID = question.id
            }
        }
    }

    private func flashPreview(_ question: ReviewQuestion) -> some View {
        VStack(spacing: 18) {
            if let path = question.imagePath, let image = PhotoStorage.load(relativePath: path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 360, height: 360)
                    .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 32).stroke(.white, lineWidth: 8))
            }
        }
    }

    private var progressDots: some View {
        HStack(spacing: 6) {
            ForEach(questions.indices, id: \.self) { dot in
                Circle()
                    .fill(dot <= index ? AppTheme.orange : Color.white.opacity(0.7))
                    .frame(width: 10, height: 10)
            }
        }
        .accessibilityHidden(true)
    }

    private var bridgePage: some View {
        Text(bridgeLine)
            .font(.system(size: 48, weight: .bold))
            .multilineTextAlignment(.center)
            .padding(40)
    }

    private func promptSide(_ question: ReviewQuestion, hidePhoto: Bool = false) -> some View {
        VStack(spacing: 22) {
            Button {
                SpeechService.shared.speak(question.spoken, screen: .review)
            } label: {
                Image(systemName: "waveform")
                    .font(.system(size: 56, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 220, height: 96)
                    .background(AppTheme.button, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            .buttonStyle(RaisedPressButtonStyle())
            .accessibilityLabel("再听一遍")

            if !hidePhoto, let path = question.imagePath, let image = PhotoStorage.load(relativePath: path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 240, height: 240)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 28).stroke(.white, lineWidth: 6))
            } else if let glyph = question.glyph {
                Text(glyph)
                    .font(.system(size: glyph.count > 1 ? 64 : 148, weight: .bold))
                    .foregroundStyle(.black)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.4)
                    .lineLimit(2)
                    .padding(12)
                    .frame(width: 240, height: 240)
                    .background(.white, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            }

            if feedback != nil, let word = question.wordReveal {
                Text(word)
                    .font(.system(size: 40, weight: .bold))
            }
        }
    }

    private func choicesSide(_ question: ReviewQuestion) -> some View {
        let tile: CGFloat = question.choices.count >= 3 ? 176 : 220
        return HStack(spacing: 22) {
            ForEach(question.choices) { choice in
                Button {
                    answer(choice)
                } label: {
                    ZStack {
                        choiceFace(choice, tile: tile)
                        if feedback == .correct, choice.id == pickedID {
                            mark("checkmark", color: .green, tile: tile)
                        } else if feedback == .wrong, choice.id == pickedID {
                            mark("xmark", color: .red, tile: tile)
                        } else if feedback == .wrong, choice.isCorrect {
                            mark("checkmark", color: .green, tile: tile)
                        }
                    }
                    .frame(width: tile, height: tile)
                    .background(.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(locked)
            }
        }
    }

    @ViewBuilder
    private func choiceFace(_ choice: ReviewChoice, tile: CGFloat) -> some View {
        switch choice.face {
        case let .character(text):
            Text(text)
                .font(.system(size: tile * 0.46, weight: .bold))
                .foregroundStyle(.black)
        case let .photo(path):
            if let image = PhotoStorage.load(relativePath: path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: tile - 16, height: tile - 16)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            } else {
                AppTheme.card
            }
        case let .word(text):
            Text(text)
                .font(.system(size: 36, weight: .bold))
                .foregroundStyle(.black)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.5)
                .padding(12)
        }
    }

    private func mark(_ systemName: String, color: Color, tile: CGFloat) -> some View {
        Image(systemName: systemName)
            .font(.system(size: tile * 0.42, weight: .bold))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.white.opacity(0.82))
    }

    private func missBalloon() {
        guard !locked, phase == .asking else { return }
        locked = true
        SpeechService.shared.stop()
        feedback = .wrong
        FeedbackSound.shared.playWrong()
        if isRetry {
            retryMisses += 1
        } else if let question = currentQuestion {
            wrongs.append(question)
        }
        advanceToken += 1
    }

    private func answer(_ choice: ReviewChoice) {
        guard !locked, phase == .asking else { return }
        locked = true
        SpeechService.shared.stop()
        if choice.isCorrect {
            pickedID = choice.id
            feedback = .correct
            FeedbackSound.shared.playCorrect()
            advanceToken += 1
        } else {
            pickedID = choice.id
            feedback = .wrong
            FeedbackSound.shared.playWrong()
            if isRetry {
                retryMisses += 1
            } else if let question = currentQuestion {
                wrongs.append(question)
            }
            advanceToken += 1
        }
    }

    private func advance() {
        guard phase == .asking else { return }
        feedback = nil
        pickedID = nil
        if index + 1 >= questions.count {
            if !isRetry, !wrongs.isEmpty {
                phase = .bridge
            } else {
                finishSession()
            }
        } else {
            index += 1
        }
    }

    private func beginRetry() {
        guard phase == .bridge else { return }
        SpeechService.shared.stop()
        questions = wrongs.enumerated().map { $1.replaying(id: 1000 + $0) }
        wrongs = []
        isRetry = true
        index = 0
        feedback = nil
        pickedID = nil
        phase = .asking
    }

    private func finishSession() {
        guard phase != .result else { return }
        commitIfNeeded()
        phase = .result
        if retryMisses == 0 {
            SpeechService.shared.speak("再接再厉哟", screen: .celebration, onFinish: {
                FeedbackSound.shared.playCelebration()
            })
        }
    }

    private func commitIfNeeded() {
        guard !didCommit, let round else { return }
        didCommit = true
        let record = CharacterProgressStore.record(for: round.character, in: modelContext)
        parentLine = ReviewSchedule.apply(passed: retryMisses == 0, to: record)
        try? modelContext.save()
    }

    private var resultPage: some View {
        HStack(spacing: 0) {
            ZStack {
                AppTheme.mascot
                VStack(spacing: 16) {
                    Text("再接再厉哟～")
                        .font(.system(size: 48, weight: .black))
                        .foregroundStyle(.black)
                    PaipaiSlot(pose: "thumbs-up")
                        .frame(width: 240, height: 190)
                    if !parentLine.isEmpty {
                        Text(parentLine)
                            .font(.title3)
                            .foregroundStyle(AppTheme.brown)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 28)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            ZStack {
                AppTheme.paper
                VStack(spacing: 18) {
                    if canContinue {
                        SnapZiWideButton(title: "再复习一个", systemName: "arrow.counterclockwise") {
                            startAnother()
                        }
                        SnapZiWideButton(title: "今天先到这", systemName: "checkmark") {
                            leave()
                        }
                    } else {
                        SnapZiCircleButton(assetName: "IconCorrect", size: 112, accessibilityTitle: "完成") {
                            leave()
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .ignoresSafeArea()
    }

    private func startAnother() {
        guard let next = ReviewQuestionBuilder.load(isEarly: false, in: modelContext) else { return }
        SpeechService.shared.stop()
        round = next
        questions = next.questions
        wrongs = []
        index = 0
        isRetry = false
        retryMisses = 0
        locked = false
        didCommit = false
        feedback = nil
        pickedID = nil
        parentLine = ""
        advanceToken = 0
        phase = .asking
    }

    private func leave() {
        SpeechService.shared.stop()
        if !path.isEmpty { path.removeLast() }
    }
}
