import Foundation
import Observation

@Observable
final class SettingsStore {
    enum VoiceMode: String, CaseIterable, Sendable {
        case deepseek
        case direct
        case transcribe

        var label: String {
            switch self {
            case .deepseek: "DeepSeek 语音"
            case .direct: "端到端语音"
            case .transcribe: "语音转文字"
            }
        }
    }

    struct Snapshot: Sendable {
        let baseURL: String
        let apiKey: String
        let model: String
    }

    var baseURL: String { didSet { defaults.set(baseURL, forKey: Keys.baseURL) } }
    var model: String { didSet { defaults.set(model, forKey: Keys.model) } }
    var apiKey: String { didSet { Keychain.save(apiKey) } }
    var voiceMode: VoiceMode { didSet { defaults.set(voiceMode.rawValue, forKey: Keys.voiceMode) } }
    var speakReplies: Bool { didSet { defaults.set(speakReplies, forKey: Keys.speakReplies) } }

    private let defaults = UserDefaults.standard

    init() {
        baseURL = defaults.string(forKey: Keys.baseURL) ?? "https://api.openai.com/v1"
        model = defaults.string(forKey: Keys.model) ?? "gpt-4o-mini"
        apiKey = Keychain.read()
        voiceMode = defaults.string(forKey: Keys.voiceMode).flatMap(VoiceMode.init(rawValue:)) ?? .deepseek
        speakReplies = defaults.object(forKey: Keys.speakReplies) == nil
            ? true
            : defaults.bool(forKey: Keys.speakReplies)
    }

    var snapshot: Snapshot {
        Snapshot(
            baseURL: baseURL.trimmingCharacters(in: .whitespacesAndNewlines),
            apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines),
            model: model.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    private enum Keys {
        static let baseURL = "baseURL"
        static let model = "model"
        static let voiceMode = "voiceMode"
        static let speakReplies = "speakReplies"
    }
}
