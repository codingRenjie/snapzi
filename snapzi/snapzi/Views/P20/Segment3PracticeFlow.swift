import SwiftUI
import SwiftData

struct Segment3IntroView: View {
    @Binding var path: NavigationPath
    let character: String

    @State private var guide = HanziStrokeGuide.guide(for: "门")
    @State private var reveal: [CGFloat] = []
    @State private var demonstrating = false
    @State private var startedStrokes = Set<Int>()
    @State private var advanced = false
    @State private var tracing = false
    @State private var demoToken = 0
    /// 离开讲解页后保持为真。退栈时这一页会再露出来，不能把笔顺再念一遍，也不能再打开跟写页。
    @State private var dismissed = false

    /// 一笔写完后，再空一拍才念下一画。
    private let strokeDuration: TimeInterval = 0.9
    private let betweenPause: TimeInterval = 1.0
    /// 最后一画写完后多留一会儿，再淡进书写页。
    private let settleHold: TimeInterval = 1.0

    var body: some View {
        Segment3StrokeStage(showsBack: true, onBack: {
            demoToken += 1
            PracticeReplay.cancel()
            SpeechService.shared.stop()
            PracticeReplay.returnToHub(path: &path)
        }) {
            StrokeWritingDemo(
                strokes: guide.strokes,
                reveal: reveal,
                demonstrating: demonstrating && !tracing,
                ink: tracing ? Segment3StrokeInk.settled : .black,
                showsArrow: tracing
            )
        }
        .task(id: PracticeReplay.viewInstanceID) {
            guard !dismissed else { return }
            resetDemoState()
            guard await SpeechService.shared.flushOutput() else { return }
            guard !Task.isCancelled, !dismissed else { return }
            startDemo()
        }
        .onDisappear {
            dismissed = true
            advanced = true
            demoToken += 1
            SpeechService.shared.stop(screen: .segment3)
        }
    }

    private func demoStillRunning(token: Int, epoch: Int) -> Bool {
        !dismissed && !advanced && token == demoToken && epoch == PracticeReplay.speechEpoch
    }

    /// 讲解中途离开就停住。取消的等待不算过关。
    private func pauseDemo(for duration: Duration, token: Int, epoch: Int) async -> Bool {
        do {
            try await Task.sleep(for: duration)
        } catch {
            return false
        }
        return demoStillRunning(token: token, epoch: epoch)
    }

    private func resetDemoState() {
        advanced = false
        tracing = false
        demonstrating = false
        reveal = []
        startedStrokes = []
        demoToken += 1
    }

    private func startDemo() {
        guard !dismissed else { return }
        let guide = HanziStrokeGuide.guide(for: character)
        self.guide = guide
        reveal = Array(repeating: 1, count: guide.strokes.count)
        demonstrating = false
        startedStrokes = []
        tracing = false
        let token = demoToken
        let speechEpoch = PracticeReplay.speechEpoch
        guard demoStillRunning(token: token, epoch: speechEpoch) else { return }
        SpeechService.shared.speak(guide.intro, screen: .segment3, onFinish: {
            guard self.demoStillRunning(token: token, epoch: speechEpoch) else { return }
            Task { @MainActor in
                guard await self.pauseDemo(for: .milliseconds(350), token: token, epoch: speechEpoch) else { return }
                if guide.strokePhrases.isEmpty {
                    self.settleIntoWriting(token: token, epoch: speechEpoch)
                } else {
                    self.speakStroke(0, guide: guide, token: token, epoch: speechEpoch)
                }
            }
        })
    }

    private func speakStroke(_ index: Int, guide: HanziStrokeGuide, token: Int, epoch: Int) {
        guard demoStillRunning(token: token, epoch: epoch), guide.strokePhrases.indices.contains(index) else { return }
        let began = Date()
        beginStroke(index)
        let isLast = index + 1 == guide.strokePhrases.count
        SpeechService.shared.speak(guide.strokePhrases[index], screen: .segment3, onFinish: {
            guard self.demoStillRunning(token: token, epoch: epoch) else { return }
            let remain = max(0, self.strokeDuration - Date().timeIntervalSince(began))
            let pause = remain + (isLast ? self.settleHold : self.betweenPause)
            Task { @MainActor in
                guard await self.pauseDemo(for: .seconds(pause), token: token, epoch: epoch) else { return }
                if isLast {
                    self.settleIntoWriting(token: token, epoch: epoch)
                } else {
                    self.speakStroke(index + 1, guide: guide, token: token, epoch: epoch)
                }
            }
        })
    }

    /// 黑字先停住，再在同一个田字格里淡成灰色底稿和第一笔箭头，然后进入页面 21。
    private func settleIntoWriting(token: Int, epoch: Int) {
        guard demoStillRunning(token: token, epoch: epoch) else { return }
        withAnimation(.easeInOut(duration: 0.55)) {
            tracing = true
        }
        Task { @MainActor in
            guard await self.pauseDemo(for: .milliseconds(600), token: token, epoch: epoch) else { return }
            SpeechService.shared.speak("现在轮到你来了！", screen: .segment3, onFinish: {
                guard self.demoStillRunning(token: token, epoch: epoch) else { return }
                self.goWrite(animated: false, token: token, epoch: epoch)
            })
        }
    }

    private func beginStroke(_ index: Int) {
        guard guide.strokes.indices.contains(index), startedStrokes.insert(index).inserted else { return }
        var next = demonstrating ? reveal : Array(repeating: 0, count: guide.strokes.count)
        demonstrating = true
        for done in 0..<index { next[done] = 1 }
        next[index] = 0
        reveal = next
        withAnimation(.easeInOut(duration: strokeDuration)) {
            reveal[index] = 1
        }
    }

    private func goWrite(animated: Bool = true, token: Int, epoch: Int) {
        guard demoStillRunning(token: token, epoch: epoch) else { return }
        advanced = true
        demoToken += 1
        if animated {
            path.append(SnapZiRoute.segment3Fixed(character))
        } else {
            var transaction = Transaction(animation: .none)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                path.append(SnapZiRoute.segment3Fixed(character))
            }
        }
    }
}

private enum Segment3ResultMark { case correct, wrong }

/// 页面 20 和页面 21 共用田字格的位置。返回和下一题叠在画面角上。
private struct Segment3StrokeStage<Content: View>: View {
    var showsBack: Bool
    var showsNext: Bool = false
    var nextPlaysTap: Bool = false
    var mark: Segment3ResultMark? = nil
    var onBack: () -> Void
    var onNext: () -> Void = {}
    @ViewBuilder var content: () -> Content

    var body: some View {
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            content()
                .frame(width: 524 * scale, height: 524 * scale)
                .padding(.leading, 298 * scale)
                .padding(.top, 139 * scale)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                .overlay(alignment: .topLeading) {
                    if showsBack {
                        PracticeCornerButton.back(scale: scale, action: onBack)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if showsNext {
                        PracticeCornerButton.next(scale: scale, playsTap: nextPlaysTap, title: "下一步", action: onNext)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if let mark {
                        SnapZiCircleButton(
                            systemName: mark == .correct ? "checkmark" : "xmark",
                            size: 176 * scale,
                            color: mark == .correct ? Segment3StrokeInk.markGreen : Segment3StrokeInk.markRed,
                            playsTap: false
                        ) {}
                        .allowsHitTesting(false)
                        .padding(.top, 301 * scale)
                        .padding(.trailing, 71 * scale)
                    }
                }
        }
        .ignoresSafeArea()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppTheme.sky.ignoresSafeArea())
        .navigationBarHidden(true)
    }
}

private enum Segment3StrokeInk {
    static let settled = Color(white: 0.64)
    static let markGreen = Color(red: 114.0 / 255, green: 185.0 / 255, blue: 99.0 / 255)
    static let markRed = Color(red: 208.0 / 255, green: 77.0 / 255, blue: 61.0 / 255)
}

/// 浅灰底稿上，按笔顺把每一笔的轮廓写出来。
private struct StrokeWritingDemo: View {
    let strokes: [HanziStrokeGuide.Stroke]
    let reveal: [CGFloat]
    let demonstrating: Bool
    var ink: Color = .black
    var showsArrow: Bool = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white)
            GeometryReader { geo in
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(AppTheme.hanzi, lineWidth: geo.size.width * 14 / 524)
                let inset = geo.size.width * 24 / 500
                let rect = CGRect(
                    x: inset,
                    y: inset,
                    width: geo.size.width - inset * 2,
                    height: geo.size.height - inset * 2
                )
                let maskWidth = HanziStrokeGuide.maskWidth(in: rect)
                GridCross(bounds: rect)
                ForEach(Array(strokes.enumerated()), id: \.offset) { index, stroke in
                    let outline = HanziStrokeGuide.outlinePath(stroke, in: rect)
                    let progress = reveal.indices.contains(index) ? reveal[index] : 0
                    outline.fill(Color.black.opacity(demonstrating ? 0.16 : 0), style: FillStyle(eoFill: true))
                    outline.fill(ink, style: FillStyle(eoFill: true))
                        .mask {
                            HanziStrokeGuide.medianPath(stroke, in: rect)
                                .trim(from: 0, to: progress)
                                .stroke(
                                    Color.black,
                                    style: StrokeStyle(lineWidth: maskWidth, lineCap: .round, lineJoin: .round)
                                )
                        }
                }
                if showsArrow, let stroke = strokes.first {
                    StrokeCueArrow(stroke: stroke, rect: rect)
                        .transition(.opacity)
                }
            }
            .padding(4)
        }
    }
}

/// 第一笔起点上的箭头，告诉孩子从这里跟着写。
private struct StrokeCueArrow: View {
    let stroke: HanziStrokeGuide.Stroke
    var rect: CGRect

    var body: some View {
        let mapped = stroke.median.map { HanziStrokeGuide.map($0, in: rect) }
        if let start = mapped.first {
            let next = mapped.dropFirst().first { hypot($0.x - start.x, $0.y - start.y) > 4 } ?? start
            let angle = atan2(next.y - start.y, next.x - start.x)
            Circle()
                .fill(AppTheme.orange)
                .frame(width: 44, height: 44)
                .overlay {
                    Image(systemName: "arrow.down")
                        .font(.system(size: 20, weight: .heavy))
                        .foregroundStyle(.white)
                }
                .rotationEffect(.radians(angle - .pi / 2))
                .position(start)
        }
    }
}

private struct GridCross: View {
    var bounds: CGRect

    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: bounds.minX, y: bounds.midY))
            path.addLine(to: CGPoint(x: bounds.maxX, y: bounds.midY))
            path.move(to: CGPoint(x: bounds.midX, y: bounds.minY))
            path.addLine(to: CGPoint(x: bounds.midX, y: bounds.maxY))
        }
        .stroke(style: StrokeStyle(lineWidth: 1.5, dash: [7, 6]))
        .foregroundStyle(Color.gray.opacity(0.45))
    }
}

struct Segment3FixedWritingView: View {
    @Environment(\.modelContext) private var modelContext
    @Binding var path: NavigationPath
    let character: String
    @State private var feedback: Feedback?
    /// 落笔之后才算答题，返回收起，松手也不再出现。
    @State private var writingStarted = false
    @State private var strokeIndex = 0
    @State private var ink: [CGPoint] = []
    @State private var covered: CGFloat = 0
    @State private var engaged = false
    @State private var straySamples = 0
    @State private var advancedThisDrag = false
    @State private var idleToken = 0
    /// 写完一整遍后还要再写一遍，第二遍结束才进入页面 22。
    @State private var finishedRounds = 0
    @State private var lastHapticMilestone: CGFloat = -1
    @State private var strokeSensoryTick = 0
    @State private var practiceSide: CGFloat = 524

    enum Feedback { case correct, wrong }

    private var guide: HanziStrokeGuide { HanziStrokeGuide.guide(for: character) }

    var body: some View {
        GeometryReader { geo in
            let side = 524 * SnapZiCanvas.scale(for: geo.size.width)
            let mark: Segment3ResultMark? = switch feedback {
            case .correct: .correct
            case .wrong: .wrong
            case nil: nil
            }
            Segment3StrokeStage(
                showsBack: feedback == nil && !writingStarted,
                showsNext: feedback != nil,
                nextPlaysTap: feedback != .correct,
                mark: mark,
                onBack: leaveToHub,
                onNext: returnToHub
            ) {
                StrokePracticeBoard(
                    strokes: guide.strokes,
                    completed: feedback == .correct ? guide.strokes.count : strokeIndex,
                    ink: feedback == nil ? ink : [],
                    covered: covered,
                    drawingRect: StrokePracticeBoard.drawingRect(for: side),
                    finishedColor: .black
                )
                .gesture(practiceGesture)
                .sensoryFeedback(.impact(flexibility: .solid, intensity: 0.85), trigger: strokeSensoryTick)
            }
            .onAppear {
                practiceSide = side
                PracticeStrokeHaptics.warmUp()
                armIdleTimer()
            }
            .onChange(of: side) { _, newSide in
                practiceSide = newSide
            }
        }
        .navigationBarHidden(true)
        .onDisappear {
            idleToken += 1
        }
    }

    private var practiceGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard feedback == nil else { return }
                armIdleTimer()
                follow(value.location)
            }
            .onEnded { _ in
                guard feedback == nil else { return }
                if !engaged, !advancedThisDrag, straySamples > 12 {
                    finish(correct: false)
                }
                ink = []
                engaged = false
                covered = 0
                straySamples = 0
                advancedThisDrag = false
                lastHapticMilestone = -1
            }
    }

    private func follow(_ point: CGPoint) {
        let median = currentMedian(in: practiceRect)
        guard median.count >= 2 else { return }
        let sample = StrokeTrace.sample(median, near: point)
        let unit = practiceRect.width / 452
        if !engaged {
            let start = median[0]
            guard hypot(point.x - start.x, point.y - start.y) < 78 * unit, sample.progress < 0.28 else {
                straySamples += 1
                return
            }
            engaged = true
            writingStarted = true
            straySamples = 0
            covered = sample.progress
            lastHapticMilestone = -1
            ink = [point]
            pulseStrokeHaptic(intensity: 0.5)
            return
        }
        ink.append(point)
        if sample.distance > 170 * unit {
            finish(correct: false)
            return
        }
        if sample.distance < 118 * unit, sample.progress + 0.06 >= covered, sample.progress < covered + 0.5 {
            let previous = covered
            covered = max(covered, sample.progress)
            emitStrokeTraceHaptic(from: previous, to: covered)
        }
        if covered >= 0.9 {
            completeStroke()
        }
    }

    /// 跟 Segment3StrokeStage 里的格子同一尺寸，手势坐标才能对上笔画。
    private var practiceRect: CGRect {
        StrokePracticeBoard.drawingRect(for: practiceSide)
    }

    private func currentMedian(in rect: CGRect) -> [CGPoint] {
        guard guide.strokes.indices.contains(strokeIndex) else { return [] }
        return guide.strokes[strokeIndex].median.map { HanziStrokeGuide.map($0, in: rect) }
    }

    private func pulseStrokeHaptic(intensity: Float) {
        PracticeStrokeHaptics.tick(intensity: intensity)
        strokeSensoryTick += 1
    }

    private func emitStrokeTraceHaptic(from previous: CGFloat, to newValue: CGFloat) {
        guard newValue > previous + 0.006 else { return }
        let step: CGFloat = 0.08
        var milestone = max(lastHapticMilestone, 0)
        while milestone + step <= newValue {
            milestone += step
            if milestone <= 0.97 {
                pulseStrokeHaptic(intensity: 0.58)
            }
        }
        lastHapticMilestone = milestone
    }

    private func completeStroke() {
        ink = []
        engaged = false
        covered = 0
        lastHapticMilestone = -1
        advancedThisDrag = true
        let next = strokeIndex + 1
        if next >= guide.strokes.count {
            if finishedRounds == 0 {
                finishedRounds = 1
                strokeIndex = 0
                armIdleTimer()
                SpeechService.shared.speak("来，再写一遍！", screen: .segment3)
            } else {
                strokeIndex = next
                finish(correct: true)
            }
        } else {
            strokeIndex = next
        }
    }

    private func leaveToHub() {
        idleToken += 1
        PracticeReplay.cancel()
        SpeechService.shared.stop()
        PracticeReplay.returnToHub(path: &path)
    }

    /// 页面 22 回到 Hub 时第三段完成；页面 25 不改完成状态，练习环仍是两段橙色。
    private func returnToHub() {
        if feedback == .correct {
            let record = CharacterProgressStore.record(for: character, in: modelContext)
            let wasMastered = record.fullyMastered
            record.segment3Complete = true
            if !wasMastered && record.fullyMastered {
                ReviewSchedule.enrollNewlyMastered(record)
                if ReviewSchedule.hasDueCharacters(excluding: character, in: modelContext) {
                    ReviewPromptCenter.arm()
                }
            }
            try? modelContext.save()
            path.append(SnapZiRoute.segmentCelebration(character, 3))
        } else {
            PracticeReplay.finish(path: &path, character: character, finished: 3, pops: 2)
        }
    }

    private func finish(correct: Bool) {
        guard feedback == nil else { return }
        ink = []
        feedback = correct ? .correct : .wrong
        idleToken += 1
        if correct {
            FeedbackSound.shared.playCorrect()
        } else {
            FeedbackSound.shared.playWrong()
        }
    }

    private func armIdleTimer() {
        idleToken += 1
        let token = idleToken
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(10))
            guard token == idleToken, feedback == nil else { return }
            finish(correct: false)
        }
    }
}

/// 灰色整字上，当前这一笔有箭头。手指的轨迹原样留下，写到尽头后收成这一笔的轮廓。
private struct StrokePracticeBoard: View {
    let strokes: [HanziStrokeGuide.Stroke]
    var completed: Int
    var ink: [CGPoint]
    var covered: CGFloat
    var drawingRect: CGRect
    var finishedColor: Color = .black

    static func drawingRect(for side: CGFloat) -> CGRect {
        let inset = side * 24 / 500
        let length = side - inset * 2
        return CGRect(x: inset, y: inset, width: length, height: length)
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white)
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(AppTheme.hanzi, lineWidth: drawingRect.width * 14 / 452)
            GridCross(bounds: drawingRect)
            ForEach(Array(strokes.enumerated()), id: \.offset) { index, stroke in
                let outline = HanziStrokeGuide.outlinePath(stroke, in: drawingRect)
                outline.fill(
                    index < completed ? finishedColor : Segment3StrokeInk.settled,
                    style: FillStyle(eoFill: true)
                )
            }
            if strokes.indices.contains(completed) {
                StrokeDirectionGuide(
                    median: strokes[completed].median.map { HanziStrokeGuide.map($0, in: drawingRect) },
                    covered: covered
                )
            }
            inkPath
                .stroke(
                    Color(white: 0.18),
                    style: StrokeStyle(lineWidth: 34, lineCap: .round, lineJoin: .round)
                )
        }
    }

    private var inkPath: Path {
        var path = Path()
        guard let first = ink.first else { return path }
        path.move(to: first)
        for point in ink.dropFirst() {
            path.addLine(to: point)
        }
        return path
    }
}

/// 当前这一笔的虚线箭头。已经写过的部分收起来。
private struct StrokeDirectionGuide: View {
    let median: [CGPoint]
    var covered: CGFloat

    var body: some View {
        let remaining = StrokeTrace.suffix(of: median, from: covered)
        if remaining.count >= 2, let start = remaining.first, let end = remaining.last {
            Path { path in
                path.move(to: start)
                for point in remaining.dropFirst() {
                    path.addLine(to: point)
                }
            }
            .stroke(
                AppTheme.orange,
                style: StrokeStyle(lineWidth: 5, lineCap: .round, dash: [9, 7])
            )
            Circle()
                .fill(AppTheme.orange)
                .frame(width: 36, height: 36)
                .overlay {
                    Image(systemName: "arrow.down")
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundStyle(.white)
                }
                .rotationEffect(.radians(StrokeTrace.angle(from: start, to: remaining.dropFirst().first ?? end) - .pi / 2))
                .position(start)
            Image(systemName: "arrowtriangle.right.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(AppTheme.orange)
                .rotationEffect(.radians(StrokeTrace.angle(from: remaining.dropLast().last ?? start, to: end)))
                .position(end)
        }
    }
}

private enum StrokeTrace {
    static func sample(_ points: [CGPoint], near finger: CGPoint) -> (distance: CGFloat, progress: CGFloat) {
        guard points.count >= 2 else { return (.greatestFiniteMagnitude, 0) }
        var lengths: [CGFloat] = []
        var total: CGFloat = 0
        for index in 0..<(points.count - 1) {
            let length = hypot(points[index + 1].x - points[index].x, points[index + 1].y - points[index].y)
            lengths.append(length)
            total += length
        }
        var best = CGFloat.greatestFiniteMagnitude
        var progress: CGFloat = 0
        var traveled: CGFloat = 0
        for index in 0..<lengths.count {
            let start = points[index]
            let end = points[index + 1]
            let dx = end.x - start.x
            let dy = end.y - start.y
            let denom = dx * dx + dy * dy
            let raw = denom > 0.01 ? ((finger.x - start.x) * dx + (finger.y - start.y) * dy) / denom : 0
            let t = max(0, min(1, raw))
            let distance = hypot(finger.x - (start.x + dx * t), finger.y - (start.y + dy * t))
            if distance < best {
                best = distance
                progress = total > 0 ? (traveled + lengths[index] * t) / total : 0
            }
            traveled += lengths[index]
        }
        return (best, progress)
    }

    static func suffix(of points: [CGPoint], from progress: CGFloat) -> [CGPoint] {
        guard points.count >= 2 else { return points }
        var lengths: [CGFloat] = []
        var total: CGFloat = 0
        for index in 0..<(points.count - 1) {
            let length = hypot(points[index + 1].x - points[index].x, points[index + 1].y - points[index].y)
            lengths.append(max(length, 0.001))
            total += max(length, 0.001)
        }
        let target = min(max(progress, 0), 1) * total
        var traveled: CGFloat = 0
        for index in 0..<lengths.count {
            let next = traveled + lengths[index]
            if next >= target {
                let t = (target - traveled) / lengths[index]
                let start = points[index]
                let end = points[index + 1]
                let cut = CGPoint(x: start.x + (end.x - start.x) * t, y: start.y + (end.y - start.y) * t)
                return [cut] + Array(points.suffix(from: index + 1))
            }
            traveled = next
        }
        return [points[points.count - 1]]
    }

    static func angle(from start: CGPoint, to end: CGPoint) -> CGFloat {
        atan2(end.y - start.y, end.x - start.x)
    }
}
