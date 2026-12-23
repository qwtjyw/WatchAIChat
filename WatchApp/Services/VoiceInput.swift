import Foundation
import Observation
import AVFoundation
import Speech

@MainActor
@Observable
final class VoiceInput {
    enum Phase: Equatable {
        case idle
        case recording
        case finishing
    }

    var phase: Phase = .idle
    var transcript = ""
    var errorText: String?

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN"))
    private let audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var finalHandler: ((String) -> Void)?

    func start(onFinal: @escaping (String) -> Void) {
        guard phase == .idle else { return }
        errorText = nil
        transcript = ""
        finalHandler = onFinal
        phase = .recording
        Task { await begin() }
    }

    private func begin() async {
        guard let recognizer, recognizer.isAvailable else {
            fail("语音识别不可用，请检查网络")
            return
        }

        let speechStatus = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
        guard speechStatus == .authorized else {
            fail("请在 iPhone 的 Watch App 里允许语音识别权限")
            return
        }

        let micGranted = await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
        guard micGranted else {
            fail("请允许麦克风权限")
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement)
            try session.setActive(true)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.requiresOnDeviceRecognition = false
            self.request = request

            let input = audioEngine.inputNode
            let format = input.outputFormat(forBus: 0)
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak request] buffer, _ in
                request?.append(buffer)
            }
            audioEngine.prepare()
            try audioEngine.start()

            task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                let text = result?.bestTranscription.formattedString
                let isFinal = result?.isFinal ?? false
                let errorInfo: (domain: String, code: Int, message: String)? = error.map {
                    let ns = $0 as NSError
                    return (ns.domain, ns.code, $0.localizedDescription)
                }
                Task { @MainActor [weak self] in
                    self?.handle(text: text, isFinal: isFinal, error: errorInfo)
                }
            }
        } catch {
            fail("录音启动失败：\(error.localizedDescription)")
        }
    }

    func stop() {
        guard phase == .recording else { return }
        phase = .finishing
        request?.endAudio()
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            guard let self, self.phase == .finishing else { return }
            self.finish()
        }
    }

    func cancel() {
        cleanup()
        phase = .idle
        transcript = ""
        finalHandler = nil
    }

    private func handle(
        text: String?,
        isFinal: Bool,
        error: (domain: String, code: Int, message: String)?
    ) {
        guard phase == .recording || phase == .finishing else { return }
        if let text, !text.isEmpty {
            transcript = text
        }
        if isFinal {
            finish()
            return
        }
        if let error {
            if error.domain == "kAFAssistantErrorDomain" && (error.code == 1110 || error.code == 216 || error.code == 203) {
                if transcript.isEmpty {
                    cancel()
                } else {
                    finish()
                }
            } else if phase == .finishing {
                finish()
            } else {
                fail("识别失败：\(error.message)")
            }
        }
    }

    private func finish() {
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        let handler = finalHandler
        cleanup()
        phase = .idle
        finalHandler = nil
        if !text.isEmpty {
            handler?(text)
        }
    }

    private func fail(_ message: String) {
        cleanup()
        phase = .idle
        errorText = message
        finalHandler = nil
    }

    private func cleanup() {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        try? AVAudioSession.sharedInstance().setActive(false)
    }
}
