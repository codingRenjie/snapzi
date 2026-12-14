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

    /// 整张素材，含绳子。身体大约宽 152。
    private let balloonWidth: CGFloat = 190
    private let balloonHeight: CGFloat = 282
    private let balloonImages = [
        "BalloonYellow",
        "BalloonRed",
        "BalloonTeal",
        "BalloonBlue",
        "BalloonOrange",
        "BalloonPink",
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
        let scale = SnapZiCanvas.scale(for: size.width)
        let bodyW = balloonWidth * scale
        let bodyH = balloonHeight * scale
        let glyph = choiceGlyph(choice)
        let slot = lane(index: index)
        let x = size.width * slot.x
        let y = centerY(index: index, elapsed: elapsed, size: size, screenTop: screenTop)
        let phase = elapsed * 1.15 + Double(index) * 0.85
        let sway = sin(phase) * 10 * scale
        let tilt = sin(phase) * 5
        let isPopped = popped.contains(choice.id)
        let isFailed = failedID == choice.id
        let imageName = balloonImages[index % balloonImages.count]
        let glyphOffset = bodyH * -0.13
        return ZStack {
            Image(imageName)
                .resizable()
                .scaledToFit()
                .frame(width: bodyW, height: bodyH)
            Text(glyph)
                .font(.system(size: 56 * scale, weight: .bold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.28), radius: 0, y: 2)
                .offset(y: glyphOffset)
            if isFailed {
                Image(systemName: "xmark")
                    .font(.system(size: 88 * scale, weight: .bold))
                    .foregroundStyle(.white)
                    .offset(y: glyphOffset)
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
        let height = balloonHeight * SnapZiCanvas.scale(for: size.width)
        let start = size.height + height
        let end = screenTop - height / 2 - 12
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

/// 把字拖到照片上后停在那张照片上。没拖到照片上会弹回，不算答错。
struct DeliverBoard: View {
    let glyph: String
    let choices: [ReviewChoice]
    let failedID: String?
    let succeededID: String?
    let locked: Bool
    var onAnswering: (Bool) -> Void = { _ in }
    var onFinish: (ReviewChoice) -> Void

    @State private var dragOffset: CGSize = .zero
    @State private var frames: [String: CGRect] = [:]
    @State private var tokenRest: CGRect = .zero
    @State private var didLift = false

    var body: some View {
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            let side = 206 * scale
            ZStack(alignment: .top) {
                HStack(spacing: 62 * scale) {
                    ForEach(choices) { choice in
                        photoTarget(choice, side: side, scale: scale)
                    }
                }
                .padding(.top, 501 * scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

                Color.clear
                    .frame(width: side, height: side)
                    .overlay {
                        GeometryReader { proxy in
                            Color.clear.preference(
                                key: DeliverTokenFrameKey.self,
                                value: proxy.frame(in: .named("deliver"))
                            )
                        }
                    }
                    .padding(.top, 43 * scale)
                    .frame(maxWidth: .infinity, alignment: .top)

                token(side: side, scale: scale)
                    .padding(.top, 43 * scale)
                    .frame(maxWidth: .infinity, alignment: .top)
                    .zIndex(2)
            }
            .coordinateSpace(name: "deliver")
        }
        .onPreferenceChange(DeliverFramesKey.self) { frames = $0 }
        .onPreferenceChange(DeliverTokenFrameKey.self) { tokenRest = $0 }
    }

    private func token(side: CGFloat, scale: CGFloat) -> some View {
        let settled = failedID != nil || succeededID != nil
        let fill: Color = {
            if succeededID != nil { return Self.markGreen.opacity(0.72) }
            if failedID != nil { return Self.markRed.opacity(0.72) }
            return .white
        }()
        return ZStack {
            Text(glyph)
                .font(.system(size: 104 * scale, weight: .bold))
                .foregroundStyle(.black)
            if succeededID != nil {
                Image(systemName: "checkmark")
                    .font(.system(size: 96 * scale, weight: .bold))
                    .foregroundStyle(.white)
            } else if failedID != nil {
                Image(systemName: "xmark")
                    .font(.system(size: 96 * scale, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: side, height: side)
        .background(fill, in: RoundedRectangle(cornerRadius: 28 * scale, style: .continuous))
        .overlay {
            if !settled {
                RoundedRectangle(cornerRadius: 28 * scale, style: .continuous)
                    .strokeBorder(AppTheme.hanzi, lineWidth: 8 * scale)
            }
        }
        .shadow(color: .black.opacity(settled ? 0 : 0.12), radius: 10, y: 6)
        .offset(dragOffset)
        .gesture(
            DragGesture(coordinateSpace: .named("deliver"))
                .onChanged { value in
                    guard !locked else { return }
                    if !didLift, value.translation != .zero {
                        didLift = true
                        onAnswering(true)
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

    private func photoTarget(_ choice: ReviewChoice, side: CGFloat, scale: CGFloat) -> some View {
        let showCorrectPlain = failedID != nil && choice.isCorrect && choice.id != failedID
        return ZStack {
            photoFace(choice, side: side)
            if showCorrectPlain {
                Self.markGreen.opacity(0.72)
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 28 * scale, style: .continuous))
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
                .frame(width: side, height: side)
        } else {
            AppTheme.card.frame(width: side, height: side)
        }
    }

    private static let markGreen = Color(red: 114.0 / 255, green: 185.0 / 255, blue: 99.0 / 255)
    private static let markRed = Color(red: 208.0 / 255, green: 77.0 / 255, blue: 61.0 / 255)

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
