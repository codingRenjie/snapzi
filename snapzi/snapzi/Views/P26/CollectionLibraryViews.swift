import SwiftUI
import SwiftData

struct CharacterLibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @Binding var path: NavigationPath
    @State private var selected: String?
    @State private var showNeedPickAlert = false

    var body: some View {
        let mastered = CharacterProgressStore.masteredCharacters(in: modelContext)
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            let yellowWidth = geo.size.width * SnapZiCanvas.yellowShare
            ZStack(alignment: .bottom) {
                HStack(spacing: 0) {
                    learnedSide(masteredCount: mastered.count, scale: scale)
                        .frame(width: yellowWidth)
                    characterSide(mastered: mastered, scale: scale)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                HStack(spacing: 0) {
                    ReviewLaunchButton(
                        path: $path,
                        title: "开始复习",
                        pill: true,
                        assetName: "IconRepeat",
                        pillWidth: SnapZiCanvas.Pill.width * scale,
                        pillHeight: SnapZiCanvas.Pill.height * scale,
                        pillIcon: SnapZiCanvas.Pill.icon * scale,
                        pillFont: SnapZiCanvas.Pill.font * scale
                    )
                    .frame(width: yellowWidth)
                    SnapZiPillButton(
                        title: "再玩一遍",
                        assetName: "IconAgain",
                        disabled: selected == nil,
                        width: SnapZiCanvas.Pill.width * scale,
                        height: SnapZiCanvas.Pill.height * scale,
                        iconSide: SnapZiCanvas.Pill.icon * scale,
                        fontSize: SnapZiCanvas.Pill.font * scale
                    ) {
                        guard let selected else {
                            showNeedPickAlert = true
                            return
                        }
                        path.append(SnapZiRoute.characterHub(selected))
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.bottom, (SnapZiCanvas.CornerButton.top + 10) * scale)
            }
        }
        .ignoresSafeArea()
        .navigationBarHidden(true)
        .alert("请先选一个汉字", isPresented: $showNeedPickAlert) {
            Button("好", role: .cancel) {
                FeedbackSound.shared.playTap()
            }
        }
        .onDisappear {
            SpeechService.shared.stop(screen: .library)
        }
    }

    private func learnedSide(masteredCount: Int, scale: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            AppTheme.mascot
            VStack(spacing: 18 * scale) {
                HStack(alignment: .firstTextBaseline, spacing: 8 * scale) {
                    Text("你已经学了")
                        .font(.system(size: 22 * scale, weight: .bold))
                    Text("\(masteredCount)")
                        .font(.system(size: 72 * scale, weight: .black))
                    Text("个字")
                        .font(.system(size: 22 * scale, weight: .bold))
                }
                .foregroundStyle(.black)
                PaipaiSlot(pose: "cheer")
                    .frame(width: 280 * scale, height: 230 * scale)
            }
            .padding(.bottom, (SnapZiCanvas.Pill.height + SnapZiCanvas.CornerButton.top + 10) * scale)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            SnapZiCircleButton(
                assetName: "IconHome",
                size: SnapZiCanvas.CornerButton.diameter * scale,
                accessibilityTitle: "首页"
            ) {
                path = NavigationPath()
            }
            .padding(.top, SnapZiCanvas.CornerButton.top * scale)
            .padding(.leading, SnapZiCanvas.CornerButton.edge * scale)
        }
    }

    private func characterSide(mastered: [LearnedCharacter], scale: CGFloat) -> some View {
        let gap = 28 * scale
        let inset = 24 * scale
        let inner = (1 - SnapZiCanvas.yellowShare) * SnapZiCanvas.width * scale - inset * 2 - gap * 2
        let tile = max(72 * scale, inner / 3)
        let columns = Array(repeating: GridItem(.fixed(tile), spacing: gap), count: 3)
        return ZStack {
            AppTheme.paper
            ScrollView {
                LazyVGrid(columns: columns, spacing: gap) {
                    ForEach(mastered, id: \.character) { item in
                        let isSelected = selected == item.character
                        Button {
                            selected = item.character
                            SpeechService.shared.speak(item.character, screen: .library)
                        } label: {
                            Text(item.character)
                                .font(.system(size: tile * 0.42, weight: .bold))
                                .foregroundStyle(isSelected ? Color.white : Color.black)
                                .frame(width: tile, height: tile)
                                .background(
                                    isSelected ? AppTheme.hanzi : Color.white,
                                    in: RoundedRectangle(cornerRadius: tile * 0.2, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: tile * 0.2, style: .continuous)
                                        .stroke(AppTheme.hanzi, lineWidth: 3)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, inset)
                .padding(.top, 36 * scale)
                .padding(.bottom, (SnapZiCanvas.Pill.height + SnapZiCanvas.CornerButton.top + 26) * scale)
            }
        }
    }
}
