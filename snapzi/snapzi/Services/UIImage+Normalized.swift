import UIKit

extension UIImage {
    /// 去掉 EXIF 方向，避免横屏 iPad 拍出来在 UI 里仍显示为竖图。
    func normalizedUpOrientation() -> UIImage {
        guard imageOrientation != .up else { return self }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }

    /// 词语压在照片中部时：背景偏亮用黑字，否则用白字。
    var prefersBlackLabel: Bool {
        let image = imageOrientation == .up ? self : normalizedUpOrientation()
        guard let cgImage = image.cgImage else { return false }
        let width = cgImage.width
        let height = cgImage.height
        guard width > 1, height > 1 else { return false }

        let cropW = max(1, width / 2)
        let cropH = max(1, height / 3)
        let crop = CGRect(x: (width - cropW) / 2, y: (height - cropH) / 2, width: cropW, height: cropH)
        guard let region = cgImage.cropping(to: crop) else { return false }

        let sample = 16
        var pixels = [UInt8](repeating: 0, count: sample * sample * 4)
        let luminance: Double = pixels.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress,
                  let context = CGContext(
                    data: base,
                    width: sample,
                    height: sample,
                    bitsPerComponent: 8,
                    bytesPerRow: sample * 4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  )
            else { return 0 }
            context.draw(region, in: CGRect(x: 0, y: 0, width: sample, height: sample))
            let bytes = raw.bindMemory(to: UInt8.self)
            var sum = 0.0
            let count = sample * sample
            for index in 0..<count {
                let offset = index * 4
                let red = Double(bytes[offset]) / 255
                let green = Double(bytes[offset + 1]) / 255
                let blue = Double(bytes[offset + 2]) / 255
                sum += 0.2126 * red + 0.7152 * green + 0.0722 * blue
            }
            return sum / Double(count)
        }
        return luminance > 0.58
    }
}
