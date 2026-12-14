import SwiftUI

struct PhotoConfirmPageView: View {
    @Binding var path: NavigationPath
    @Environment(CaptureFlowStore.self) private var captureStore
    let character: String

    @State private var showCropper = false
    @State private var advanceAfterCrop = false

    var body: some View {
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            let button = SnapZiCanvas.SideRail.diameter * scale
            ZStack(alignment: .topLeading) {
                AppTheme.paper
                if let image = captureStore.squareImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 658 * scale, height: 658 * scale)
                        .clipShape(RoundedRectangle(cornerRadius: 56 * scale, style: .continuous))
                        .padding(.leading, 121 * scale)
                        .padding(.top, 69 * scale)
                }
                VStack(spacing: SnapZiCanvas.SideRail.gap * scale) {
                    SnapZiCircleButton(
                        assetName: "IconAgain",
                        size: button,
                        accessibilityTitle: captureStore.imageIsGenerated ? "再生成" : "重拍"
                    ) {
                        if captureStore.imageIsGenerated {
                            captureStore.reopenAIGenerate = true
                        }
                        path.removeLast()
                    }
                    SnapZiCircleButton(assetName: "IconCorrect", size: button, accessibilityTitle: "确认") {
                        path.append(SnapZiRoute.photoWordLink(character))
                    }
                    SnapZiCircleButton(assetName: "IconCut", size: button, iconInset: 0.12, accessibilityTitle: "裁剪") {
                        guard captureStore.sourceImage ?? captureStore.squareImage != nil else { return }
                        showCropper = true
                    }
                }
                .padding(.top, SnapZiCanvas.SideRail.top * scale)
                .padding(.trailing, SnapZiCanvas.SideRail.buttonTrailing * scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .navigationBarHidden(true)
        .fullScreenCover(isPresented: $showCropper) {
            if let image = captureStore.sourceImage ?? captureStore.squareImage {
                PhotoCropSheet(source: image, initialCrop: captureStore.appliedCrop) { cropped, rect in
                    captureStore.squareImage = cropped
                    captureStore.appliedCrop = rect
                    advanceAfterCrop = true
                }
            }
        }
        .onChange(of: showCropper) { _, isShowing in
            guard advanceAfterCrop, !isShowing else { return }
            advanceAfterCrop = false
            path.append(SnapZiRoute.photoWordLink(character))
        }
        .onAppear {
            KeyboardWarmup.prewarmIfNeeded()
        }
    }
}
