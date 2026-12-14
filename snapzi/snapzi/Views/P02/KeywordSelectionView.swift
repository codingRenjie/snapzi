import SwiftUI
import SwiftData

struct KeywordSelectionView: View {
    @Environment(\.modelContext) private var modelContext
    @Binding var path: NavigationPath
    @State private var selected: KeywordEntry?
    @State private var showNeedPickAlert = false

    @Query(sort: \LearnedCharacter.character) private var learnedRecords: [LearnedCharacter]

    private let catalog = KeywordCatalog.shared

    private var pickableKeywords: [KeywordEntry] {
        catalog.keywords.filter { entry in
            guard let record = learnedRecords.first(where: { $0.character == entry.char }) else {
                return true
            }
            return !record.fullyMastered
        }
    }

    var body: some View {
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            let diameter = SnapZiCanvas.CornerButton.diameter * scale
            let top = SnapZiCanvas.CornerButton.top * scale
            let edge = SnapZiCanvas.CornerButton.edge * scale
            ZStack(alignment: .top) {
                keywordBody(scale: scale)
                HStack {
                    SnapZiCircleButton(assetName: "IconHome", size: diameter, accessibilityTitle: "首页") {
                        path = NavigationPath()
                    }
                    Spacer()
                    SnapZiCircleButton(
                        assetName: "IconCorrect",
                        size: diameter,
                        disabled: selected == nil,
                        accessibilityTitle: "确认"
                    ) {
                        guard let selected else {
                            showNeedPickAlert = true
                            return
                        }
                        path.append(SnapZiRoute.characterHub(selected.char))
                    }
                }
                .padding(.top, top)
                .padding(.horizontal, edge)
            }
        }
        .ignoresSafeArea()
        .background(AppTheme.paper.ignoresSafeArea())
        .navigationBarHidden(true)
        .onDisappear {
            SpeechService.shared.stop(screen: .keyword)
        }
        .alert("请先选一个汉字", isPresented: $showNeedPickAlert) {
            Button("好", role: .cancel) {
                FeedbackSound.shared.playTap()
            }
        }
    }

    @ViewBuilder
    private func keywordBody(scale: CGFloat) -> some View {
        if pickableKeywords.isEmpty {
            VStack(spacing: 12) {
                Spacer()
                Text("暂时没有可新学的字")
                    .font(.title2)
                Text("已完成三段练习的字可以在首页「复习」里巩固。")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let columns = Array(
                repeating: GridItem(.fixed(260 * scale), spacing: 16 * scale),
                count: 4
            )
            ScrollView {
                LazyVGrid(columns: columns, spacing: 12 * scale) {
                    ForEach(pickableKeywords) { entry in
                        KeywordTile(entry: entry, isSelected: selected?.char == entry.char, scale: scale) {
                            SpeechService.shared.speak(entry.char, screen: .keyword)
                            selected = entry
                        }
                    }
                }
                .padding(.top, 176 * scale)
                .padding(.leading, 55 * scale)
                .padding(.bottom, 24 * scale)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct KeywordTile: View {
    let entry: KeywordEntry
    let isSelected: Bool
    let scale: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 12 * scale) {
                Text(entry.char)
                    .font(.system(size: 56 * scale, weight: .bold))
                    .foregroundStyle(isSelected ? Color.white : Color.black)
                    .frame(width: 72 * scale)
                VStack(alignment: .leading, spacing: 4 * scale) {
                    ForEach(entry.relatedWords.prefix(4), id: \.self) { word in
                        Text(word)
                            .font(.system(size: 22 * scale))
                            .foregroundStyle(isSelected ? Color.white : Color(white: 0.45))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16 * scale)
            .frame(width: 260 * scale, height: 176 * scale, alignment: .leading)
            .background(isSelected ? AppTheme.hanzi : Color.white, in: RoundedRectangle(cornerRadius: 28 * scale, style: .continuous))
            .overlay {
                if !isSelected {
                    RoundedRectangle(cornerRadius: 28 * scale, style: .continuous)
                        .strokeBorder(AppTheme.hanzi, lineWidth: 8 * scale)
                }
            }
        }
        .buttonStyle(.plain)
    }
}
