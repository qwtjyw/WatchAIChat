import SwiftUI

struct ChatView: View {
    @State private var viewModel = ChatViewModel()
    @State private var showSettings = false
    @State private var detailMessage: ChatMessage?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                content
                bottomBar
            }
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        viewModel.clear()
                    } label: {
                        Image(systemName: "trash")
                    }
                    .disabled(viewModel.messages.isEmpty || viewModel.isStreaming)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .disabled(viewModel.isStreaming || viewModel.isVoiceActive)
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView(settings: viewModel.settings)
            }
            .sheet(item: $detailMessage) { message in
                AnswerDetailView(message: message)
            }
        }
    }

    private var title: String {
        if viewModel.isStreaming { return "回答中…" }
        if viewModel.isTranscribing { return "识别中…" }
        if viewModel.isVoiceActive { return "请说题目" }
        return "答题助手"
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.messages.isEmpty && !viewModel.isVoiceActive {
            emptyState
        } else {
            conversation
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Button {
                viewModel.startVoice()
            } label: {
                VStack(spacing: 6) {
                    Image(systemName: "mic.fill")
                        .font(.title2)
                    Text("点按说题目")
                        .font(.footnote.bold())
                }
                .frame(width: 108, height: 108)
                .background(Circle().fill(Color.accentColor.opacity(0.9)))
                .foregroundStyle(.white)
            }
            .buttonStyle(.plain)

            if viewModel.settings.apiKey.isEmpty {
                Text("先在右上角设置里填 API Key")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
            } else if viewModel.settings.voiceMode == .deepseek {
                Text("念出题目，识别后自动作答并播报")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            } else if viewModel.settings.voiceMode == .direct {
                Text("念出题目，AI 直接听语音作答")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            } else {
                Text("念出题目，自动发送并给出答案")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 8)
    }

    private var conversation: some View {
        ZStack(alignment: .bottomTrailing) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(viewModel.messages) { message in
                            MessageBubble(message: message, isStreaming: viewModel.isStreaming)
                                .id(message.id)
                                .onTapGesture {
                                    if message.role == .assistant && !message.content.isEmpty {
                                        detailMessage = message
                                    }
                                }
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 6)
                }
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    geometry.contentOffset.y + geometry.containerSize.height >= geometry.contentSize.height - 30
                } action: { _, isAtBottom in
                    viewModel.atBottom = isAtBottom
                }
                .onChange(of: viewModel.scrollTick) {
                    guard viewModel.atBottom, let last = viewModel.messages.last else { return }
                    withAnimation(.easeOut(duration: 0.12)) {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }

            if !viewModel.atBottom {
                Button {
                    viewModel.atBottom = true
                    viewModel.scrollTick += 1
                } label: {
                    Image(systemName: "chevron.down.circle.fill")
                        .font(.title3)
                        .symbolRenderingMode(.hierarchical)
                }
                .buttonStyle(.plain)
                .padding(.trailing, 2)
                .padding(.bottom, 2)
            }
        }
    }

    @ViewBuilder
    private var bottomBar: some View {
        if !viewModel.isVoiceActive {
            idleBar
        } else if viewModel.settings.voiceMode == .transcribe {
            sttRecordingBar
        } else {
            directRecordingBar
        }
    }

    private var idleBar: some View {
        VStack(spacing: 4) {
            if let error = viewModel.errorText ?? viewModel.voice.errorText ?? viewModel.recorder.errorText {
                Text(error)
                    .font(.caption2)
                    .foregroundStyle(.red)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
            }
            HStack(spacing: 6) {
                Button {
                    viewModel.startVoice()
                } label: {
                    Image(systemName: "mic.fill")
                        .font(.footnote)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Color.accentColor))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isStreaming)

                TextField("或打字输入", text: $viewModel.input)
                    .font(.footnote)
                    .onSubmit { viewModel.sendTyped() }
                    .submitLabel(.send)

                if viewModel.isStreaming {
                    Button {
                        viewModel.stopStreaming()
                    } label: {
                        Image(systemName: "stop.circle.fill")
                            .font(.title3)
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        viewModel.sendTyped()
                    } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.title3)
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
        }
        .background(.ultraThinMaterial)
    }

    @ViewBuilder
    private var directRecordingBar: some View {
        if viewModel.isTranscribing {
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    ProgressView()
                    Text("识别中…")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial)
        } else {
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(.red)
                        .frame(width: 8, height: 8)
                    Text("正在录音…")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(durationText)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    Button("取消") {
                        viewModel.cancelVoice()
                    }
                    .font(.caption)
                    Spacer()
                    Button("说完了") {
                        viewModel.finishVoice()
                    }
                    .font(.caption.bold())
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial)
        }
    }

    private var durationText: String {
        let seconds = Int(viewModel.recorder.elapsed)
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private var sttRecordingBar: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Circle()
                    .fill(.red)
                    .frame(width: 8, height: 8)
                Text(viewModel.voice.phase == .recording ? "正在听…" : "识别中…")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            Text(viewModel.voice.transcript.isEmpty ? "请念出题目…" : viewModel.voice.transcript)
                .font(.footnote)
                .frame(maxWidth: .infinity, alignment: .leading)
                .lineLimit(4)
            HStack(spacing: 8) {
                Button("取消") {
                    viewModel.cancelVoice()
                }
                .font(.caption)
                Spacer()
                if viewModel.voice.phase == .recording {
                    Button("说完了") {
                        viewModel.finishVoice()
                    }
                    .font(.caption.bold())
                } else {
                    ProgressView()
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial)
    }
}
