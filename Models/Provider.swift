import Foundation

/// The kind of LLM server this provider connects to.
enum ProviderType: String, Codable, CaseIterable, Identifiable {
    case lmStudio
    case openWebUI

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .lmStudio:  return "LM Studio"
        case .openWebUI: return "Open WebUI"
        }
    }

    var defaultBaseURL: String {
        switch self {
        case .lmStudio:  return "http://localhost:1234/v1"
        case .openWebUI: return ""
        }
    }

    /// Whether this provider type requires an API key (Bearer token).
    var requiresAPIKey: Bool {
        switch self {
        case .lmStudio:  return false
        case .openWebUI: return true
        }
    }
}

/// A user-configured LLM provider. API keys are stored separately in the Keychain.
struct Provider: Identifiable, Codable, Hashable {
    let id: UUID
    /// User-facing display name, e.g. "Work server".
    var name: String
    var type: ProviderType
    /// Full OpenAI-compatible base URL, e.g. "http://localhost:1234/v1".
    var baseURL: String
    /// The model ID selected for use with this provider.
    var model: String
}

extension Provider {
    /// The single default provider seeded on first launch.
    static let defaultList: [Provider] = [
        Provider(
            id: UUID(),
            name: "LM Studio (Local)",
            type: .lmStudio,
            baseURL: ProviderType.lmStudio.defaultBaseURL,
            model: ""
        )
    ]
}
