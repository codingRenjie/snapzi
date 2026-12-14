import SwiftUI
import SwiftData

struct CharacterLibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @Binding var path: NavigationPath
    @State private var selected: String?
    @State private var showNeedPickAlert = false
    @State private var paipaiRun = 0
    @State private var paipaiLanded = false

    var body: some View {
        let mastered = CharacterProgressStore.masteredCharacters(in: modelContext)
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            let yellowWidth = geo.size.width * SnapZiCanvas.yellowShare
            ZStack(alignment: .bottom) {
                HStack(alignment: .top, spacing: 0) {
                    learnedSide(masteredCount: mastered.count, scale: scale, panelWidth: yellowWidth)
                        .frame(width: yellowWidth, height: geo.size.height)
                    characterSide(mastered: mastered, scale: scale)
                        .frame(maxWidth: .infinity)
                        .frame(height: geo.size.height)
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
        .onAppear {
            paipaiRun += 1
        }
        .onDisappear {
            paipaiRun = 0
            SpeechService.shared.stop(screen: .library)
        }
    }

    private func learnedSide(masteredCount: Int, scale: CGFloat, panelWidth: CGFloat) -> some View {
        // 开心这张身体占满更多画面。同一边长时大约高出 18%，缩到举机身体的高度。
        let side = PaipaiHop.side(scale) * (1250.0 / 1479.0)
        let ground: CGFloat = 1753.0 / 2048
        let buttonClear = (SnapZiCanvas.Pill.height + SnapZiCanvas.CornerButton.top + 10) * scale
        // 接地线停在「开始复习」上方，图里接地线以下的空白可以伸进按钮区。
        let bottomPad = buttonClear + 16 * scale - side * (1 - ground)
        return ZStack(alignment: .topLeading) {
            AppTheme.mascot
            Text("你学了\(masteredCount)个字")
                .font(.system(size: 72 * scale, weight: .black))
                .foregroundStyle(.black)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .frame(maxWidth: .infinity)
                .padding(.top, (SnapZiCanvas.CornerButton.top + 96) * scale)
            PaipaiEntrance(
                scale: scale,
                side: side,
                panelWidth: panelWidth,
                runID: paipaiRun,
                ground: ground,
                opaqueRight: 1782.0 / 2048,
                hit: .cheer,
                onTap: {
                    SpeechService.shared.speak("你学了\(masteredCount)个字", screen: .library)
                },
                landed: $paipaiLanded
            ) {
                CheerPaipaiLayers(scale: scale, landed: paipaiLanded)
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, max(0, bottomPad))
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

/// 1-5 落稳后的局部动作：快门呼吸，两团腮红一起上下抖。
private struct CheerPaipaiLayers: View {
    var scale: CGFloat
    var landed: Bool

    @State private var shutterScale: CGFloat = 1
    @State private var blushShift: CGFloat = 0

    var body: some View {
        ZStack {
            Image("PaipaiCheerBody")
                .resizable()
                .scaledToFit()
            Image("PaipaiCheerBlush")
                .resizable()
                .scaledToFit()
                .offset(y: landed ? blushShift * 8 * scale : 0)
            Image("PaipaiCheerShutter")
                .resizable()
                .scaledToFit()
                .scaleEffect(landed ? shutterScale : 1, anchor: Self.shutterAnchor)
        }
        .task(id: landed) {
            guard landed else {
                shutterScale = 1
                blushShift = 0
                return
            }
            await withTaskGroup(of: Void.self) { group in
                group.addTask { @MainActor in await breathe() }
                group.addTask { @MainActor in await jiggle() }
            }
        }
    }

    private func breathe() async {
        var big = true
        while !Task.isCancelled {
            withAnimation(.easeInOut(duration: 1.2)) {
                shutterScale = big ? 1.3 : 0.9
            }
            big.toggle()
            do {
                try await Task.sleep(for: .seconds(1.2))
            } catch {
                return
            }
        }
    }

    private func jiggle() async {
        var dir: CGFloat = -1
        while !Task.isCancelled {
            withAnimation(.easeInOut(duration: 0.55)) {
                blushShift = dir
            }
            dir = dir == -1 ? 1 : -1
            do {
                try await Task.sleep(for: .seconds(0.55))
            } catch {
                return
            }
        }
    }

    /// cheer-layers.md 里的快门中心。
    private static let shutterAnchor = UnitPoint(x: 1336.0 / 2048, y: 433.0 / 2048)
}
