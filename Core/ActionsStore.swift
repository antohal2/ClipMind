import Foundation
import os

/// Persists and publishes the user's list of LLM actions.
final class ActionsStore: ObservableObject {
    @Published private(set) var actions: [Action]

    private let fileURL: URL
    private let logger = Logger(subsystem: "com.clipmind.app", category: "ActionsStore")

    init() {
        let support = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ClipMind", isDirectory: true)

        fileURL = support.appendingPathComponent("actions.json")

        if let loaded = Self.load(from: fileURL) {
            actions = loaded
        } else {
            actions = Action.defaults
            // Directory and initial file are created on the first save.
            save()
        }
    }

    /// Appends a new action and persists.
    func add(_ action: Action) {
        actions.append(action)
        save()
    }

    /// Removes the action with the given id and persists.
    func remove(id: UUID) {
        actions.removeAll { $0.id == id }
        save()
    }

    /// Replaces a matching action (by id) and persists.
    func update(_ action: Action) {
        guard let index = actions.firstIndex(where: { $0.id == action.id }) else { return }
        actions[index] = action
        save()
    }

    /// Moves actions at `source` offsets to `destination` and persists.
    func move(from source: IndexSet, to destination: Int) {
        actions.move(fromOffsets: source, toOffset: destination)
        save()
    }

    /// Replaces all actions with the built-in defaults and persists.
    func resetToDefaults() {
        actions = Action.defaults
        save()
    }

    // MARK: - Private

    private static func load(from url: URL) -> [Action]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode([Action].self, from: data)
    }

    private func save() {
        do {
            let directory = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder.pretty.encode(actions)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            logger.error("Failed to save actions: \(error.localizedDescription, privacy: .public)")
        }
    }
}

private extension JSONEncoder {
    static let pretty: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()
}
