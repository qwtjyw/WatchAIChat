import SwiftUI

struct SettingsView: View {
    @Bindable var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

    private var hint: String {
        switch settings.voiceMode {
        case .deepseek:
            "DeepSeek 语音：录音走 /v1/tools/asr 识别，回答用 /v1/tools/tts（stella 女声）播报；模型填 deepseek-flash，Base URL 填 https://api.deepseek.com/v1。"
        case .direct:
            "端到端语音需要模型支持音频输入，如 gpt-4o-audio-preview、gpt-4o-mini-audio-preview、qwen-omni-turbo；模型名请填这类模型。"
        case .transcribe:
            "语音转文字在手表本地识别，兼容任意文本模型；兼容 OpenAI /chat/completions 的服务都可用，Base URL 填到 /v1 这一级。"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("接口") {
                    TextField("Base URL", text: $settings.baseURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("模型", text: $settings.model)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("API Key", text: $settings.apiKey)
                }
                Section("语音") {
                    Picker("输入方式", selection: $settings.voiceMode) {
                        ForEach(SettingsStore.VoiceMode.allCases, id: \.self) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    Toggle("播报回答", isOn: $settings.speakReplies)
                }
                Section {
                    Text(hint)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("设置")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        dismiss()
                    }
                }
            }
        }
    }
}
