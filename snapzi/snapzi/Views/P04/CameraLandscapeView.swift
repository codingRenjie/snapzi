import SwiftUI
import AVFoundation

struct CameraLandscapeView: View {
    @Binding var path: NavigationPath
    @Environment(CaptureFlowStore.self) private var captureStore
    let character: String

    @State private var zoom: CGFloat = 1
    @State private var showAI = false

    var body: some View {
        GeometryReader { geo in
            let scale = SnapZiCanvas.scale(for: geo.size.width)
            let button = SnapZiCanvas.SideRail.diameter * scale
            ZStack {
                AppTheme.paper.ignoresSafeArea()
                HStack(spacing: 0) {
                    ZStack {
                        CameraPreviewRepresentable(zoom: $zoom)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.white, lineWidth: 3)
                            .frame(width: 320, height: 320)
                            .allowsHitTesting(false)
                            .overlay {
                                Text("把东西放进方框里")
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                    .padding(8)
                                    .background(.black.opacity(0.35), in: Capsule())
                                    .offset(y: -190)
                            }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .padding(24)
                    .padding(.trailing, 30 * scale)
                    .gesture(MagnificationGesture().onChanged { value in
                        zoom = min(max(value, 1), 3)
                    })

                    VStack(spacing: SnapZiCanvas.SideRail.gap * scale) {
                        SnapZiCircleButton(assetName: "IconWrong", size: button, accessibilityTitle: "取消") {
                            path.removeLast()
                        }
                        SnapZiCircleButton(assetName: "IconCamera", size: button, iconInset: 0.15, accessibilityTitle: "拍照") {
                            NotificationCenter.default.post(name: .snapziCapturePhoto, object: nil)
                        }
                        SnapZiCircleButton(assetName: "IconSparkles", size: button, accessibilityTitle: "生图") {
                            showAI = true
                        }
                    }
                    .padding(.top, SnapZiCanvas.SideRail.top * scale)
                    .padding(.trailing, SnapZiCanvas.SideRail.buttonTrailing * scale)
                    .frame(maxHeight: .infinity, alignment: .top)
                }
            }
        }
        .ignoresSafeArea()
        .navigationBarHidden(true)
        .overlay {
            if showAI {
                AIImagePromptView(
                    prompt: Binding(
                        get: { captureStore.aiPrompt },
                        set: { captureStore.aiPrompt = $0 }
                    )
                ) { image in
                    showAI = false
                    finishWithGeneratedImage(image)
                } onClose: {
                    showAI = false
                } onHub: {
                    showAI = false
                    path.removeLast()
                }
            }
        }
        .onAppear {
            captureStore.keywordCharacter = character
            captureStore.suggestedWords = KeywordCatalog.shared.entry(for: character)?.relatedWords ?? []
            if captureStore.reopenAIGenerate {
                captureStore.reopenAIGenerate = false
                showAI = true
            }
        }
        .onChange(of: captureStore.reopenAIGenerate) { _, reopen in
            guard reopen else { return }
            captureStore.reopenAIGenerate = false
            showAI = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .snapziPhotoCaptured)) { note in
            guard let image = note.object as? UIImage else { return }
            finishWithImage(image)
        }
    }

    private func finishWithImage(_ image: UIImage) {
        let normalized = image.normalizedUpOrientation()
        let side = min(normalized.size.width, normalized.size.height)
        captureStore.imageIsGenerated = false
        captureStore.sourceImage = normalized
        captureStore.squareImage = ImageSquareProcessor.squareCrop(normalized)
        captureStore.appliedCrop = CGRect(
            x: (normalized.size.width - side) / 2,
            y: (normalized.size.height - side) / 2,
            width: side,
            height: side
        )
        path.append(SnapZiRoute.photoConfirm(character))
    }

    private func finishWithGeneratedImage(_ image: UIImage) {
        let normalized = image.normalizedUpOrientation()
        captureStore.imageIsGenerated = true
        captureStore.sourceImage = normalized
        captureStore.squareImage = normalized
        captureStore.appliedCrop = CGRect(origin: .zero, size: normalized.size)
        path.append(SnapZiRoute.photoConfirm(character))
    }
}

extension Notification.Name {
    static let snapziCapturePhoto = Notification.Name("snapziCapturePhoto")
    static let snapziPhotoCaptured = Notification.Name("snapziPhotoCaptured")
}

// MARK: - Preview

struct CameraPreviewRepresentable: UIViewRepresentable {
    @Binding var zoom: CGFloat

    func makeUIView(context: Context) -> CameraPreviewUIView {
        let view = CameraPreviewUIView()
        context.coordinator.attach(to: view)
        return view
    }

    func updateUIView(_ uiView: CameraPreviewUIView, context: Context) {
        context.coordinator.setZoom(zoom)
        context.coordinator.updatePreviewOrientation(for: uiView.previewLayer)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    static func dismantleUIView(_ uiView: CameraPreviewUIView, coordinator: Coordinator) {
        coordinator.stop()
    }

    final class Coordinator: NSObject, AVCapturePhotoCaptureDelegate {
        private let session = AVCaptureSession()
        private let output = AVCapturePhotoOutput()
        private var device: AVCaptureDevice?
        private weak var previewView: CameraPreviewUIView?
        private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?

        func attach(to view: CameraPreviewUIView) {
            previewView = view
            guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized
                || AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined
            else { return }

            if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
                AVCaptureDevice.requestAccess(for: .video) { granted in
                    guard granted else { return }
                    DispatchQueue.main.async { self.startSession(on: view) }
                }
                return
            }
            startSession(on: view)
        }

        private func startSession(on view: CameraPreviewUIView) {
            session.beginConfiguration()
            session.sessionPreset = .photo
            guard
                let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                let input = try? AVCaptureDeviceInput(device: camera),
                session.canAddInput(input),
                session.canAddOutput(output)
            else {
                session.commitConfiguration()
                return
            }
            session.addInput(input)
            session.addOutput(output)
            device = camera
            session.commitConfiguration()

            view.previewLayer.session = session
            view.previewLayer.videoGravity = .resizeAspectFill

            rotationCoordinator = AVCaptureDevice.RotationCoordinator(
                device: camera,
                previewLayer: view.previewLayer
            )
            syncPreviewTransform(on: view.previewLayer)

            UIDevice.current.beginGeneratingDeviceOrientationNotifications()
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(onOrientationChanged),
                name: UIDevice.orientationDidChangeNotification,
                object: nil
            )
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(captureNow),
                name: .snapziCapturePhoto,
                object: nil
            )

            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                self?.session.startRunning()
            }
        }

        @objc private func onOrientationChanged() {
            guard let layer = previewView?.previewLayer else { return }
            syncPreviewTransform(on: layer)
        }

        func updatePreviewOrientation(for layer: AVCaptureVideoPreviewLayer) {
            syncPreviewTransform(on: layer)
        }

        /// 后置相机：不镜像；旋转用系统 RotationCoordinator，避免上下颠倒/左右反。
        private func syncPreviewTransform(on layer: AVCaptureVideoPreviewLayer) {
            guard let connection = layer.connection else { return }

            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = false
            }

            guard let rotationCoordinator else { return }
            let angle = rotationCoordinator.videoRotationAngleForHorizonLevelPreview
            if connection.isVideoRotationAngleSupported(angle) {
                connection.videoRotationAngle = angle
            }
        }

        func setZoom(_ factor: CGFloat) {
            guard let device else { return }
            try? device.lockForConfiguration()
            device.videoZoomFactor = min(max(factor, 1), device.activeFormat.videoMaxZoomFactor)
            device.unlockForConfiguration()
        }

        @objc private func captureNow() {
            guard session.isRunning else { return }
            let settings = AVCapturePhotoSettings()
            if let connection = output.connection(with: .video), let rotationCoordinator {
                if connection.isVideoMirroringSupported {
                    connection.automaticallyAdjustsVideoMirroring = false
                    connection.isVideoMirrored = false
                }
                let angle = rotationCoordinator.videoRotationAngleForHorizonLevelCapture
                if connection.isVideoRotationAngleSupported(angle) {
                    connection.videoRotationAngle = angle
                }
            }
            output.capturePhoto(with: settings, delegate: self)
        }

        func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
            guard let data = photo.fileDataRepresentation(), var image = UIImage(data: data) else { return }
            image = image.normalizedUpOrientation()
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .snapziPhotoCaptured, object: image)
            }
        }

        func stop() {
            NotificationCenter.default.removeObserver(self)
            UIDevice.current.endGeneratingDeviceOrientationNotifications()
            rotationCoordinator = nil
            if session.isRunning {
                session.stopRunning()
            }
        }

        deinit { stop() }
    }
}

final class CameraPreviewUIView: UIView {
    override class var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }

    var previewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer
    }
}

