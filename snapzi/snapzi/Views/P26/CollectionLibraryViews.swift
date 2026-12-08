import SwiftUI
import SwiftData

struct CharacterLibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @Binding var path: NavigationPath
    @State private var selected: String?
    @State private var showNeedPickAlert = false

    var body: some View {
        let mastered = CharacterProgressStore.masteredCharacters(in: modelContext)
        HStack(spacing: 0) {
            ZStack {
                AppTheme.mascot
                VStack(spacing: 18) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("你已经学了")
                            .font(.title2.bold())
                        Text("\(mastered.count)")
                            .font(.system(size: 72, weight: .black))
                        Text("个字")
                            .font(.title2.bold())
                    }
                    .foregroundStyle(.black)
                    PaipaiSlot(pose: "cheer")
                        .frame(width: 220, height: 180)
                    ReviewLaunchButton(
                        path: $path,
                        title: "开始复习",
                        pill: true,
                        assetName: "IconRepeat"
                    )
                }
                .padding(.horizontal, 24)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .topLeading) {
                SnapZiCircleButton(assetName: "IconHome", size: 72, accessibilityTitle: "首页") {
                    path = NavigationPath()
                }
                .padding(.top, 20)
                .padding(.leading, 24)
            }

            ZStack(alignment: .bottom) {
                AppTheme.paper
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 16)], spacing: 16) {
                        ForEach(mastered, id: \.character) { item in
                            let isSelected = selected == item.character
                            Button {
                                selected = item.character
                                SpeechService.shared.speak(item.character, screen: .library)
                            } label: {
                                Text(item.character)
                                    .font(.system(size: 48, weight: .bold))
                                    .foregroundStyle(isSelected ? Color.white : Color.black)
                                    .frame(width: 108, height: 108)
                                    .background(
                                        isSelected ? AppTheme.hanzi : Color.white,
                                        in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                                            .stroke(AppTheme.hanzi, lineWidth: 3)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(28)
                    .padding(.bottom, 96)
                }
                SnapZiPillButton(title: "再玩一遍", assetName: "IconAgain", disabled: selected == nil) {
                    guard let selected else {
                        showNeedPickAlert = true
                        return
                    }
                    path.append(SnapZiRoute.characterHub(selected))
                }
                .padding(.bottom, 24)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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
}
