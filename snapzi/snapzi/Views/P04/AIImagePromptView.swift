import SwiftUI

struct AIImagePromptView: View {
    @Binding var prompt: String
    var onImage: (UIImage) -> Void
    var onClose: () -> Void

    @State private var listening = false
    @State private var generating = false
    @State private var notice: String?
    @State private var listenGeneration = 0

    var body: some View {
        ZStack {
            Color.black.opacity(generating ? 0.72 : 0.45)
                .ignoresSafeArea()
            if generating {
                DinoWaitGame()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                dialog
            }
        }
        .onDisappear {
            stopVoice()
        }
    }

    private var dialog: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("描述想要的照片")
                    .font(.title.bold())
                Spacer()
                SnapZiCircleButton(systemName: "xmark", size: 56, accessibilityTitle: "关闭") {
                    stopVoice()
                    onClose()
                }
            }

            TextEditor(text: $prompt)
                .font(.title3)
                .foregroundStyle(.black)
                .scrollContentBackground(.hidden)
                .padding(12)
                .frame(minHeight: 140, maxHeight: 200)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 16))

            if let notice {
                Text(notice)
                    .font(.title3.bold())
                    .foregroundStyle(.black)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
            }

            HStack(spacing: 16) {
                Button {
                    toggleVoice()
                } label: {
                    Label(listening ? "说完了" : "语音", systemImage: listening ? "waveform" : "mic.fill")
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .background(listening ? AppTheme.orangeDark : AppTheme.orange, in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(RaisedPressButtonStyle())

                Button {
                    generate()
                } label: {
                    Text("生成")
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .background(
                            canGenerate ? AppTheme.orange : Color.gray.opacity(0.45),
                            in: RoundedRectangle(cornerRadius: 16)
                        )
                }
                .buttonStyle(RaisedPressButtonStyle())
                .disabled(!canGenerate)
            }
        }
        .padding(24)
        .frame(maxWidth: 640)
        .background(AppTheme.sky, in: RoundedRectangle(cornerRadius: 28))
        .padding(32)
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

    private func generate() {
        let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        stopVoice()
        generating = true
        notice = nil
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        Task {
            await SpeechRecognitionService.shared.awaitCaptureIdle()
            do {
                let image = try await AIImageClient.generate(description: text)
                generating = false
                onImage(image)
            } catch let error as AIImageError {
                generating = false
                notice = message(for: error)
            } catch {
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

