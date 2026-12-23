import Foundation

struct ChatMessage: Identifiable, Equatable, Sendable {
    enum Role: String, Sendable {
        case user
        case assistant
    }

    let id: UUID
    var role: Role
    var content: String
    var audioBase64: String?

    init(id: UUID = UUID(), role: Role, content: String, audioBase64: String? = nil) {
        self.id = id
        self.role = role
        self.content = content
        self.audioBase64 = audioBase64
    }
}
