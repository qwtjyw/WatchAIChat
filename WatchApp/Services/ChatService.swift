import Foundation

enum ChatService {
    static let systemPrompt = """
    你是答题助手，用户会用语音念出题目。
    回答要求：
    1. 选择题：先写正确选项（字母 + 内容），再用一句话说明理由
    2. 判断题、填空题、简答题：直接给答案
    3. 全文尽量简短，控制在 60 字以内，方便在手表小屏阅读
    4. 不要重复题目，不要寒暄
    """

    enum ChatError: LocalizedError {
        case invalidURL
        case invalidResponse
        case http(Int, String)

        var errorDescription: String? {
            switch self {
            case .invalidURL:
                "Base URL 无效"
            case .invalidResponse:
                "服务器无响应"
            case .http(let code, let message):
                "HTTP \(code)：\(message)"
            }
        }
    }

    private struct RequestBody: Encodable {
        let model: String
        let messages: [PayloadMessage]
        let stream: Bool
        let modalities: [String]?
    }

    private struct PayloadMessage: Encodable {
        let role: String
        let content: Content

        enum Content: Encodable {
            case text(String)
            case audio(base64: String, format: String)

            func encode(to encoder: Encoder) throws {
                var container = encoder.singleValueContainer()
                switch self {
                case .text(let text):
                    try container.encode(text)
                case .audio(let base64, let format):
                    try container.encode([Part(input_audio: InputAudio(data: base64, format: format))])
                }
            }
        }

        private struct Part: Encodable {
            let type = "input_audio"
            let input_audio: InputAudio
        }

        private struct InputAudio: Encodable {
            let data: String
            let format: String
        }
    }

    private struct StreamChunk: Decodable {
        struct Choice: Decodable {
            struct Delta: Decodable {
                let content: String?
            }
            let delta: Delta?
        }
        let choices: [Choice]?
    }

    private struct FullResponse: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable {
                let content: String?
            }
            let message: Message?
        }
        let choices: [Choice]?
    }

    private struct ErrorResponse: Decodable {
        struct Err: Decodable {
            let message: String?
        }
        let error: Err?
    }

    static func streamReply(
        messages: [ChatMessage],
        snapshot: SettingsStore.Snapshot
    ) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var request = URLRequest(url: try endpoint(snapshot.baseURL))
                    request.httpMethod = "POST"
                    request.timeoutInterval = 60
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    request.setValue("Bearer \(snapshot.apiKey)", forHTTPHeaderField: "Authorization")
                    let payloadMessages = [PayloadMessage(role: "system", content: .text(systemPrompt))]
                        + messages.map { message -> PayloadMessage in
                            if let audio = message.audioBase64 {
                                return PayloadMessage(
                                    role: message.role.rawValue,
                                    content: .audio(base64: audio, format: "wav")
                                )
                            }
                            return PayloadMessage(
                                role: message.role.rawValue,
                                content: .text(message.content)
                            )
                        }
                    let hasAudio = messages.contains { $0.audioBase64 != nil }
                    let body = RequestBody(
                        model: snapshot.model,
                        messages: payloadMessages,
                        stream: true,
                        modalities: hasAudio ? ["text"] : nil
                    )
                    request.httpBody = try JSONEncoder().encode(body)

                    let (bytes, response) = try await URLSession.shared.bytes(for: request)
                    guard let http = response as? HTTPURLResponse else {
                        throw ChatError.invalidResponse
                    }
                    guard (200..<300).contains(http.statusCode) else {
                        var data = Data()
                        for try await byte in bytes {
                            data.append(byte)
                        }
                        throw ChatError.http(http.statusCode, message(from: data))
                    }

                    var yielded = false
                    var plainLines: [String] = []
                    for try await line in bytes.lines {
                        guard line.hasPrefix("data:") else {
                            if !line.isEmpty { plainLines.append(line) }
                            continue
                        }
                        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                        if payload == "[DONE]" { break }
                        guard let data = payload.data(using: .utf8),
                              let chunk = try? JSONDecoder().decode(StreamChunk.self, from: data),
                              let text = chunk.choices?.first?.delta?.content,
                              !text.isEmpty
                        else { continue }
                        yielded = true
                        continuation.yield(text)
                    }

                    if !yielded, let text = fullContent(from: plainLines) {
                        continuation.yield(text)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static func endpoint(_ baseURL: String) throws -> URL {
        var base = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        let full = base.hasSuffix("/chat/completions") ? base : base + "/chat/completions"
        guard let url = URL(string: full), url.scheme != nil, url.host() != nil else {
            throw ChatError.invalidURL
        }
        return url
    }

    private static func message(from data: Data) -> String {
        if let decoded = try? JSONDecoder().decode(ErrorResponse.self, from: data),
           let text = decoded.error?.message, !text.isEmpty {
            return text
        }
        let raw = String(data: data, encoding: .utf8) ?? ""
        return raw.isEmpty ? "请求失败" : String(raw.prefix(200))
    }

    private static func fullContent(from lines: [String]) -> String? {
        let raw = lines.joined(separator: "\n")
        guard let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(FullResponse.self, from: data),
              let text = decoded.choices?.first?.message?.content,
              !text.isEmpty
        else { return nil }
        return text
    }
}
