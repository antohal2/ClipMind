import Foundation

/// A single OpenAI-compatible chat message sent to or received from LM Studio.
struct ChatMessage: Codable, Equatable, Sendable {
    let role: String
    let content: String

    /// Creates a system message.
    static func system(_ content: String) -> ChatMessage {
        ChatMessage(role: "system", content: content)
    }

    /// Creates a user message.
    static func user(_ content: String) -> ChatMessage {
        ChatMessage(role: "user", content: content)
    }

    /// Creates an assistant message.
    static func assistant(_ content: String) -> ChatMessage {
        ChatMessage(role: "assistant", content: content)
    }
}
