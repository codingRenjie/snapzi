import SwiftUI

struct PhotoConfirmPageView: View {
    @Binding var path: NavigationPath
    @Environment(CaptureFlowStore.self) private var captureStore
    let character: String

    @State private var showCropper = false
    @State private var advanceAfterCrop = false

    var body: some View {
        ZStack {
            AppTheme.sky.ignoresSafeArea()
            HStack {
                if let image = captureStore.squareImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 520, maxHeight: 520)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .padding(32)
                }
                VStack(spacing: 32) {
                    SnapZiCircleButton(systemName: "arrow.counterclockwise", size: 78, accessibilityTitle: "重拍") {
                        path.removeLast()
                    }
                    SnapZiCircleButton(systemName: "checkmark", size: 132, accessibilityTitle: "确认") {
                        path.append(SnapZiRoute.photoWordLink(character))
                    }
                    SnapZiCircleButton(systemName: "crop", size: 78, accessibilityTitle: "裁剪") {
                        guard captureStore.sourceImage ?? captureStore.squareImage != nil else { return }
                        showCropper = true
                    }
                }
                .frame(maxHeight: .infinity)
                .padding(.trailing, 36)
            }
        }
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
