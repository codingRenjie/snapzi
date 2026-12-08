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
        HStack(spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                AppTheme.mascot
                VStack(alignment: .leading, spacing: 18) {
                    Text("描述想要的图片...")
                        .font(.system(size: 34, weight: .black))
                        .foregroundStyle(.black)
                    TextEditor(text: $prompt)
                        .font(.title3)
                        .foregroundStyle(.black)
                        .scrollContentBackground(.hidden)
                        .padding(12)
                        .frame(minHeight: 150, maxHeight: 220)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    if let notice {
                        Text(notice)
                            .font(.title3.bold())
                            .foregroundStyle(.black)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: 16) {
                        SnapZiPillButton(
                            title: listening ? "说完了" : "语音",
                            assetName: listening ? "IconVoice" : "IconMic",
                            color: listening ? AppTheme.orangeDark : AppTheme.button
                        ) {
                            toggleVoice()
                        }
                        SnapZiPillButton(title: "生成", assetName: "IconSparkles", disabled: !canGenerate) {
                            generate()
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(32)
                .padding(.bottom, keyboardOverlap)
                PaipaiSlot(pose: "loading")
                    .frame(width: 150, height: 120)
                    .padding(.leading, 20)
                    .padding(.bottom, 16)
                    .opacity(keyboardOverlap > 0 ? 0 : 1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            ZStack {
                AppTheme.paper
                VStack(spacing: 28) {
                    SnapZiCircleButton(assetName: "IconWrong", size: 84, accessibilityTitle: "取消") {
                        stopVoice()
                        onHub()
                    }
                    SnapZiCircleButton(assetName: "IconCamera", size: 84, accessibilityTitle: "拍照") {
                        stopVoice()
                        onClose()
                    }
                    SnapZiCircleButton(assetName: "IconSparkles", size: 84, disabled: true, accessibilityTitle: "生成") {}
                }
            }
            .frame(width: 168)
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
        VStack(spacing: 0) {
            ZStack {
                AppTheme.paper
                VStack(spacing: 16) {
                    Text("拍拍正在努力画图...")
                        .font(.system(size: 32, weight: .black))
                        .foregroundStyle(.black)
                    PaipaiSlot(pose: "stumble")
                        .frame(width: 220, height: 160)
                    Text("跟小恐龙玩一会吧")
                        .font(.title2.bold())
                        .foregroundStyle(.black)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .topLeading) {
                SnapZiCircleButton(assetName: "IconBack", size: 72, accessibilityTitle: "返回") {
                    cancelGenerate()
                }
                .padding(.top, 20)
                .padding(.leading, 24)
            }

            ZStack {
                AppTheme.mascot
                DinoWaitGame()
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .padding(.horizontal, 28)
                    .padding(.vertical, 16)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 250)
        }
        .ignoresSafeArea()
    }

    private var canGenerate: Bool {
        !generating && !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func toggleVoice() {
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
