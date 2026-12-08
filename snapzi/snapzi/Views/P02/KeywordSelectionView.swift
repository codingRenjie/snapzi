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
                VStack(spacing: 0) {
                    Color.clear.frame(height: top + diameter + 16 * scale)
                    keywordBody
                }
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
    private var keywordBody: some View {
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
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 16)], spacing: 16) {
                    ForEach(pickableKeywords) { entry in
                        KeywordTile(entry: entry, isSelected: selected?.char == entry.char) {
                            SpeechService.shared.speak(entry.char, screen: .keyword)
                            selected = entry
                        }
                    }
                }
                .padding(24)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct KeywordTile: View {
    let entry: KeywordEntry
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 12) {
                Text(entry.char)
                    .font(.system(size: 56, weight: .bold))
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(entry.relatedWords.prefix(4), id: \.self) { word in
                        Text(word).font(.subheadline)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 108, alignment: .leading)
            .foregroundStyle(.black)
            .background(isSelected ? AppTheme.hanzi : Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(AppTheme.hanzi, lineWidth: 3)
            )
        }
        .buttonStyle(.plain)
    }
}
