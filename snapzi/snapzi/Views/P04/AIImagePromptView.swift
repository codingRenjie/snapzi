import SwiftUI

struct AIImagePromptView: View {
    @Binding var prompt: String
    var onImage: (UIImage) -> Void
    var onClose: () -> Void
    var onHub: () -> Void

    @State private var listening = false
    @State private var generating = false
    @State private var notice: String?
    @State private var listenGeneration = 0
    @State private var generateGeneration = 0
    @State private var keyboardOverlap: CGFloat = 0
    @FocusState private var promptFocused: Bool

    var body: some View {
        Group {
            if generating {
                waitPage
            } else {
                promptPage
            }
        }
        .onDisappear {
            stopVoice()
        }
    }

    private var promptPage: some View {
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            let button = SnapZiCanvas.SideRail.diameter * scale
            let keyboardUp = keyboardOverlap > 0
            let topPad = (keyboardUp ? 16 : 100) * scale
            let titleGap = (keyboardUp ? 12 : 42) * scale
            let buttonGap = (keyboardUp ? 12 : 31) * scale
            let buttonRow = SnapZiCanvas.Pill.height * scale
            let reserved = topPad + 48 * scale + titleGap + buttonGap + buttonRow + (notice == nil ? 0 : 36 * scale)
            let fieldHeight = keyboardUp
                ? max(44 * scale, geo.size.height - keyboardOverlap - reserved - 12 * scale)
                : 292 * scale
            ZStack(alignment: .topLeading) {
                AppTheme.paper
                    .contentShape(Rectangle())
                    .onTapGesture { promptFocused = false }
                VStack(alignment: .leading, spacing: 0) {
                    Color.clear.frame(height: topPad)
                    Text("描述想要的图片...")
                        .font(.system(size: 40 * scale, weight: .bold))
                        .foregroundStyle(Color(red: 96.0 / 255, green: 81.0 / 255, blue: 67.0 / 255))
                        .onTapGesture { promptFocused = false }
                    Color.clear.frame(height: titleGap)
                    TextEditor(text: $prompt)
                        .font(.system(size: 28 * scale))
                        .foregroundStyle(.black)
                        .scrollContentBackground(.hidden)
                        .padding(16 * scale)
                        .frame(width: 786 * scale, height: fieldHeight)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 20 * scale, style: .continuous))
                        .focused($promptFocused)
                    if let notice {
                        Text(notice)
                            .font(.system(size: 22 * scale, weight: .bold))
                            .foregroundStyle(.black)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 8 * scale)
                    }
                    Color.clear.frame(height: buttonGap)
                    HStack(spacing: 57 * scale) {
                        SnapZiPillButton(
                            title: listening ? "说完了" : "语音",
                            assetName: listening ? "IconVoice" : "IconMic",
                            color: listening ? AppTheme.orangeDark : AppTheme.button,
                            width: SnapZiCanvas.Pill.width * scale,
                            height: SnapZiCanvas.Pill.height * scale,
                            iconSide: SnapZiCanvas.Pill.icon * scale,
                            fontSize: SnapZiCanvas.Pill.font * scale
                        ) {
                            toggleVoice()
                        }
                        SnapZiPillButton(
                            title: "生成",
                            assetName: "IconSparkles",
                            disabled: !canGenerate,
                            width: SnapZiCanvas.Pill.width * scale,
                            height: SnapZiCanvas.Pill.height * scale,
                            iconSide: SnapZiCanvas.Pill.icon * scale,
                            fontSize: SnapZiCanvas.Pill.font * scale
                        ) {
                            generate()
                        }
                    }
                }
                .padding(.leading, 80 * scale)
                .padding(.bottom, keyboardOverlap)

                VStack(spacing: 55 * scale) {
                    SnapZiCircleButton(assetName: "IconWrong", size: button, accessibilityTitle: "取消") {
                        stopVoice()
                        onHub()
                    }
                    SnapZiCircleButton(assetName: "IconCamera", size: button, iconInset: 0.15, accessibilityTitle: "拍照") {
                        stopVoice()
                        onClose()
                    }
                    SnapZiCircleButton(
                        assetName: "IconSparkles",
                        size: button,
                        color: Color(white: 0.74),
                        accessibilityTitle: "生成",
                        playsTap: false
                    ) {}
                    .allowsHitTesting(false)
                }
                .padding(.top, 134 * scale)
                .padding(.trailing, 69 * scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
        .ignoresSafeArea()
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            guard
                let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
                let duration = note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double
            else { return }
            let screen = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .first { $0.activationState == .foregroundActive }?
                .screen.bounds ?? .zero
            let overlap = frame.maxY >= screen.maxY - 20 ? max(0, screen.maxY - frame.minY) : 0
            withAnimation(.easeOut(duration: duration)) {
                keyboardOverlap = overlap
            }
        }
    }

    private var waitPage: some View {
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            let cardShape = RoundedRectangle(cornerRadius: 20 * scale, style: .continuous)
            ZStack(alignment: .topLeading) {
                AppTheme.paper

                Circle()
                    .fill(AppTheme.mascot)
                    .frame(width: 244 * scale, height: 244 * scale)
                    .offset(x: 403 * scale, y: 189 * scale)

                DrawingPaipai(scale: scale)

                Text("拍拍正在努力画图...")
                    .font(.system(size: 30 * scale, weight: .bold))
                    .foregroundStyle(Color(red: 96.0 / 255, green: 81.0 / 255, blue: 67.0 / 255))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 88 * scale)

                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    DinoWaitGame()
                        .frame(maxWidth: .infinity)
                        .frame(height: 261 * scale)
                        .background(Color(red: 246.0 / 255, green: 246.0 / 255, blue: 246.0 / 255), in: cardShape)
                        .clipShape(cardShape)
                        .overlay(cardShape.strokeBorder(Color(red: 244.0 / 255, green: 202.0 / 255, blue: 90.0 / 255), lineWidth: 3 * scale))
                        .padding(.leading, 20 * scale)
                        .padding(.trailing, 21 * scale)
                        .padding(.bottom, 29 * scale)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .overlay(alignment: .topLeading) {
                SnapZiCircleButton(assetName: "IconBack", size: 100 * scale, accessibilityTitle: "返回") {
                    cancelGenerate()
                }
                .padding(.top, 26 * scale)
                .padding(.leading, 33 * scale)
            }
        }
        .ignoresSafeArea()
    }

    private var canGenerate: Bool {
        !generating && !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func toggleVoice() {
        promptFocused = false
        if listening {
            stopVoice()
            return
        }
        notice = nil
        prompt = ""
        listening = true
        listenGeneration += 1
        let generation = listenGeneration
        Task {
            let allowed = await SpeechRecognitionService.shared.requestAuthorization()
            guard generation == listenGeneration else { return }
            guard allowed else {
                listening = false
                notice = "这次没有听清，可以改成打字。"
                return
            }
            do {
                try await SpeechRecognitionService.shared.startListening(
                    onPartial: { text in
                        guard generation == listenGeneration else { return }
                        prompt = text
                    },
                    onFinish: { text in
                        guard generation == listenGeneration else { return }
                        if !text.isEmpty { prompt = text }
                        listening = false
                    }
                )
            } catch {
                guard generation == listenGeneration else { return }
                listening = false
                notice = "这次没有听清，可以改成打字。"
            }
        }
    }

    private func stopVoice() {
        listenGeneration += 1
        listening = false
        SpeechRecognitionService.shared.stopListening()
    }

    private func cancelGenerate() {
        generateGeneration += 1
        generating = false
    }

    private func generate() {
        promptFocused = false
        let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        stopVoice()
        generating = true
        notice = nil
        generateGeneration += 1
        let generation = generateGeneration
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        Task {
            await SpeechRecognitionService.shared.awaitCaptureIdle()
            do {
                let image = try await AIImageClient.generate(description: text)
                guard generation == generateGeneration else { return }
                generating = false
                onImage(image)
            } catch let error as AIImageError {
                guard generation == generateGeneration else { return }
                generating = false
                notice = message(for: error)
            } catch {
                guard generation == generateGeneration else { return }
                generating = false
                notice = "这次没有生成。可以改一改再试。"
            }
        }
    }

    private func message(for error: AIImageError) -> String {
        switch error {
        case .missingKey:
            return "这次没有生成。请先在项目的 .env 里填写 OPENAI_API_KEY，然后重新编译。"
        case .unsuitable:
            return "这次没有生成。这句话生成的画面没通过检查，可以换一种说法。"
        case .quota:
            return "这次没有生成。体验额度用完了，或已达到用量上限。请到火山方舟开通这个模型，或提高用量上限。"
        case .busy:
            return "这次没有生成。请求太频繁，等一会儿再试。"
        case .failed:
            return "这次没有生成。可以改一改再试。"
        }
    }
}

/// 2-3 等待时：拍拍停在原地，身体绕自己的中心轻轻左右转。
private struct DrawingPaipai: View {
    var scale: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turned = false

    var body: some View {
        PaipaiSlot(pose: "stumble")
            .frame(width: 240 * scale, height: 236 * scale)
            .rotationEffect(.degrees(turned ? 6 : -6), anchor: UnitPoint(x: 0.5, y: 0.52))
            .offset(x: 508 * scale, y: 198 * scale)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                    turned = true
                }
            }
    }
}
