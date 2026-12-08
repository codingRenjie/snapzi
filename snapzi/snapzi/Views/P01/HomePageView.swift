import SwiftUI

struct HomePageView: View {
    @Binding var path: NavigationPath

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                mascotPanel
                    .frame(width: geo.size.width * 0.58)
                actionPanel
                    .frame(width: geo.size.width * 0.42)
            }
        }
        .ignoresSafeArea()
        .navigationBarHidden(true)
    }

    private var mascotPanel: some View {
        ZStack {
            AppTheme.mascot
            VStack(spacing: 18) {
                Text("Hi，我是拍拍")
                    .font(.system(size: 48, weight: .black))
                Text("一起拍照片识字吧")
                    .font(.system(size: 32, weight: .bold))
                PaipaiSlot(pose: "camera")
                    .frame(width: 240, height: 200)
                    .padding(.top, 12)
            }
            .foregroundStyle(.black)
        }
    }

    private var actionPanel: some View {
        ZStack(alignment: .topTrailing) {
            AppTheme.paper
            VStack(spacing: 22) {
                Spacer()
                SnapZiPillButton(title: "学新字", assetName: "IconNew") {
                    path.append(SnapZiRoute.keywordPick)
                }
                ReviewLaunchButton(
                    path: $path,
                    title: "复习",
                    pill: true,
                    assetName: "IconRepeat"
                )
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            SnapZiCircleButton(assetName: "IconLibrary", size: 76, accessibilityTitle: "已学") {
                path.append(SnapZiRoute.characterLibrary)
            }
            .padding(.top, 28)
            .padding(.trailing, 32)
        }
    }
}
