# WatchAIChat — Apple Watch 语音答题助手

目标设备：Apple Watch Series 11（watchOS 26）。工程采用「iPhone 宿主 App + 内嵌 Watch App」的配套结构：编译产物是一个 IPA（内含 `Watch/WatchAIChatWatch.app`），在 Windows 上用 WatchBridge 签名后先装 iPhone、再转发安装到手表。

## 功能

- **三种语音输入方式**（设置里切换，默认「DeepSeek 语音」）：
  - **DeepSeek 语音**：录音上传 `POST /v1/tools/asr` 识别成文字 → `deepseek-flash` 作答 → 回答用 `POST /v1/tools/tts`（stella 女声，失败自动回退本地朗读）播报。DeepSeek 聊天模型本身不支持音频输入，这条链路是 ASR + 文本模型 + TTS。
  - **端到端语音**：手表录 WAV 音频直接发给支持音频输入的大模型（如 `gpt-4o-audio-preview`、`gpt-4o-mini-audio-preview`、`qwen-omni-turbo`），不经过本地转文字；回答可中文语音播报。
  - **语音转文字**：手表本地识别语音为文字后提交，兼容任意文本模型。
- **语音播报回答**：回答生成完后用中文语音读出（设置里可关）。
- **打字兜底**：底部输入框可直接打字，走同一套发送流程。
- **答题专用提示词**：选择题先给选项+一句话理由，判断题/填空题直接给答案，全文控制在 60 字以内。
- **流式显示**：回答边生成边显示，自动滚到底；用户上滑查看时停止自动滚动，右下角出现「回到底部」按钮。
- **查看全文**：点任意回答气泡打开完整回答页，大字号、可滚动、可选中文字、可一键复制。
- **多轮上下文**：保留当前会话上下文，右上角垃圾桶清空开始新题。
- **设置**：Base URL / 模型 / API Key（Key 存 Keychain）/ 语音输入方式 / 播报回答。

## 目录结构

```
WatchAIChat/
  project.yml                      # XcodeGen 工程描述（iOS 宿主 + watchOS 配套）
  .github/workflows/build-ipa.yml  # GitHub Actions：macOS runner 编译未签名 IPA
  HostApp/
    HostApp.swift                  # 最小 iPhone 宿主 App（说明页）
  WatchApp/
    WatchAIChatApp.swift
    Models/ChatMessage.swift
    Services/
      ChatService.swift            # OpenAI 兼容 /chat/completions 流式客户端（支持 input_audio）+ 答题提示词
      DeepSeekService.swift        # DeepSeek 语音：/v1/tools/asr 识别 + /v1/tools/tts 合成
      SettingsStore.swift          # 设置存储（Keychain 存 Key）
      Keychain.swift
      VoiceInput.swift             # 语音转文字：SFSpeechRecognizer + AVAudioEngine
      AudioRecorder.swift          # 端到端语音：AVAudioRecorder 录 16k 单声道 WAV
      SpeechPlayer.swift           # 回答语音播报：AVSpeechSynthesizer + AVAudioPlayer
    ViewModels/ChatViewModel.swift
    Views/
      ChatView.swift
      MessageBubble.swift
      AnswerDetailView.swift
      SettingsView.swift
```

Bundle ID：iPhone 宿主 `com.example.WatchAIChat`，Watch App `com.example.WatchAIChat.watchkitapp`（WatchBridge 重签时会自动按你的账号改写）。`Info.plist` 由 XcodeGen 根据 `project.yml` 生成，无需手写。

## 一、Windows 上编译 IPA（GitHub Actions，免费）

1. 在 GitHub 新建一个**公开**仓库（私有仓库会消耗 Actions 分钟数）。
2. 把本目录（`WatchAIChat/` 里的全部文件，含 `.github/`）推上去：
   ```bash
   cd WatchAIChat
   git init
   git add -A
   git commit -m "init"
   git branch -M main
   git remote add origin https://github.com/<你的用户名>/WatchAIChat.git
   git push -u origin main
   ```
3. 打开仓库 Actions →「Build unsigned IPA」，等 5–10 分钟变绿；在 run 页面底部 Artifacts 下载 `WatchAIChat-unsigned-ipa`，解压得到 `WatchAIChat-unsigned.ipa`。
   - workflow 用 `macos-26` runner + Xcode 26 + XcodeGen；产物里 `Watch/WatchAIChatWatch.app` 会打印在日志里，必须存在（WatchBridge 只认 `Watch/*.app`）。
   - 也可在 Actions 页面点「Run workflow」手动触发。

## 二、Windows 上签名并安装到 iPhone + Apple Watch（WatchBridge）

1. 安装 **Apple Devices**（Microsoft Store）或 iTunes，确保后台有 Apple Mobile Device Service（服务里能看到 `Apple Mobile Device Service` 在运行）。
2. 下载 WatchBridge：GitHub `AdminZachary/WatchBridge` Releases 里的 `watchbridge-windows.zip`（当前 v0.1.9），解压运行。
3. 数据线连 iPhone，解锁并点「信任」→ WatchBridge 里选择设备。
4. 配对手表并信任：点请求开发者模式开关 → 手表上「设置 → 隐私与安全性 → 开发者模式」打开 → 重启 → 确认 → WatchBridge 点「重新检查」。（手表放充电座上、保持解锁、靠近 iPhone。）
5. 登录 Apple ID（默认用 SideStore 的 anisette 服务器 `new.ani.sidestore.io`）。
6. 选择 `WatchAIChat-unsigned.ipa` → 签名并安装。WatchBridge 会先装 iPhone 宿主，再经 iPhone 把 Watch 应用转发装到手表。
7. 手表上手动打开「答题助手」→ 右上角齿轮 → 填 `https://api.deepseek.com/v1`、`deepseek-flash`、API Key → 点麦克风念题测试。

## 三、使用

- 点大麦克风按钮念题目 → 点「说完了」→ 自动识别/发送；或底部输入框打字发送。
- 点回答气泡看全文/复制；左上角垃圾桶清空换新题。
- 设置里可切换「DeepSeek 语音 / 端到端语音 / 语音转文字」和「播报回答」。

## 注意与限制

- **免费 Apple ID**：签名 7 天有效，WatchBridge 支持到期前自动重签（需电脑常开、iPhone 能连上）；到期后手动重新签名安装。
- **IPA 结构**：必须同时含 iPhone 宿主和 `Watch/*.app`，watch-only 包 WatchBridge 不支持；本工程已按配套结构配置。
- **iPhone 只配一块表**：配了多块表时 WatchBridge 会拒绝，需先解绑多余手表。
- **开发者模式**：WatchBridge 只负责请求显示开关，开启/重启/确认需手动在手表上完成。
- **watchOS 26 + XcodeGen**：Xcode 26 对嵌入目录有变化（XcodeGen issue #1613 提到 PlugIns），但 WatchBridge 和 xtool 配套方案都按 `Watch/` 目录校验与安装；如果 CI 或安装时出现 `WatchAIChatWatch.app` 目录相关报错，把报错贴出来再调整 workflow。
- 编译、真机安装、语音权限与接口调用均「未执行」（本机为 Windows，无 Mac）。

## 可调项

- 答题格式要求：`WatchApp/Services/ChatService.swift` 里的 `systemPrompt`。
- 语音识别语言（转文字模式）：`WatchApp/Services/VoiceInput.swift` 里的 `Locale(identifier: "zh-CN")`。
- 播报音色：`WatchApp/Services/SpeechPlayer.swift` 里的 `AVSpeechSynthesisVoice(language: "zh-CN")`；DeepSeek TTS 音色在 `WatchApp/Services/DeepSeekService.swift` 里的 `voice_id`（`stella` 女声 / `tide` 男声）。
