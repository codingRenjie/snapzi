import SwiftUI
import SwiftData

struct PhotoWordLinkView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(CaptureFlowStore.self) private var captureStore
    @Binding var path: NavigationPath
    let character: String

    @State private var pickerWord: String = ""
    @State private var customWord: String = ""
    @State private var keyboardOverlap: CGFloat = 0
    @FocusState private var customWordFocused: Bool

    var body: some View {
        let saved = CharacterProgressStore.photos(for: character, in: modelContext)
        let suggested = captureStore.suggestedWords.isEmpty
            ? (KeywordCatalog.shared.entry(for: character)?.relatedWords ?? [])
            : captureStore.suggestedWords
        let spoken = spokenChoices()
        let pickerOptions = pickerOptions(from: suggested).filter { !spoken.contains($0) }

        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            let keyboardUp = keyboardOverlap > 0
            let photoSide: CGFloat = 459
            let photoTop: CGFloat = 48
            let button = SnapZiCanvas.SideRail.diameter
            let buttonColumn = button * 2 + SnapZiCanvas.SideRail.gap
            let keyboardTop = geo.size.height - keyboardOverlap
            let buttonTop = keyboardUp
                ? min(SnapZiCanvas.SideRail.top, max(16, (keyboardTop - 12) / scale - buttonColumn))
                : SnapZiCanvas.SideRail.top
            let photoHeight = keyboardUp
                ? min(photoSide, max(96, (keyboardTop - 12) / scale - photoTop - 16 - SnapZiCanvas.Pill.height))
                : photoSide

            ZStack(alignment: .topLeading) {
                AppTheme.paper
                    .contentShape(Rectangle())
                    .onTapGesture { customWordFocused = false }

                HStack(alignment: .top, spacing: 40 * scale) {
                    Group {
                        if saved.isEmpty {
                            Color.clear
                        } else {
                            ScrollView(showsIndicators: false) {
                                VStack(spacing: 8 * scale) {
                                    ForEach(saved, id: \.relativePath) { photo in
                                        Button {
                                            FeedbackSound.shared.playTap()
                                            customWordFocused = false
                                            pickerWord = photo.wordPhrase
                                            customWord = ""
                                        } label: {
                                            thumbnail(photo.relativePath, scale: scale)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                    .frame(width: 128 * scale)

                    VStack(spacing: 16 * scale) {
                        linkedPreview(side: photoSide * scale, height: photoHeight * scale)
                            .onTapGesture { customWordFocused = false }
                        if !keyboardUp {
                            wordChoices(spoken: spoken, options: pickerOptions, scale: scale)
                        }
                        customWordField(scale: scale)
                    }
                    .frame(width: photoSide * scale)

                    Spacer(minLength: 0)
                }
                .padding(.leading, 56 * scale)
                .padding(.top, photoTop * scale)
            }
            .overlay(alignment: .topTrailing) {
                VStack(spacing: SnapZiCanvas.SideRail.gap * scale) {
                    SnapZiCircleButton(assetName: "IconBack", size: button * scale, accessibilityTitle: "返回") {
                        customWordFocused = false
                        path.removeLast()
                    }
                    SnapZiCircleButton(
                        assetName: "IconCorrect",
                        size: button * scale,
                        disabled: resolvedWordPhrase.isEmpty,
                        accessibilityTitle: "确认"
                    ) {
                        customWordFocused = false
                        saveLinkedPhoto()
                    }
                }
                .padding(.trailing, SnapZiCanvas.SideRail.buttonTrailing * scale)
                .offset(y: buttonTop * scale)
            }
        }
        .ignoresSafeArea()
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
        }
    }

    private func thumbnail(_ path: String, scale: CGFloat) -> some View {
        Group {
            if let ui = PhotoStorage.load(relativePath: path) {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 128 * scale, height: 128 * scale)
                    .clipShape(RoundedRectangle(cornerRadius: 16 * scale, style: .continuous))
            }
        }
    }

    private func wordChoices(spoken: [String], options: [String], scale: CGFloat) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12 * scale) {
                Spacer(minLength: 0)
                if !spoken.isEmpty {
                    Text("刚说的")
                        .font(.system(size: 22 * scale, weight: .bold))
                        .foregroundStyle(.black)
                    ForEach(spoken, id: \.self) { word in
                        wordChip(word, scale: scale)
                    }
                }
                ForEach(options, id: \.self) { word in
                    wordChip(word, scale: scale)
                }
                Spacer(minLength: 0)
            }
            .frame(minWidth: 459 * scale)
        }
    }

    private func wordChip(_ word: String, scale: CGFloat) -> some View {
        let selected = customWord.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && pickerWord == word
        return Button {
            FeedbackSound.shared.playTap()
            customWordFocused = false
            pickerWord = word
            customWord = ""
        } label: {
            Text(word)
                .font(.system(size: 28 * scale, weight: .bold))
                .foregroundStyle(selected ? Color.white : Color.black)
                .padding(.horizontal, 16 * scale)
                .frame(height: 64 * scale)
                .background(selected ? AppTheme.hanzi : Color.white, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(AppTheme.hanzi, lineWidth: selected ? 0 : 4 * scale)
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
    private func linkedPreview(side: CGFloat, height: CGFloat) -> some View {
        if let image = captureStore.squareImage {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: side, height: height, alignment: .top)
                .clipShape(RoundedRectangle(cornerRadius: min(side, height) * 50 / 459, style: .continuous))
        }
    }

    private func keyboardOverlapHeight(for frame: CGRect) -> CGFloat {
        let screen = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }?
            .screen.bounds ?? CGRect(origin: .zero, size: CGSize(width: 0, height: frame.maxY))
        guard frame.maxY >= screen.maxY - 20 else { return 0 }
        return max(0, screen.maxY - frame.minY)
    }

    private func customWordField(scale: CGFloat) -> some View {
        let height = SnapZiCanvas.Pill.height * scale
        let icon = SnapZiCanvas.Pill.icon * scale
        return ZStack {
            Capsule().fill(AppTheme.button)
            TextField(
                "",
                text: $customWord,
                prompt: Text("自己输入").foregroundStyle(.white.opacity(0.9))
            )
            .focused($customWordFocused)
            .font(.system(size: SnapZiCanvas.Pill.font * scale, weight: .bold))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, height / 2)
            Image("IconInput")
                .resizable()
                .scaledToFit()
                .frame(width: icon, height: icon)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, (height - icon) / 2)
                .allowsHitTesting(false)
        }
        .frame(width: SnapZiCanvas.Pill.width * scale, height: height)
        .contentShape(Capsule())
        .onTapGesture {
            if !customWordFocused {
                FeedbackSound.shared.playTap()
            }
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
