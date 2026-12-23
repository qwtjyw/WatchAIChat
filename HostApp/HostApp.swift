import SwiftUI

@main
struct HostApp: App {
    var body: some Scene {
        WindowGroup {
            HostView()
        }
    }
}

struct HostView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "applewatch")
                .font(.system(size: 52))
                .foregroundStyle(.tint)
            Text("答题助手在 Apple Watch 上")
                .font(.headline)
                .multilineTextAlignment(.center)
            Text("打开手表上的「答题助手」，点麦克风说出题目即可。\n首次使用先在手表上点右上角齿轮，填 Base URL、模型和 API Key。")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
        .padding(24)
    }
}
