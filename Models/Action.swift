import Foundation

/// A user-defined transformation action applied to clipboard text via the LLM.
struct Action: Identifiable, Codable, Hashable {
    let id: UUID
    var name: String
    var iconSystemName: String
    var systemPrompt: String
    var temperature: Double
}

extension Action {
    /// The six built-in actions loaded from DefaultActions.json.
    static let defaults: [Action] = {
        guard
            let url = Bundle.main.url(forResource: "DefaultActions", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let actions = try? JSONDecoder().decode([Action].self, from: data)
        else {
            return []
        }
        return actions
    }()
}
