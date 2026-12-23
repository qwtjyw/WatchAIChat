import Foundation
import Observation

@MainActor
@Observable
final class ChatViewModel {
    let settings = SettingsStore()
    let voice = VoiceInput()
    let recorder = AudioRecorder()
    let speaker = SpeechPlayer()

    var messages: [ChatMessage] = []
    var input = ""
    var isStreaming = false
    var isTranscribing = false
    var errorText: String?
    var scrollTick = 0
    var atBottom = true

    private var streamTask: Task<Void, Never>?

    var isVoiceActive: Bool {
        voice.phase != .idle || recorder.phase != .idle || isTranscribing
    }

    func sendTyped() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        input = ""
        send(text: text)
    }

    func send(text: String, audioBase64: String? = nil) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isStreaming else { return }
        let snapshot = settings.snapshot
        guard !snapshot.apiKey.isEmpty else {
            errorText = "请先在设置里填写 API Key"
            return
        }
        errorText = nil
        voice.errorText = nil
        recorder.errorText = nil
        speaker.stop()

        // 历史消息只保留文字占位，避免每轮重复上传音频
        for index in messages.indices {
            messages[index].audioBase64 = nil
        }

        messages.append(ChatMessage(role: .user, content: trimmed, audioBase64: audioBase64))
        let placeholder = ChatMessage(role: .assistant, content: "")
        messages.append(placeholder)
        let history = Array(messages.dropLast())
        isStreaming = true
        atBottom = true
        scrollTick += 1

        streamTask = Task { [weak self] in
            guard let self else { return }
            do {
                for try await delta in ChatService.streamReply(messages: history, snapshot: snapshot) {
                    guard let index = self.messages.firstIndex(where: { $0.id == placeholder.id }) else { break }
                    self.messages[index].content += delta
                    self.scrollTick += 1
                }
            } catch {
                if !Task.isCancelled {
                    self.errorText = error.localizedDescription
                    if let index = self.messages.firstIndex(where: { $0.id == placeholder.id }),
                       self.messages[index].content.isEmpty {
                        self.messages.remove(at: index)
                    }
                }
            }
            self.isStreaming = false
            self.streamTask = nil
            if self.settings.speakReplies,
               let index = self.messages.firstIndex(where: { $0.id == placeholder.id }),
               !self.messages[index].content.isEmpty {
                self.speakAnswer(self.messages[index].content)
            }
        }
    }

    private func speakAnswer(_ text: String) {
        guard settings.speakReplies else { return }
        if settings.voiceMode == .deepseek {
            let snapshot = settings.snapshot
            Task { [weak self] in
                do {
                    let data = try await DeepSeekService.synthesize(text: text, snapshot: snapshot)
                    guard let self, !Task.isCancelled else { return }
                    if !self.speaker.play(data: data) {
                        self.speaker.speak(text)
                    }
                } catch {
                    self?.speaker.speak(text)
                }
            }
        } else {
            speaker.speak(text)
        }
    }

    func stopStreaming() {
        streamTask?.cancel()
        speaker.stop()
    }

    func startVoice() {
        guard !isStreaming, !isVoiceActive else { return }
        errorText = nil
        speaker.stop()
        switch settings.voiceMode {
        case .deepseek, .direct:
            recorder.start()
        case .transcribe:
            voice.start { [weak self] text in
                self?.send(text: text)
            }
        }
    }

    func finishVoice() {
        switch settings.voiceMode {
        case .direct:
            guard let data = recorder.stop() else { return }
            guard data.count > 2000 else {
                errorText = "录音太短，请再说一次"
                return
            }
            send(text: "🎤 语音提问", audioBase64: data.base64EncodedString())
        case .deepseek:
            guard let data = recorder.stop() else { return }
            guard data.count > 2000 else {
                errorText = "录音太短，请再说一次"
                return
            }
            let snapshot = settings.snapshot
            guard !snapshot.apiKey.isEmpty else {
                errorText = "请先在设置里填写 API Key"
                return
            }
            errorText = nil
            isTranscribing = true
            Task { [weak self] in
                defer { self?.isTranscribing = false }
                do {
                    let text = try await DeepSeekService.transcribe(wav: data, snapshot: snapshot)
                    self?.send(text: text)
                } catch {
                    self?.errorText = error.localizedDescription
                }
            }
        case .transcribe:
            voice.stop()
        }
    }

    func cancelVoice() {
        recorder.cancel()
        voice.cancel()
    }

    func clear() {
        stopStreaming()
        cancelVoice()
        messages.removeAll()
        errorText = nil
    }
}
