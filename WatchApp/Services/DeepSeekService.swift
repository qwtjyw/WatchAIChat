import Foundation

enum DeepSeekService {
    enum ServiceError: LocalizedError {
        case invalidURL
        case invalidResponse
        case http(Int, String)
        case emptyResult

        var errorDescription: String? {
            switch self {
            case .invalidURL:
                "Base URL 无效"
            case .invalidResponse:
                "服务器无响应"
            case .http(let code, let message):
                "HTTP \(code)：\(message)"
            case .emptyResult:
                "没有识别到内容，请再说一次"
            }
        }
    }

    private struct ASRResponse: Decodable {
        let text: String?
    }

    private struct ErrorResponse: Decodable {
        struct Err: Decodable {
            let message: String?
        }
        let error: Err?
    }

    static func transcribe(wav: Data, snapshot: SettingsStore.Snapshot) async throws -> String {
        let url = try endpoint(snapshot.baseURL, path: "tools/asr")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("Bearer \(snapshot.apiKey)", forHTTPHeaderField: "Authorization")
        let boundary = "Boundary-\(UUID().uuidString)"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = multipartBody(
            field: "file",
            filename: "voice.wav",
            mime: "audio/wav",
            data: wav,
            boundary: boundary
        )

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ServiceError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw ServiceError.http(http.statusCode, errorMessage(from: data))
        }
        let text = (try? JSONDecoder().decode(ASRResponse.self, from: data))?.text?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !text.isEmpty else {
            throw ServiceError.emptyResult
        }
        return text
    }

    static func synthesize(text: String, snapshot: SettingsStore.Snapshot) async throws -> Data {
        let url = try endpoint(snapshot.baseURL, path: "tools/tts")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(snapshot.apiKey)", forHTTPHeaderField: "Authorization")
        let body: [String: Any] = [
            "text": text,
            "voice_id": "stella",
            "format": "wav",
            "filter_markdown": true
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ServiceError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw ServiceError.http(http.statusCode, errorMessage(from: data))
        }
        guard !data.isEmpty else {
            throw ServiceError.emptyResult
        }
        return data
    }

    private static func endpoint(_ baseURL: String, path: String) throws -> URL {
        var base = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        guard let url = URL(string: base + "/" + path), url.scheme != nil, url.host() != nil else {
            throw ServiceError.invalidURL
        }
        return url
    }

    private static func errorMessage(from data: Data) -> String {
        if let decoded = try? JSONDecoder().decode(ErrorResponse.self, from: data),
           let text = decoded.error?.message, !text.isEmpty {
            return text
        }
        let raw = String(data: data, encoding: .utf8) ?? ""
        return raw.isEmpty ? "请求失败" : String(raw.prefix(200))
    }

    private static func multipartBody(
        field: String,
        filename: String,
        mime: String,
        data: Data,
        boundary: String
    ) -> Data {
        var body = Data()
        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(Data("Content-Disposition: form-data; name=\"\(field)\"; filename=\"\(filename)\"\r\n".utf8))
        body.append(Data("Content-Type: \(mime)\r\n\r\n".utf8))
        body.append(data)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        return body
    }
}
