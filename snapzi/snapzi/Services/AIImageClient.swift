import UIKit

enum AIImageError: Error {
    case missingKey
    case unsuitable
    case quota
    case busy
    case failed
}

enum AIImageClient {
    static func generate(description: String) async throws -> UIImage {
        let text = description.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw AIImageError.failed }
        let key = AppSecrets.openAIAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw AIImageError.missingKey }
        let base = AppSecrets.imageAPIBase
        let usesOpenAI = base.contains("api.openai.com")
        if usesOpenAI, await isUnsuitable(text, key: key) {
            throw AIImageError.unsuitable
        }

        let prompt = """
        \(text)

        按这段描述生成一张照片。主体清楚，像真实拍到的照片，适合幼儿一起看。画面是正方形。不要在画面里写字，也不要换成别的主体。
        """
        let endpoint = base.hasSuffix("/images/generations") ? base : base + "/images/generations"
        guard let url = URL(string: endpoint) else { throw AIImageError.failed }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = usesOpenAI
            ? [
                "model": AppSecrets.openAIImageModel,
                "prompt": prompt,
                "size": "1024x1024",
                "quality": "medium",
                "n": 1,
                "output_format": "jpeg"
            ]
            : [
                "model": AppSecrets.openAIImageModel,
                "prompt": prompt,
                "size": "2048x2048",
                "output_format": "jpeg",
                "response_format": "b64_json",
                "watermark": false
            ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw AIImageError.failed
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw failure(for: status, data: data)
        }
        guard
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let rows = json["data"] as? [[String: Any]],
            let row = rows.first
        else {
            throw AIImageError.failed
        }
        if let encoded = row["b64_json"] as? String, let image = decodeImage(from: encoded) {
            return image
        }
        if let urlString = row["url"] as? String, let imageURL = URL(string: urlString) {
            let (imageData, imageResponse) = try await URLSession.shared.data(from: imageURL)
            let imageStatus = (imageResponse as? HTTPURLResponse)?.statusCode ?? 0
            if (200..<300).contains(imageStatus), let image = UIImage(data: imageData) {
                return image
            }
        }
        throw AIImageError.failed
    }

    /// 审查接口失败时继续交给生图接口，由它自己拒绝不合适的描述。
    private static func isUnsuitable(_ text: String, key: String) async -> Bool {
        var request = URLRequest(url: URL(string: "https://api.openai.com/v1/moderations")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: [
            "model": "omni-moderation-latest",
            "input": text
        ])
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (200..<300).contains((response as? HTTPURLResponse)?.statusCode ?? 0),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = json["results"] as? [[String: Any]],
              let categories = results.first?["categories"] as? [String: Bool]
        else { return false }
        let blocked = [
            "sexual", "sexual/minors",
            "violence/graphic",
            "self-harm", "self-harm/intent", "self-harm/instructions"
        ]
        return blocked.contains { categories[$0] == true }
    }

    private static func decodeImage(from encoded: String) -> UIImage? {
        var text = encoded.trimmingCharacters(in: .whitespacesAndNewlines)
        if let marker = text.range(of: "base64,") {
            text = String(text[marker.upperBound...])
        }
        guard let imageData = Data(base64Encoded: text, options: .ignoreUnknownCharacters) else { return nil }
        return UIImage(data: imageData)
    }

    private static func failure(for status: Int, data: Data) -> AIImageError {
        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        let error = json["error"] as? [String: Any]
        let code = (error?["code"] as? String)?.lowercased() ?? ""
        let message = (error?["message"] as? String)?.lowercased() ?? ""
        if code.contains("sensitive") || code.contains("riskdetection")
            || code.contains("policyviolation") || code.contains("deepfake")
            || code.contains("moderation") || code.contains("content_policy")
            || message.contains("sensitive") || message.contains("safety") || message.contains("moderation") {
            return .unsuitable
        }
        if code.contains("quotaexceeded") || code.contains("setlimitexceeded")
            || code.contains("accountoverdue") || code.contains("serviceoverdue") {
            return .quota
        }
        if status == 429 || code.contains("ratelimit") || code.contains("serveroverloaded") {
            return .busy
        }
        if status == 401 || code.contains("invalid_api_key") || code.contains("authentication") {
            return .missingKey
        }
        return .failed
    }
}
