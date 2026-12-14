import SwiftUI

struct HomePageView: View {
    @Binding var path: NavigationPath

    var body: some View {
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            HStack(alignment: .top, spacing: 0) {
                mascotPanel(scale: scale, panelWidth: geo.size.width * SnapZiCanvas.yellowShare)
                    .frame(width: geo.size.width * SnapZiCanvas.yellowShare, height: geo.size.height)
                actionPanel(scale: scale)
                    .frame(maxWidth: .infinity)
                    .frame(height: geo.size.height)
            }
        }
        .ignoresSafeArea()
        .navigationBarHidden(true)
    }

    private func mascotPanel(scale: CGFloat, panelWidth: CGFloat) -> some View {
        ZStack {
            AppTheme.mascot
            VStack(spacing: 0) {
                // 字号 66 的行盒比墨迹高出约 16，上边距 100 时墨迹落在画布的 116。
                Color.clear.frame(height: 100 * scale)
                Text("Hi，我是拍拍")
                    .font(.system(size: 66 * scale, weight: .black))
                Color.clear.frame(height: 8 * scale)
                Text("一起拍照片识字吧")
                    .font(.system(size: 42 * scale, weight: .bold))
                Spacer(minLength: 40 * scale)
                HomePaipaiView(scale: scale, panelWidth: panelWidth, isHome: path.isEmpty)
                    .frame(width: HomePaipaiView.side(scale), height: HomePaipaiView.side(scale))
                Spacer(minLength: 24 * scale)
            }
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private func actionPanel(scale: CGFloat) -> some View {
        ZStack(alignment: .topTrailing) {
            AppTheme.paper
            VStack(spacing: SnapZiCanvas.Pill.gap * scale) {
                SnapZiPillButton(
                    title: "学新字",
                    assetName: "IconNew",
                    width: SnapZiCanvas.Pill.width * scale,
                    height: SnapZiCanvas.Pill.height * scale,
                    iconSide: SnapZiCanvas.Pill.icon * scale,
                    fontSize: SnapZiCanvas.Pill.font * scale
                ) {
                    path.append(SnapZiRoute.keywordPick)
                }
                ReviewLaunchButton(
                    path: $path,
                    title: "复习",
                    pill: true,
                    assetName: "IconRepeat",
                    pillWidth: SnapZiCanvas.Pill.width * scale,
                    pillHeight: SnapZiCanvas.Pill.height * scale,
                    pillIcon: SnapZiCanvas.Pill.icon * scale,
                    pillFont: SnapZiCanvas.Pill.font * scale
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .offset(y: -15 * scale)

            SnapZiCircleButton(
                assetName: "IconLibrary",
                size: SnapZiCanvas.CornerButton.diameter * scale,
                accessibilityTitle: "已学"
            ) {
                path.append(SnapZiRoute.characterLibrary)
            }
            .padding(.top, SnapZiCanvas.CornerButton.top * scale)
            .padding(.trailing, SnapZiCanvas.CornerButton.edge * scale)
        }
    }
}
