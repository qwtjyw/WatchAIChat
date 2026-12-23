import Foundation
import AVFoundation
import Observation

@MainActor
@Observable
final class AudioRecorder {
    enum Phase: Equatable {
        case idle
        case recording
    }

    var phase: Phase = .idle
    var errorText: String?
    var elapsed: TimeInterval = 0

    private var recorder: AVAudioRecorder?
    private var fileURL: URL?
    private var timer: Task<Void, Never>?

    func start() {
        guard phase == .idle else { return }
        errorText = nil
        elapsed = 0
        Task { await begin() }
    }

    private func begin() async {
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
            try session.setCategory(.record, mode: .default)
            try session.setActive(true)

            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("voice-\(UUID().uuidString).wav")
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 16000,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false
            ]
            let recorder = try AVAudioRecorder(url: url, settings: settings)
            guard recorder.record() else {
                fail("无法开始录音")
                return
            }
            self.recorder = recorder
            self.fileURL = url
            phase = .recording
            startTimer()
        } catch {
            fail("录音启动失败：\(error.localizedDescription)")
        }
    }

    func stop() -> Data? {
        guard phase == .recording, let recorder, let url = fileURL else { return nil }
        recorder.stop()
        timer?.cancel()
        timer = nil
        self.recorder = nil
        self.fileURL = nil
        phase = .idle
        try? AVAudioSession.sharedInstance().setActive(false)
        let data = try? Data(contentsOf: url)
        try? FileManager.default.removeItem(at: url)
        return data
    }

    func cancel() {
        recorder?.stop()
        timer?.cancel()
        timer = nil
        if let url = fileURL {
            try? FileManager.default.removeItem(at: url)
        }
        recorder = nil
        fileURL = nil
        phase = .idle
        try? AVAudioSession.sharedInstance().setActive(false)
    }

    private func startTimer() {
        timer?.cancel()
        timer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard let self, self.phase == .recording, let recorder = self.recorder else { break }
                self.elapsed = recorder.currentTime
            }
        }
    }

    private func fail(_ message: String) {
        cancel()
        errorText = message
    }
}
