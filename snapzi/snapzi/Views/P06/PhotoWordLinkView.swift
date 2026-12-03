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
    @State private var keyboardOverlap: CGFloat = 0
    @FocusState private var customWordFocused: Bool

    var body: some View {
        let saved = CharacterProgressStore.photos(for: character, in: modelContext)
        let suggested = captureStore.suggestedWords.isEmpty
            ? (KeywordCatalog.shared.entry(for: character)?.relatedWords ?? [])
            : captureStore.suggestedWords
        let spoken = spokenChoices()
        let pickerOptions = pickerOptions(from: suggested).filter { !spoken.contains($0) }
        let hasChoices = !spoken.isEmpty || !pickerOptions.isEmpty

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

                GeometryReader { geo in
                    let layout = typingLayout(height: geo.size.height, hasChips: hasChoices)
                    VStack(spacing: 12) {
                        linkedPreview(side: layout.photo)
                        Text("选推荐词或自己输入")
                            .font(.headline)
                            .foregroundStyle(.black)
                        if layout.showChips {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 12) {
                                    if !spoken.isEmpty {
                                        Text("刚说的")
                                            .font(.subheadline.bold())
                                            .foregroundStyle(.black)
                                        ForEach(spoken, id: \.self) { word in
                                            wordChip(word, fromSentence: true)
                                        }
                                    }
                                    ForEach(pickerOptions, id: \.self) { word in
                                        wordChip(word)
                                    }
                                }
                                .padding(.horizontal, 4)
                                .padding(.vertical, 6)
                            }
                            .frame(maxWidth: 520)
                        }
                        customWordField
                    }
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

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
            .padding(.bottom, keyboardOverlap)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .navigationBarHidden(true)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            guard
                let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
                let duration = note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double
            else { return }
            let overlap = keyboardOverlapHeight(for: frame)
            withAnimation(.easeOut(duration: duration)) {
                keyboardOverlap = overlap
            }
        }
        .onAppear {
            KeyboardWarmup.prewarmIfNeeded()
            if pickerWord.isEmpty {
                pickerWord = pickerOptions.first ?? ""
            }
        }
    }

    private func wordChip(_ word: String, fromSentence: Bool = false) -> some View {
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
                        .strokeBorder(
                            selected || fromSentence ? AppTheme.orange : Color.black.opacity(0.12),
                            lineWidth: selected || fromSentence ? 2.5 : 1
                        )
                )
        }
        .buttonStyle(.plain)
    }

    /// 生图那句话里，紧挨着这个字、以这个字收尾的两到四个字。不自动选中。
    private func spokenChoices() -> [String] {
        guard captureStore.imageIsGenerated, character.count == 1, let target = character.first else { return [] }
        let stops: Set<Character> = [
            "的", "了", "在", "和", "与", "把", "被", "从", "着", "过", "就", "都", "而", "也", "又",
            "这", "那", "很", "是", "吗", "呢", "吧", "啊", "呀", "到", "跟", "让", "给", "对", "会",
            "能", "要", "不", "没", "有", "个", "只", "条", "张", "为", "以", "或", "但", "一"
        ]
        let suffixes: Set<Character> = ["们", "子", "儿"]
        let chars = Array(captureStore.aiPrompt)
        var found: [String] = []
        for index in chars.indices where chars[index] == target {
            var start = index
            var taken = 0
            while start > 0, taken < 3 {
                let previous = chars[start - 1]
                guard previous.unicodeScalars.count == 1,
                      let scalar = previous.unicodeScalars.first,
                      (0x4E00...0x9FFF).contains(scalar.value),
                      !stops.contains(previous) else { break }
                start -= 1
                taken += 1
            }
            var end = index
            if end + 1 < chars.count, suffixes.contains(chars[end + 1]) {
                end += 1
            }
            let word = String(chars[start...end])
            guard word.count >= 2, word.count <= 4, !found.contains(word) else { continue }
            found.append(word)
            if found.count == 3 { break }
        }
        return found
    }

    @ViewBuilder
    private func linkedPreview(side: CGFloat) -> some View {
        if let image = captureStore.squareImage {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: side, height: side)
                .clipShape(RoundedRectangle(cornerRadius: 16))
        } else if let previewPath, let ui = PhotoStorage.load(relativePath: previewPath) {
            Image(uiImage: ui)
                .resizable()
                .scaledToFill()
                .frame(width: side, height: side)
                .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }

    /// 键盘升起后，照片让出位置，输入框留在键盘上方。
    private func typingLayout(height: CGFloat, hasChips: Bool) -> (photo: CGFloat, showChips: Bool) {
        let label: CGFloat = 28
        let field: CGFloat = 72
        let chips: CGFloat = 64
        let spacing: CGFloat = 12
        let gaps = spacing * (hasChips ? 3 : 2)
        let room = height - label - field - gaps
        if hasChips, room - chips >= 150 {
            return (min(360, room - chips), true)
        }
        return (min(360, max(96, room)), false)
    }

    private func keyboardOverlapHeight(for frame: CGRect) -> CGFloat {
        let screen = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }?
            .screen.bounds ?? CGRect(origin: .zero, size: CGSize(width: 0, height: frame.maxY))
        guard frame.maxY >= screen.maxY - 20 else { return 0 }
        return max(0, screen.maxY - frame.minY)
    }

    private var customWordField: some View {
        TextField(
            "",
            text: $customWord,
            prompt: Text("自己输入，如：玻璃门").foregroundStyle(.white.opacity(0.85))
        )
        .focused($customWordFocused)
        .font(.title.bold())
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .frame(maxWidth: 520, minHeight: 64)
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
