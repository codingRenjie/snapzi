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
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            ZStack {
                AppTheme.paper.ignoresSafeArea()
                VStack(spacing: 48 * scale) {
                    Text("有字可以复习，大约 5 分钟")
                        .font(.system(size: 40 * scale, weight: .bold))
                        .foregroundStyle(.black)
                        .multilineTextAlignment(.center)
                    VStack(spacing: SnapZiCanvas.Pill.gap * scale) {
                        SnapZiPillButton(
                            title: "开始复习",
                            assetName: "IconRepeat",
                            width: SnapZiCanvas.Pill.width * scale,
                            height: SnapZiCanvas.Pill.height * scale,
                            iconSide: SnapZiCanvas.Pill.icon * scale,
                            fontSize: SnapZiCanvas.Pill.font * scale
                        ) {
                            startReview()
                        }
                        SnapZiPillButton(
                            title: "今天先到这",
                            assetName: "IconCorrect",
                            width: SnapZiCanvas.Pill.width * scale,
                            height: SnapZiCanvas.Pill.height * scale,
                            iconSide: SnapZiCanvas.Pill.icon * scale,
                            fontSize: SnapZiCanvas.Pill.font * scale
                        ) {
                            leave()
                        }
                    }
                }
            }
        }
        .ignoresSafeArea()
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
    /// 拖字题手指已经离开起点。返回从这一下起收起，直到判完。
    @State private var dragging = false

    private let bridgeLine = "把错的题再做一遍"
    private let bridgeTitle = "把刚才做错的题再做一遍吧"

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
                    .overlay(AppTheme.paper.opacity(0.65))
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

    private func isPhotoPickChar(_ question: ReviewQuestion) -> Bool {
        guard question.style == .standard, question.imagePath != nil, question.glyph == nil else {
            return false
        }
        return !question.choices.isEmpty && question.choices.allSatisfy {
            if case .character = $0.face { return true }
            return false
        }
    }

    /// 4-3 看字选图，以及左边不放字的听词选图。选项都是照片。
    private func isPhotoPickImage(_ question: ReviewQuestion) -> Bool {
        guard question.style == .standard, !question.choices.isEmpty else { return false }
        return question.choices.allSatisfy {
            if case .photo = $0.face { return true }
            return false
        }
    }

    private func questionPage(_ question: ReviewQuestion) -> some View {
        Group {
            if isPhotoPickChar(question) {
                photoPickCharPage(question)
            } else if isPhotoPickImage(question) {
                photoPickImagePage(question)
            } else if question.style == .flash {
                flashPage(question)
            } else if question.style == .deliver {
                deliverPage(question)
            } else if question.style == .balloons {
                balloonPage(question)
            } else {
                classicQuestionPage(question)
            }
        }
        .task(id: question.id) {
            locked = false
            dragging = false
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

    private func classicQuestionPage(_ question: ReviewQuestion) -> some View {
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
                promptSide(question, hidePhoto: false)
                    .frame(maxWidth: 340, maxHeight: .infinity)
                choicesSide(question)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 18)
    }

    /// 4-2：读题腰形在照片上方，右侧横排点选汉字。判完可点下一题，到点也会自己进入下一题。
    private func photoPickCharPage(_ question: ReviewQuestion) -> some View {
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            HStack(alignment: .top, spacing: 137 * scale) {
                VStack(spacing: 26 * scale) {
                    readPromptButton(question.spoken, scale: scale)
                    reviewPhoto(question.imagePath, scale: scale)
                }
                .frame(width: 291 * scale)

                HStack(spacing: 26 * scale) {
                    ForEach(question.choices) { choice in
                        Button {
                            answer(choice)
                        } label: {
                            reviewGlyph(choice, scale: scale)
                        }
                        .buttonStyle(.plain)
                        .disabled(locked)
                    }
                }
                .padding(.top, 116 * scale)
            }
            .padding(.leading, 123 * scale)
            .padding(.top, 183 * scale)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .overlay(alignment: .topLeading) {
                if feedback == nil {
                    PracticeCornerButton.back(scale: scale) {
                        SpeechService.shared.stop()
                        if !path.isEmpty { path.removeLast() }
                    }
                }
            }
            .overlay(alignment: .topTrailing) {
                if feedback != nil {
                    PracticeCornerButton.next(scale: scale, playsTap: false) {
                        advance()
                    }
                }
            }
        }
        .ignoresSafeArea()
    }

    /// 4-3：读题腰形下面是大汉字，右侧横排照片。听词选图不放汉字。
    private func photoPickImagePage(_ question: ReviewQuestion) -> some View {
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            HStack(alignment: .top, spacing: 80 * scale) {
                VStack(spacing: 44 * scale) {
                    readPromptButton(question.spoken, scale: scale)
                    if let glyph = question.glyph, !glyph.isEmpty {
                        promptGlyph(glyph, scale: scale)
                    }
                }
                .frame(width: 291 * scale)

                HStack(spacing: 26 * scale) {
                    ForEach(question.choices) { choice in
                        Button {
                            answer(choice)
                        } label: {
                            reviewChoicePhoto(choice, scale: scale)
                        }
                        .buttonStyle(.plain)
                        .disabled(locked)
                    }
                }
                .padding(.top, 144 * scale)
            }
            .padding(.leading, 176 * scale)
            .padding(.top, 159 * scale)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .overlay(alignment: .topLeading) {
                if feedback == nil {
                    PracticeCornerButton.back(scale: scale) {
                        SpeechService.shared.stop()
                        if !path.isEmpty { path.removeLast() }
                    }
                }
            }
            .overlay(alignment: .topTrailing) {
                if feedback != nil {
                    PracticeCornerButton.next(scale: scale, playsTap: false) {
                        advance()
                    }
                }
            }
        }
        .ignoresSafeArea()
    }

    private func promptGlyph(_ text: String, scale: CGFloat) -> some View {
        Text(text)
            .font(.system(size: (text.count > 1 ? 84 : 180) * scale, weight: .bold))
            .foregroundStyle(.black)
            .minimumScaleFactor(0.4)
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .frame(width: 290 * scale, height: 290 * scale)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 40 * scale, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 40 * scale, style: .continuous)
                    .strokeBorder(AppTheme.hanzi, lineWidth: 12 * scale)
            }
    }

    private func reviewChoicePhoto(_ choice: ReviewChoice, scale: CGFloat) -> some View {
        let path: String
        if case let .photo(value) = choice.face {
            path = value
        } else {
            path = ""
        }
        let showCorrect = feedback == .correct && choice.id == pickedID
        let showWrong = feedback == .wrong && choice.id == pickedID
        let showCorrectPlain = feedback == .wrong && choice.isCorrect
        let side = 168 * scale
        return ZStack {
            if let image = PhotoStorage.load(relativePath: path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                AppTheme.card
            }
            if showCorrect || showCorrectPlain {
                Self.markGreen.opacity(0.62)
                if showCorrect {
                    Image(systemName: "checkmark")
                        .font(.system(size: 100 * scale, weight: .bold))
                        .foregroundStyle(.white)
                }
            } else if showWrong {
                Self.markRed.opacity(0.62)
                Image(systemName: "xmark")
                    .font(.system(size: 100 * scale, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 24 * scale, style: .continuous))
    }

    private func readPromptButton(_ spoken: String, scale: CGFloat) -> some View {
        Button {
            SpeechService.shared.speak(spoken, screen: .review)
        } label: {
            Image("IconSound")
                .resizable()
                .scaledToFit()
                .frame(width: 156 * scale, height: 156 * scale)
                .frame(width: 291 * scale, height: 118 * scale)
                .background(AppTheme.button, in: Capsule())
        }
        .buttonStyle(RaisedPressButtonStyle())
        .accessibilityLabel("再读一遍")
    }

    private func reviewPhoto(_ path: String?, scale: CGFloat) -> some View {
        let side = 256 * scale
        return Group {
            if let path, let image = PhotoStorage.load(relativePath: path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                AppTheme.card
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 28 * scale, style: .continuous))
    }

    private func reviewGlyph(_ choice: ReviewChoice, scale: CGFloat) -> some View {
        let text: String
        if case let .character(value) = choice.face {
            text = value
        } else {
            text = ""
        }
        let showCorrect = feedback == .correct && choice.id == pickedID
        let showWrong = feedback == .wrong && choice.id == pickedID
        let showCorrectPlain = feedback == .wrong && choice.isCorrect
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

    private static let markGreen = Color(red: 114.0 / 255, green: 185.0 / 255, blue: 99.0 / 255)
    private static let markRed = Color(red: 208.0 / 255, green: 77.0 / 255, blue: 61.0 / 255)

    /// 4-5：气球铺满画面。判完可点下一题，到点也会自己进入下一题。
    private func balloonPage(_ question: ReviewQuestion) -> some View {
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            BalloonBoard(
                choices: question.choices,
                failedID: feedback == .wrong ? pickedID : nil,
                locked: locked,
                released: balloonReleaseQuestionID == question.id,
                onFinish: answer,
                onEscape: missBalloon
            )
            .frame(width: geo.size.width, height: geo.size.height)
            .overlay(alignment: .topLeading) {
                if feedback == nil {
                    PracticeCornerButton.back(scale: scale) {
                        SpeechService.shared.stop()
                        if !path.isEmpty { path.removeLast() }
                    }
                }
            }
            .overlay(alignment: .topTrailing) {
                if feedback != nil {
                    PracticeCornerButton.next(scale: scale, playsTap: false) {
                        advance()
                    }
                }
            }
        }
        .ignoresSafeArea()
    }

    /// 4-4：字在上方，拖到下面的照片上。手指一拖，返回就收起。
    private func deliverPage(_ question: ReviewQuestion) -> some View {
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            DeliverBoard(
                glyph: question.glyph ?? "",
                choices: question.choices,
                failedID: feedback == .wrong ? pickedID : nil,
                succeededID: feedback == .correct ? pickedID : nil,
                locked: locked,
                onAnswering: { dragging = $0 },
                onFinish: answer
            )
            .frame(width: geo.size.width, height: geo.size.height)
            .overlay(alignment: .topLeading) {
                if feedback == nil, !dragging {
                    PracticeCornerButton.back(scale: scale) {
                        SpeechService.shared.stop()
                        if !path.isEmpty { path.removeLast() }
                    }
                }
            }
            .overlay(alignment: .topTrailing) {
                if feedback != nil {
                    PracticeCornerButton.next(scale: scale, playsTap: false) {
                        advance()
                    }
                }
            }
        }
        .ignoresSafeArea()
    }

    /// 4-1：照片先亮 1.2 秒，收起后左边读题腰形、右边一排点选汉字。
    private func flashPage(_ question: ReviewQuestion) -> some View {
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            let showingPhoto = flashReadyQuestionID != question.id
            ZStack {
                if showingPhoto {
                    flashPhoto(question.imagePath, scale: scale)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .padding(.top, 108 * scale)
                } else {
                    HStack(alignment: .center, spacing: 133 * scale) {
                        readPromptButton(question.spoken, scale: scale)
                        HStack(spacing: 26 * scale) {
                            ForEach(question.choices) { choice in
                                Button {
                                    answer(choice)
                                } label: {
                                    reviewGlyph(choice, scale: scale)
                                }
                                .buttonStyle(.plain)
                                .disabled(locked)
                            }
                        }
                    }
                    .padding(.leading, 126 * scale)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .overlay(alignment: .topLeading) {
                if feedback == nil {
                    PracticeCornerButton.back(scale: scale) {
                        SpeechService.shared.stop()
                        if !path.isEmpty { path.removeLast() }
                    }
                }
            }
            .overlay(alignment: .topTrailing) {
                if feedback != nil {
                    PracticeCornerButton.next(scale: scale, playsTap: false) {
                        advance()
                    }
                }
            }
        }
        .ignoresSafeArea()
    }

    private func flashPhoto(_ path: String?, scale: CGFloat) -> some View {
        let side = 530 * scale
        return Group {
            if let path, let image = PhotoStorage.load(relativePath: path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                AppTheme.card
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 76 * scale, style: .continuous))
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
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            ZStack(alignment: .topLeading) {
                AppTheme.mascot
                Text(bridgeTitle)
                    .font(.system(size: 76 * scale, weight: .black))
                    .foregroundStyle(.black)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 168 * scale)
                PaipaiSlot(pose: "loading", animated: false)
                    .frame(width: 564 * scale, height: 564 * scale)
                    .offset(x: 485 * scale, y: 229 * scale)
            }
        }
        .ignoresSafeArea()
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
        guard phase == .asking, feedback != nil else { return }
        feedback = nil
        advanceToken = 0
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
    }

    private func commitIfNeeded() {
        guard !didCommit, let round else { return }
        didCommit = true
        let record = CharacterProgressStore.record(for: round.character, in: modelContext)
        parentLine = ReviewSchedule.apply(passed: retryMisses == 0, to: record)
        try? modelContext.save()
    }

    private var resultPage: some View {
        CelebrationSplit(
            headline: "再接再厉哟～",
            pose: "thumbs-up",
            note: parentLine,
            spokenLine: retryMisses == 0 ? "再接再厉哟" : nil,
            cheerSound: retryMisses == 0 ? "great job" : nil
        ) { scale in
            if canContinue {
                VStack(spacing: 32 * scale) {
                    SnapZiPillButton(
                        title: "再复习一个",
                        assetName: "IconAgain",
                        width: 280 * scale,
                        height: SnapZiCanvas.Pill.height * scale,
                        iconSide: 48 * scale,
                        fontSize: 28 * scale
                    ) {
                        startAnother()
                    }
                    SnapZiPillButton(
                        title: "今天先到这",
                        assetName: "IconCorrect",
                        width: 280 * scale,
                        height: SnapZiCanvas.Pill.height * scale,
                        iconSide: 48 * scale,
                        fontSize: 28 * scale
                    ) {
                        leave()
                    }
                }
            } else {
                SnapZiCircleButton(
                    assetName: "IconCorrect",
                    size: SnapZiCanvas.SideRail.diameter * scale,
                    accessibilityTitle: "完成"
                ) {
                    leave()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                .padding(.trailing, 60 * scale)
            }
        }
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
