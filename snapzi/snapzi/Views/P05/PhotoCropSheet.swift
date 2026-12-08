import SwiftUI
import UIKit

/// 在原图上拖一个正方形，确认后得到用来识字的方形照片。
struct PhotoCropSheet: View {
    @Environment(\.dismiss) private var dismiss

    let source: UIImage
    var onDone: (UIImage, CGRect) -> Void

    @State private var cropRect: CGRect
    @State private var memory = DragMemory()

    init(source: UIImage, initialCrop: CGRect?, onDone: @escaping (UIImage, CGRect) -> Void) {
        let normalized = source.normalizedUpOrientation()
        self.source = normalized
        self.onDone = onDone
        _cropRect = State(initialValue: Self.startingCrop(imageSize: normalized.size, preferred: initialCrop))
    }

    var body: some View {
        ZStack {
            AppTheme.sky.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Button("取消") {
                        FeedbackSound.shared.playTap()
                        dismiss()
                    }
                        .font(.title3)
                    Spacer()
                }
                Text("裁剪")
                    .font(.largeTitle.bold())
                cropCanvas
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                Text("拖动方框移动，拖四个角改变大小")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                Button("使用此图") {
                    FeedbackSound.shared.playTap()
                    confirm()
                }
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                    .frame(maxWidth: 280, minHeight: 56)
                    .background(AppTheme.button, in: RoundedRectangle(cornerRadius: 14))
                    .buttonStyle(RaisedPressButtonStyle())
                    .frame(maxWidth: .infinity)
            }
            .padding(28)
            .frame(maxWidth: 920, maxHeight: 760)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 28))
            .padding(36)
        }
    }

    private var cropCanvas: some View {
        GeometryReader { geo in
            let frame = imageFrame(in: geo.size)
            let box = viewRect(for: cropRect, imageFrame: frame)
            ZStack {
                Image(uiImage: source)
                    .resizable()
                    .frame(width: frame.width, height: frame.height)
                    .position(x: frame.midX, y: frame.midY)

                dimming(hole: box, size: geo.size)

                cropGuides(in: box)

                Color.clear
                    .frame(width: box.width, height: box.height)
                    .contentShape(Rectangle())
                    .position(x: box.midX, y: box.midY)
                    .gesture(moveGesture(imageFrame: frame))

                ForEach(CropCorner.allCases) { corner in
                    cropHandle
                        .position(corner.point(in: box))
                        .gesture(resizeGesture(corner, imageFrame: frame))
                }
            }
        }
    }

    private var cropHandle: some View {
        Circle()
            .fill(Color.white)
            .frame(width: 22, height: 22)
            .overlay(Circle().stroke(AppTheme.button, lineWidth: 3))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    private func cropGuides(in box: CGRect) -> some View {
        ZStack {
            Rectangle()
                .stroke(Color.black.opacity(0.45), lineWidth: 5)
            Rectangle()
                .stroke(Color.white, lineWidth: 2)
            Path { path in
                let thirdW = box.width / 3
                let thirdH = box.height / 3
                for index in 1...2 {
                    let x = thirdW * CGFloat(index)
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: box.height))
                    let y = thirdH * CGFloat(index)
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: box.width, y: y))
                }
            }
            .stroke(Color.white.opacity(0.9), lineWidth: 1)
        }
        .frame(width: box.width, height: box.height)
        .position(x: box.midX, y: box.midY)
        .allowsHitTesting(false)
    }

    private func dimming(hole: CGRect, size: CGSize) -> some View {
        Canvas { context, canvasSize in
            var path = Path()
            path.addRect(CGRect(origin: .zero, size: canvasSize))
            path.addRect(hole)
            context.fill(path, with: .color(.black.opacity(0.45)), style: FillStyle(eoFill: true))
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
    }

    private func confirm() {
        let cropped = ImageSquareProcessor.crop(source, to: cropRect)
        onDone(cropped, cropRect)
        dismiss()
    }

    private var minSide: CGFloat {
        let short = min(source.size.width, source.size.height)
        return max(48, short * 0.12)
    }

    private func imageFrame(in size: CGSize) -> CGRect {
        let available = CGSize(width: max(size.width - 24, 1), height: max(size.height - 24, 1))
        let scale = min(available.width / source.size.width, available.height / source.size.height)
        let fitted = CGSize(width: source.size.width * scale, height: source.size.height * scale)
        return CGRect(
            x: (size.width - fitted.width) / 2,
            y: (size.height - fitted.height) / 2,
            width: fitted.width,
            height: fitted.height
        )
    }

    private func viewRect(for imageRect: CGRect, imageFrame: CGRect) -> CGRect {
        let scaleX = imageFrame.width / source.size.width
        let scaleY = imageFrame.height / source.size.height
        return CGRect(
            x: imageFrame.minX + imageRect.minX * scaleX,
            y: imageFrame.minY + imageRect.minY * scaleY,
            width: imageRect.width * scaleX,
            height: imageRect.height * scaleY
        )
    }

    private func moveGesture(imageFrame: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                if memory.move == nil { memory.move = cropRect }
                guard let start = memory.move else { return }
                let scaleX = source.size.width / imageFrame.width
                let scaleY = source.size.height / imageFrame.height
                var rect = start
                rect.origin.x = start.origin.x + value.translation.width * scaleX
                rect.origin.y = start.origin.y + value.translation.height * scaleY
                rect.origin.x = min(max(0, rect.origin.x), source.size.width - rect.width)
                rect.origin.y = min(max(0, rect.origin.y), source.size.height - rect.height)
                cropRect = rect
            }
            .onEnded { _ in
                memory.move = nil
            }
    }

    private func resizeGesture(_ corner: CropCorner, imageFrame: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                if memory.resize == nil { memory.resize = cropRect }
                guard let start = memory.resize else { return }
                let scaleX = source.size.width / imageFrame.width
                let scaleY = source.size.height / imageFrame.height
                let dx = value.translation.width * scaleX
                let dy = value.translation.height * scaleY
                cropRect = resized(corner, from: start, dx: dx, dy: dy)
            }
            .onEnded { _ in
                memory.resize = nil
            }
    }

    private func resized(_ corner: CropCorner, from start: CGRect, dx: CGFloat, dy: CGFloat) -> CGRect {
        let anchor: CGPoint
        let delta: CGFloat
        switch corner {
        case .topLeft:
            anchor = CGPoint(x: start.maxX, y: start.maxY)
            delta = -(dx + dy) / 2
        case .topRight:
            anchor = CGPoint(x: start.minX, y: start.maxY)
            delta = (dx - dy) / 2
        case .bottomLeft:
            anchor = CGPoint(x: start.maxX, y: start.minY)
            delta = (-dx + dy) / 2
        case .bottomRight:
            anchor = CGPoint(x: start.minX, y: start.minY)
            delta = (dx + dy) / 2
        }

        let maxSide: CGFloat
        switch corner {
        case .topLeft:
            maxSide = min(anchor.x, anchor.y)
        case .topRight:
            maxSide = min(source.size.width - anchor.x, anchor.y)
        case .bottomLeft:
            maxSide = min(anchor.x, source.size.height - anchor.y)
        case .bottomRight:
            maxSide = min(source.size.width - anchor.x, source.size.height - anchor.y)
        }
        let limit = max(maxSide, 1)
        let floor = min(minSide, limit)
        let side = min(max(start.width + delta, floor), limit)

        switch corner {
        case .topLeft:
            return CGRect(x: anchor.x - side, y: anchor.y - side, width: side, height: side)
        case .topRight:
            return CGRect(x: anchor.x, y: anchor.y - side, width: side, height: side)
        case .bottomLeft:
            return CGRect(x: anchor.x - side, y: anchor.y, width: side, height: side)
        case .bottomRight:
            return CGRect(x: anchor.x, y: anchor.y, width: side, height: side)
        }
    }

    private static func startingCrop(imageSize: CGSize, preferred: CGRect?) -> CGRect {
        let maxSide = min(imageSize.width, imageSize.height)
        let fallback = CGRect(
            x: (imageSize.width - maxSide) / 2,
            y: (imageSize.height - maxSide) / 2,
            width: maxSide,
            height: maxSide
        )
        guard let preferred, preferred.width > 1, preferred.height > 1 else { return fallback }
        let side = min(preferred.width, preferred.height)
        let rect = CGRect(x: preferred.minX, y: preferred.minY, width: side, height: side)
        let bounds = CGRect(origin: .zero, size: imageSize).insetBy(dx: -1, dy: -1)
        guard bounds.contains(rect) else { return fallback }
        return rect
    }
}

private final class DragMemory {
    var move: CGRect?
    var resize: CGRect?
}

private enum CropCorner: CaseIterable, Identifiable {
    case topLeft
    case topRight
    case bottomLeft
    case bottomRight

    var id: Self { self }

    func point(in rect: CGRect) -> CGPoint {
        switch self {
        case .topLeft: CGPoint(x: rect.minX, y: rect.minY)
        case .topRight: CGPoint(x: rect.maxX, y: rect.minY)
        case .bottomLeft: CGPoint(x: rect.minX, y: rect.maxY)
        case .bottomRight: CGPoint(x: rect.maxX, y: rect.maxY)
        }
    }
}
