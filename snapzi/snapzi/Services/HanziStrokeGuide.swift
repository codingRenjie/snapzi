import CoreGraphics
import SwiftUI

/// 关键字笔顺轮廓（P0 39 字 + P1 99 字）。数据来自 hanzi-writer-data（Make Me A Hanzi，Arphic Public License）。
/// 坐标系 1024，绘制时用 `translate(0, 900) scale(1, -1)` 翻到屏幕上。
struct HanziStrokeGuide {
    struct Stroke {
        var outline: String
        var median: [CGPoint]
    }

    let strokes: [Stroke]
    /// 开场，不含每一画。例如「现在我们来写门字，这个字有三画」。
    let intro: String
    let narration: String
    /// 与旁白里「第一画」对齐，说到哪一句就写哪一笔。
    let strokePhrases: [String]

    static func guide(for character: String) -> HanziStrokeGuide {
        let strokes = catalog[character] ?? []
        let countWord = numberWord(strokes.count)
        var phrases: [String] = []
        let intro = "现在我们来写\(character)字，这个字有\(countWord)画"
        var text = intro
        if !strokes.isEmpty {
            text += "，"
            for index in 1...strokes.count {
                let phrase = "第\(numberWord(index))画"
                phrases.append(phrase)
                text += phrase
                if index < strokes.count { text += "，" }
            }
        }
        return HanziStrokeGuide(strokes: strokes, intro: intro, narration: text, strokePhrases: phrases)
    }

    static func outlinePath(_ stroke: Stroke, in rect: CGRect) -> Path {
        SVGCommandPath.parse(stroke.outline, in: rect)
    }

    static func medianPath(_ stroke: Stroke, in rect: CGRect) -> Path {
        var path = Path()
        guard let first = stroke.median.first else { return path }
        path.move(to: map(first, in: rect))
        for point in stroke.median.dropFirst() {
            path.addLine(to: map(point, in: rect))
        }
        return path
    }

    /// 蒙版要盖住这一笔的轮廓。宽度按原数据里大约 200 单位换算。
    static func maskWidth(in rect: CGRect) -> CGFloat {
        rect.width * (240.0 / 1024.0)
    }

    static func map(_ point: CGPoint, in rect: CGRect) -> CGPoint {
        CGPoint(
            x: rect.minX + point.x / 1024 * rect.width,
            y: rect.minY + (900 - point.y) / 1024 * rect.height
        )
    }

    private static func numberWord(_ value: Int) -> String {
        let digits = ["零", "一", "二", "三", "四", "五", "六", "七", "八", "九"]
        if value < 10 { return digits[value] }
        if value == 10 { return "十" }
        if value < 20 { return "十" + digits[value - 10] }
        return "\(value)"
    }

    private static let catalog: [String: [Stroke]] = loadCatalog()

    private static func loadCatalog() -> [String: [Stroke]] {
        var merged: [String: RawCharacter] = [:]
        for name in ["hanzi-strokes", "hanzi-strokes-p0", "hanzi-strokes-p1"] {
            guard
                let url = Bundle.main.url(forResource: name, withExtension: "json"),
                let data = try? Data(contentsOf: url),
                let raw = try? JSONDecoder().decode([String: RawCharacter].self, from: data)
            else { continue }
            merged.merge(raw) { _, new in new }
        }
        return merged.mapValues { character in
            zip(character.strokes, character.medians).map { outline, median in
                Stroke(outline: outline, median: median.map { CGPoint(x: $0[0], y: $0[1]) })
            }
        }
    }

    private struct RawCharacter: Decodable {
        let strokes: [String]
        let medians: [[[Double]]]
    }
}

enum SVGCommandPath {
    static func parse(_ source: String, in rect: CGRect) -> Path {
        var path = Path()
        var index = source.startIndex
        var command: Character = "M"

        func skipSeparators() {
            while index < source.endIndex, source[index] == " " || source[index] == "," {
                index = source.index(after: index)
            }
        }

        func readNumber() -> CGFloat? {
            skipSeparators()
            guard index < source.endIndex else { return nil }
            if source[index].isLetter { return nil }
            var end = index
            if source[end] == "-" || source[end] == "+" {
                end = source.index(after: end)
            }
            var sawDot = false
            while end < source.endIndex {
                let character = source[end]
                if character.isNumber {
                    end = source.index(after: end)
                } else if character == "." && !sawDot {
                    sawDot = true
                    end = source.index(after: end)
                } else {
                    break
                }
            }
            guard end > index, let value = Double(source[index..<end]) else { return nil }
            index = end
            return CGFloat(value)
        }

        while index < source.endIndex {
            skipSeparators()
            guard index < source.endIndex else { break }
            if source[index].isLetter {
                command = source[index]
                index = source.index(after: index)
            }
            switch command {
            case "M", "L":
                guard let x = readNumber(), let y = readNumber() else { return path }
                let point = HanziStrokeGuide.map(CGPoint(x: x, y: y), in: rect)
                if command == "M" {
                    path.move(to: point)
                    command = "L"
                } else {
                    path.addLine(to: point)
                }
            case "Q":
                guard
                    let cx = readNumber(), let cy = readNumber(),
                    let x = readNumber(), let y = readNumber()
                else { return path }
                path.addQuadCurve(
                    to: HanziStrokeGuide.map(CGPoint(x: x, y: y), in: rect),
                    control: HanziStrokeGuide.map(CGPoint(x: cx, y: cy), in: rect)
                )
            case "C":
                guard
                    let c1x = readNumber(), let c1y = readNumber(),
                    let c2x = readNumber(), let c2y = readNumber(),
                    let x = readNumber(), let y = readNumber()
                else { return path }
                path.addCurve(
                    to: HanziStrokeGuide.map(CGPoint(x: x, y: y), in: rect),
                    control1: HanziStrokeGuide.map(CGPoint(x: c1x, y: c1y), in: rect),
                    control2: HanziStrokeGuide.map(CGPoint(x: c2x, y: c2y), in: rect)
                )
            case "Z", "z":
                path.closeSubpath()
            default:
                return path
            }
        }
        return path
    }
}
