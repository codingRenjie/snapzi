import Foundation

/// 裸字朗读按读音判断。识别器常把读对的音写成同音字，声调也经常丢。不看声调，音节相同就算对。
enum PronunciationMatch {
    private static let cacheLock = NSLock()
    private static var expectedCache: [String: String] = [:]

    static func accepts(character: String, recognition: String) -> Bool {
        let heard = recognition.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !heard.isEmpty else { return false }
        if heard.contains(character) { return true }
        guard let expected = expectedReading(for: character) else { return false }
        return syllables(in: heard).contains(expected)
    }

    /// 这一课相关词里，这个字对齐到的读音。多音字跟着词，不取字单独时的另一种读法。
    static func expectedReading(for character: String) -> String? {
        cacheLock.lock()
        if let cached = expectedCache[character] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        let reading = readingFromLesson(character) ?? syllable(of: character)
        guard let reading else { return nil }
        cacheLock.lock()
        expectedCache[character] = reading
        cacheLock.unlock()
        return reading
    }

    private static func readingFromLesson(_ character: String) -> String? {
        guard let words = KeywordCatalog.shared.entry(for: character)?.relatedWords else { return nil }
        var counts: [String: Int] = [:]
        for word in words {
            let chars = Array(word)
            guard let index = chars.firstIndex(where: { String($0) == character }) else { continue }
            let parts = syllables(in: word)
            guard parts.count == chars.count else { continue }
            counts[parts[index], default: 0] += 1
        }
        return counts.max { $0.value < $1.value }?.key
    }

    private static func syllable(of character: String) -> String? {
        let parts = syllables(in: character)
        guard parts.count == 1 else { return nil }
        return parts[0]
    }

    private static func syllables(in text: String) -> [String] {
        mandarinLatin(text)
            .split { !$0.isLetter }
            .map { syllable in
                syllable.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX")).lowercased()
            }
            .filter { !$0.isEmpty }
    }

    private static func mandarinLatin(_ text: String) -> String {
        let transformed = NSMutableString(string: text)
        CFStringTransform(transformed, nil, kCFStringTransformMandarinLatin, false)
        return transformed as String
    }
}
