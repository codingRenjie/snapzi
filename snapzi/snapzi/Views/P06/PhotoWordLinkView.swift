import SwiftUI
import SwiftData

struct PhotoWordLinkView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(CaptureFlowStore.self) private var captureStore
    @Binding var path: NavigationPath
    let character: String

    @State private var pickerWord: String = ""
    @State private var customWord: String = ""
    @State private var previewPath: String?
    @FocusState private var customWordFocused: Bool

    var body: some View {
        let saved = CharacterProgressStore.photos(for: character, in: modelContext)
        let suggested = captureStore.suggestedWords.isEmpty
            ? (KeywordCatalog.shared.entry(for: character)?.relatedWords ?? [])
            : captureStore.suggestedWords
        let pickerOptions = pickerOptions(from: suggested)

        ZStack {
            AppTheme.sky.ignoresSafeArea()
            HStack(spacing: 20) {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(saved, id: \.relativePath) { photo in
                            Button {
                                FeedbackSound.shared.playTap()
                                previewPath = photo.relativePath
                                pickerWord = photo.wordPhrase
                                customWord = ""
                            } label: {
                                PhotoTile(relativePath: photo.relativePath, label: photo.wordPhrase)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(width: 160)

                VStack(spacing: 16) {
                    if let image = captureStore.squareImage {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 360, height: 360)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    } else if let previewPath, let ui = PhotoStorage.load(relativePath: previewPath) {
                        Image(uiImage: ui)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 360, height: 360)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    }

                    Text("选推荐词或自己输入")
                        .font(.headline)
                        .foregroundStyle(.black)

                    if !pickerOptions.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(pickerOptions, id: \.self) { word in
                                    wordChip(word)
                                }
                            }
                            .padding(.horizontal, 4)
                            .padding(.vertical, 6)
                        }
                        .frame(maxWidth: 420)
                    }

                    customWordField
                }

                VStack(spacing: 32) {
                    SnapZiCircleButton(systemName: "arrow.left", size: 78, accessibilityTitle: "返回") {
                        path.removeLast()
                    }
                    SnapZiCircleButton(systemName: "checkmark", size: 132, accessibilityTitle: "确认") {
                        saveLinkedPhoto()
                    }
                }
                .frame(maxHeight: .infinity)
                .padding(.trailing, 36)
            }
            .padding(24)
        }
        .navigationBarHidden(true)
        .onAppear {
            KeyboardWarmup.prewarmIfNeeded()
            if pickerWord.isEmpty {
                pickerWord = pickerOptions.first ?? ""
            }
        }
    }

    private func wordChip(_ word: String) -> some View {
        let selected = customWord.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && pickerWord == word
        return Button {
            FeedbackSound.shared.playTap()
            pickerWord = word
            customWord = ""
        } label: {
            Text(word)
                .font(.title3.bold())
                .foregroundStyle(.black)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(selected ? AppTheme.orange.opacity(0.35) : Color.white)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(selected ? AppTheme.orange : Color.black.opacity(0.12), lineWidth: selected ? 2.5 : 1)
                )
        }
        .buttonStyle(.plain)
    }

    private var customWordField: some View {
        TextField(
            "",
            text: $customWord,
            prompt: Text("自己输入，如：玻璃门").foregroundStyle(.white.opacity(0.85))
        )
        .focused($customWordFocused)
        .font(.title3.bold())
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: 420)
        .background(AppTheme.orange, in: RoundedRectangle(cornerRadius: 14))
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .onTapGesture {
            FeedbackSound.shared.playTap()
            customWordFocused = true
        }
        .onChange(of: customWord) { _, newValue in
            if !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pickerWord = ""
            }
        }
    }

    /// 只推荐词语，不把单字「本字」放进候选。
    private func pickerOptions(from suggested: [String]) -> [String] {
        suggested
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0 != character }
    }

    private var resolvedWordPhrase: String {
        let typed = customWord.trimmingCharacters(in: .whitespacesAndNewlines)
        if !typed.isEmpty { return typed }
        return pickerWord.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func saveLinkedPhoto() {
        guard let image = captureStore.squareImage else { return }
        let phrase = resolvedWordPhrase
        guard !phrase.isEmpty else { return }

        do {
            let path = try PhotoStorage.save(image)
            let photo = CapturedWordPhoto(
                keywordCharacter: character,
                wordPhrase: phrase,
                relativePath: path
            )
            modelContext.insert(photo)
            CharacterProgressStore.resetPracticeAfterNewPhoto(for: character, in: modelContext)
            try modelContext.save()
            captureStore.squareImage = nil
            captureStore.sourceImage = nil
            captureStore.appliedCrop = nil
            NotificationCenter.default.post(name: .snapziPhotosDidUpdate, object: character)
            popToHub()
        } catch {
            print("[SnapZi] save photo failed: \(error)")
        }
    }

    private func popToHub() {
        for _ in 0..<3 where !path.isEmpty {
            path.removeLast()
        }
    }
}

extension Notification.Name {
    static let snapziPhotosDidUpdate = Notification.Name("snapziPhotosDidUpdate")
}
