import Foundation

enum AppSecrets {
    static var openAIAPIKey: String { value(for: "OPENAI_API_KEY") }

    static var openAIImageModel: String {
        let model = value(for: "OPENAI_IMAGE_MODEL")
        return model.isEmpty ? "gpt-image-2.5-flare" : model
    }

    /// 火山方舟图片生成的完整地址，或只到 /api/v3 的前缀。
    static var imageAPIBase: String {
        let base = value(for: "IMAGE_API_BASE")
        let trimmed = base.trimmingCharacters(in: .whitespacesAndNewlines)
        let chosen = trimmed.isEmpty
            ? "https://ark.cn-beijing.volces.com/api/v3/images/generations"
            : trimmed
        return chosen.hasSuffix("/") ? String(chosen.dropLast()) : chosen
    }

    private static func value(for key: String) -> String {
        guard
            let url = Bundle.main.url(forResource: "secrets", withExtension: "env"),
            let text = try? String(contentsOf: url, encoding: .utf8)
        else { return "" }
        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { continue }
            let parts = trimmed.split(separator: "=", maxSplits: 1).map(String.init)
            guard parts.count == 2, parts[0].trimmingCharacters(in: .whitespaces) == key else { continue }
            return parts[1].trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
        }
        return ""
    }
}
