import SwiftUI

/// 语音结束后气球才起飞，并一直向上飘出屏幕。
/// 全部点破、点错、或正确气球飘出屏幕，这道题都会结束。
struct BalloonBoard: View {
    let choices: [ReviewChoice]
    let failedID: String?
    let locked: Bool
    let released: Bool
    var onFinish: (ReviewChoice) -> Void
    var onEscape: () -> Void

    @State private var popped: Set<String> = []
    @State private var startedAt: Date?
    @State private var didEnd = false

    private let balloonHeight: CGFloat = 138
    private let colors: [BalloonPaint] = [
        BalloonPaint(fill: Color(red: 1, green: 0.55, blue: 0.58), deep: Color(red: 0.93, green: 0.24, blue: 0.36), stroke: Color(red: 0.72, green: 0.16, blue: 0.28)),
        BalloonPaint(fill: Color(red: 1, green: 0.86, blue: 0.42), deep: Color(red: 1, green: 0.62, blue: 0.16), stroke: Color(red: 0.78, green: 0.42, blue: 0.08)),
        BalloonPaint(fill: Color(red: 0.55, green: 0.84, blue: 1), deep: Color(red: 0.18, green: 0.58, blue: 0.95), stroke: Color(red: 0.1, green: 0.38, blue: 0.72)),
        BalloonPaint(fill: Color(red: 0.62, green: 0.9, blue: 0.52), deep: Color(red: 0.28, green: 0.7, blue: 0.34), stroke: Color(red: 0.16, green: 0.48, blue: 0.22)),
        BalloonPaint(fill: Color(red: 0.84, green: 0.68, blue: 1), deep: Color(red: 0.58, green: 0.36, blue: 0.92), stroke: Color(red: 0.4, green: 0.22, blue: 0.7)),
    ]

    var body: some View {
        GeometryReader { geo in
            let screenTop = -geo.frame(in: .global).minY
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !released || locked || didEnd)) { timeline in
                let elapsed = startedAt.map { timeline.date.timeIntervalSince($0) } ?? 0
                let escaped = escapedCorrectID(elapsed: elapsed)
                ZStack {
                    ForEach(Array(choices.enumerated()), id: \.element.id) { index, choice in
                        balloon(
                            choice,
                            index: index,
                            elapsed: elapsed,
                            in: geo.size,
                            screenTop: screenTop
                        )
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .onChange(of: escaped) { _, didEscape in
                    guard didEscape, !didEnd, !locked else { return }
                    didEnd = true
                    onEscape()
                }
            }
        }
        .onChange(of: released) { _, isReleased in
            guard isReleased, startedAt == nil else { return }
            startedAt = .now
        }
    }

    private func balloon(
        _ choice: ReviewChoice,
        index: Int,
        elapsed: TimeInterval,
        in size: CGSize,
        screenTop: CGFloat
    ) -> some View {
        let glyph = choiceGlyph(choice)
        let slot = lane(index: index)
        let x = size.width * slot.x
        let y = centerY(index: index, elapsed: elapsed, size: size, screenTop: screenTop)
        let phase = elapsed * 1.15 + Double(index) * 0.85
        let sway = sin(phase) * 10
        let tilt = sin(phase) * 5
        let stringSwing = sin(phase + 0.7) * 14
        let isPopped = popped.contains(choice.id)
        let isFailed = failedID == choice.id
        let paint = colors[index % colors.count]
        return ZStack {
            BalloonString(swing: stringSwing)
                .stroke(paint.stroke.opacity(0.55), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .frame(width: 36, height: 48)
                .offset(y: balloonHeight / 2 + 18)
            Ellipse()
                .fill(
                    LinearGradient(
                        colors: [paint.fill, paint.deep],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 118, height: balloonHeight)
                .overlay {
                    Ellipse()
                        .fill(.white.opacity(0.72))
                        .frame(width: 30, height: 16)
                        .rotationEffect(.degrees(-32))
                        .offset(x: -24, y: -38)
                }
                .clipShape(Ellipse())
                .overlay {
                    Ellipse().stroke(paint.stroke, lineWidth: 3.5)
                }
                .shadow(color: paint.stroke.opacity(0.22), radius: 5, y: 4)
            BalloonKnot()
                .fill(paint.stroke)
                .frame(width: 16, height: 12)
                .offset(y: balloonHeight / 2 - 2)
            Text(glyph)
                .font(.system(size: 46, weight: .bold))
                .foregroundStyle(.white)
                .shadow(color: paint.stroke.opacity(0.45), radius: 0, y: 2)
            if isFailed {
                Image(systemName: "xmark")
                    .font(.system(size: 54, weight: .bold))
                    .foregroundStyle(.red)
            }
        }
        .rotationEffect(.degrees(tilt), anchor: .bottom)
        .scaleEffect(isPopped ? 1.45 : 1)
        .opacity(isPopped ? 0 : 1)
        .animation(.easeOut(duration: 0.28), value: isPopped)
        .position(x: x + sway, y: y)
        .allowsHitTesting(released && !isPopped && !locked && !didEnd)
        .onTapGesture {
            tap(choice)
        }
        .accessibilityLabel(glyph)
    }

    private func tap(_ choice: ReviewChoice) {
        guard released, !locked, !didEnd, failedID == nil, !popped.contains(choice.id) else { return }
        if choice.isCorrect {
            popped.insert(choice.id)
            let correctIDs = Set(choices.filter(\.isCorrect).map(\.id))
            if correctIDs.isSubset(of: popped) {
                didEnd = true
                onFinish(choice)
            } else {
                FeedbackSound.shared.playBalloon()
            }
        } else {
            didEnd = true
            onFinish(choice)
        }
    }

    private func escapedCorrectID(elapsed: TimeInterval) -> Bool {
        guard startedAt != nil, !didEnd, !locked else { return false }
        return choices.enumerated().contains { index, choice in
            choice.isCorrect && !popped.contains(choice.id) && progress(index: index, elapsed: elapsed) >= 1
        }
    }

    private func centerY(index: Int, elapsed: TimeInterval, size: CGSize, screenTop: CGFloat) -> CGFloat {
        let start = size.height + balloonHeight
        let end = screenTop - balloonHeight / 2 - 12
        return start + (end - start) * progress(index: index, elapsed: elapsed)
    }

    /// 0 在画面下方，1 表示已经完全飘出屏幕上沿。先后出发，所以同一时刻高度不齐。
    private func progress(index: Int, elapsed: TimeInterval) -> CGFloat {
        guard startedAt != nil else { return 0 }
        let slot = lane(index: index)
        return min(1, max(0, (elapsed - slot.delay) / slot.duration))
    }

    /// 横着散开，不要排成一条线。起飞顺序和左右位置错开。
    private func lane(index: Int) -> (x: CGFloat, delay: TimeInterval, duration: TimeInterval) {
        let lanes: [(CGFloat, TimeInterval, TimeInterval)] = [
            (0.14, 0.0, 10.4),
            (0.72, 0.85, 9.6),
            (0.38, 1.7, 11.0),
            (0.86, 2.45, 9.2),
            (0.24, 3.3, 10.8),
            (0.56, 4.05, 9.8),
            (0.08, 4.9, 11.2),
            (0.68, 5.6, 10.0),
            (0.46, 6.4, 9.4),
        ]
        return lanes[index % lanes.count]
    }

    private func choiceGlyph(_ choice: ReviewChoice) -> String {
        if case let .character(text) = choice.face { return text }
        return ""
    }
}

private struct BalloonPaint {
    let fill: Color
    let deep: Color
    let stroke: Color
}

private struct BalloonString: Shape {
    var swing: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.midX + swing, y: rect.maxY),
            control: CGPoint(x: rect.midX - swing * 0.35, y: rect.midY)
        )
        return path
    }
}

private struct BalloonKnot: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

/// 把字拖到照片上后停在那张照片上。没拖到照片上会弹回，不算答错。
struct DeliverBoard: View {
    let glyph: String
    let choices: [ReviewChoice]
    let failedID: String?
    let succeededID: String?
    let locked: Bool
    var onFinish: (ReviewChoice) -> Void

    @State private var dragOffset: CGSize = .zero
    @State private var frames: [String: CGRect] = [:]
    @State private var tokenRest: CGRect = .zero
    @State private var hintDown = false
    @State private var didLift = false

    private let tokenSide: CGFloat = 150

    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                VStack(spacing: 6) {
                    Color.clear
                        .frame(width: tokenSide, height: tokenSide)
                        .overlay {
                            GeometryReader { proxy in
                                Color.clear.preference(
                                    key: DeliverTokenFrameKey.self,
                                    value: proxy.frame(in: .named("deliver"))
                                )
                            }
                        }
                    Color.clear.frame(width: tokenSide, height: 40)
                }
                .padding(.top, 4)
                Spacer(minLength: 96)
                HStack(spacing: 28) {
                    ForEach(choices) { choice in
                        photoTarget(choice)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 36)
            }

            VStack(spacing: 6) {
                token
                Image(systemName: "arrow.down")
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(AppTheme.orange)
                    .frame(height: 40)
                    .offset(y: hintDown ? 16 : 0)
                    .animation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true), value: hintDown)
                    .opacity(dragOffset == .zero && !locked ? 1 : 0)
            }
            .padding(.top, 4)
            .zIndex(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .coordinateSpace(name: "deliver")
        .onPreferenceChange(DeliverFramesKey.self) { frames = $0 }
        .onPreferenceChange(DeliverTokenFrameKey.self) { tokenRest = $0 }
        .onAppear {
            hintDown = true
        }
    }

    private var token: some View {
        ZStack {
            Text(glyph)
                .font(.system(size: 92, weight: .bold))
                .foregroundStyle(.black)
            if failedID != nil {
                mark("xmark", color: .red)
            } else if succeededID != nil {
                mark("checkmark", color: .green)
            }
        }
        .frame(width: tokenSide, height: tokenSide)
        .background(.white, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 10, y: 6)
        .offset(dragOffset)
        .gesture(
            DragGesture(coordinateSpace: .named("deliver"))
                .onChanged { value in
                    guard !locked else { return }
                    if !didLift, value.translation != .zero {
                        didLift = true
                        FeedbackSound.shared.playTap()
                    }
                    dragOffset = value.translation
                }
                .onEnded { value in
                    guard !locked else { return }
                    didLift = false
                    if let choice = choice(at: value.location) {
                        settle(on: choice)
                        onFinish(choice)
                    } else {
                        FeedbackSound.shared.playDragReturn()
                        withAnimation(.spring(duration: 0.28)) {
                            dragOffset = .zero
                        }
                    }
                }
        )
        .accessibilityLabel("拖动\(glyph)")
    }

    private func settle(on choice: ReviewChoice) {
        guard let photo = frames[choice.id], tokenRest.width > 0 else { return }
        let target = CGSize(
            width: photo.midX - tokenRest.midX,
            height: photo.midY - tokenRest.midY
        )
        withAnimation(.spring(duration: 0.22)) {
            dragOffset = target
        }
    }

    private func photoTarget(_ choice: ReviewChoice) -> some View {
        let side: CGFloat = choices.count >= 3 ? 180 : 220
        return ZStack {
            photoFace(choice, side: side)
        }
        .frame(width: side, height: side)
        .background(.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            GeometryReader { proxy in
                Color.clear.preference(
                    key: DeliverFramesKey.self,
                    value: [choice.id: proxy.frame(in: .named("deliver"))]
                )
            }
        }
    }

    @ViewBuilder
    private func photoFace(_ choice: ReviewChoice, side: CGFloat) -> some View {
        if case let .photo(path) = choice.face, let image = PhotoStorage.load(relativePath: path) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: side - 16, height: side - 16)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        } else {
            AppTheme.card.frame(width: side - 16, height: side - 16)
        }
    }

    private func mark(_ systemName: String, color: Color) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 64, weight: .bold))
            .foregroundStyle(color)
            .frame(width: tokenSide, height: tokenSide)
            .background(.white.opacity(0.82))
    }

    private func choice(at point: CGPoint) -> ReviewChoice? {
        guard let id = frames.first(where: { $0.value.contains(point) })?.key else { return nil }
        return choices.first { $0.id == id }
    }
}

private struct DeliverTokenFrameKey: PreferenceKey {
    static var defaultValue: CGRect = .zero

    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        value = nextValue()
    }
}

private struct DeliverFramesKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]

    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}
