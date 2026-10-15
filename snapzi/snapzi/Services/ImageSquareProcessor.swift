import UIKit

enum ImageSquareProcessor {
    static let outputSide: CGFloat = 1024

    static func squareCrop(_ image: UIImage) -> UIImage {
        let image = image.normalizedUpOrientation()
        let side = min(image.size.width, image.size.height)
        let originX = (image.size.width - side) / 2
        let originY = (image.size.height - side) / 2
        let scale = image.scale
        let cropRect = CGRect(x: originX * scale, y: originY * scale, width: side * scale, height: side * scale)
        guard let cg = image.cgImage?.cropping(to: cropRect) else { return image }
        let cropped = UIImage(cgImage: cg, scale: scale, orientation: image.imageOrientation)
        return resize(cropped, to: outputSide)
    }

    /// `rectInPoints` 使用图片的 point 坐标（左上角为原点）。结果一律收成正方形。
    static func crop(_ image: UIImage, to rectInPoints: CGRect) -> UIImage {
        let image = image.normalizedUpOrientation()
        guard let cgImage = image.cgImage else { return squareCrop(image) }

        let scale = image.scale
        let pixelWidth = CGFloat(cgImage.width)
        let pixelHeight = CGFloat(cgImage.height)
        var side = floor(min(rectInPoints.width, rectInPoints.height) * scale)
        side = min(side, pixelWidth, pixelHeight)
        guard side >= 1 else { return squareCrop(image) }

        var originX = floor(rectInPoints.origin.x * scale)
        var originY = floor(rectInPoints.origin.y * scale)
        originX = min(max(0, originX), pixelWidth - side)
        originY = min(max(0, originY), pixelHeight - side)
        let pixelRect = CGRect(x: originX, y: originY, width: side, height: side)
        guard let croppedCG = cgImage.cropping(to: pixelRect) else { return squareCrop(image) }
        let cropped = UIImage(cgImage: croppedCG, scale: 1, orientation: .up)
        return resize(cropped, to: outputSide)
    }

    static func resize(_ image: UIImage, to side: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: CGSize(width: side, height: side)))
        }
    }
}
