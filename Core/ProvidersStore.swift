import Foundation
import os

/// Persists and publishes the user's list of LLM providers.
///
/// Provider list is saved to ~/Library/Application Support/ClipMind/providers.json.
/// API keys are stored separately in the Keychain; they never appear in providers.json.
///
/// **Migration from v1.0:** If providers.json is absent but the legacy
/// `clipmind.baseURL` / `clipmind.currentModel` UserDefaults keys exist,
/// a single LM Studio provider is created from those values and providers.json
/// is written. The legacy keys are left in place but are no longer read.
final class ProvidersStore: ObservableObject {
    @Published private(set) var providers: [Provider]
    @Published var activeProviderID: UUID {
        didSet {
            UserDefaults.standard.set(activeProviderID.uuidString, forKey: SettingsKeys.activeProviderID)
        }
    }

    private let fileURL: URL
    private let keychain = KeychainStore()
    private let logger = Logger(subsystem: "com.clipmind.app", category: "ProvidersStore")

    init() {
        let support = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ClipMind", isDirectory: true)

        fileURL = support.appendingPathComponent("providers.json")

        // Use a local to satisfy Swift's definite-initialization rules before
        // reading any other stored property.
        let loaded: [Provider]
        if let fromDisk = Self.load(from: fileURL), !fromDisk.isEmpty {
            loaded = fromDisk
        } else if Self.hasLegacySettings() {
            loaded = Self.migrateFromLegacy()
        } else {
            loaded = Provider.defaultList
        }
        providers = loaded

        // Restore persisted active ID, falling back to first provider.
        let storedIDString = UserDefaults.standard.string(forKey: SettingsKeys.activeProviderID)
        let storedID = storedIDString.flatMap { UUID(uuidString: $0) }

        if let id = storedID, loaded.contains(where: { $0.id == id }) {
            activeProviderID = id
        } else {
            activeProviderID = loaded[0].id
        }

        // Write providers.json if it didn't exist (first launch / migration).
        if Self.load(from: fileURL) == nil {
            save()
        }
    }

    // MARK: - Computed

    /// The currently active provider, falling back to the first provider if the stored ID is stale.
    var activeProvider: Provider {
        providers.first(where: { $0.id == activeProviderID }) ?? providers[0]
    }

    // MARK: - Mutations

    func add(_ provider: Provider) {
        providers.append(provider)
        save()
    }

    func remove(id: UUID) {
        providers.removeAll { $0.id == id }
        try? keychain.deleteKey(for: id)
        save()
    }

    func update(_ provider: Provider) {
        guard let index = providers.firstIndex(where: { $0.id == provider.id }) else { return }
        providers[index] = provider
        save()
    }

    func setActive(_ id: UUID) {
        guard providers.contains(where: { $0.id == id }) else { return }
        activeProviderID = id
    }

    // MARK: - Keychain passthrough

    func apiKey(for id: UUID) -> String? {
        keychain.key(for: id)
    }

    func setAPIKey(_ key: String, for id: UUID) {
        try? keychain.setKey(key, for: id)
    }

    // MARK: - Reset

    /// Replaces all providers with the default list and removes all stored Keychain keys.
    func resetToDefaults() {
        for provider in providers {
            try? keychain.deleteKey(for: provider.id)
        }
        providers = Provider.defaultList
        activeProviderID = providers[0].id
        save()
    }

    // MARK: - Private

    private static func load(from url: URL) -> [Provider]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode([Provider].self, from: data)
    }

    private func save() {
        do {
            let directory = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder.pretty.encode(providers)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            logger.error("Failed to save providers: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - Migration

    private static func hasLegacySettings() -> Bool {
        UserDefaults.standard.object(forKey: SettingsKeys.baseURL) != nil
            || UserDefaults.standard.object(forKey: SettingsKeys.currentModel) != nil
    }

    private static func migrateFromLegacy() -> [Provider] {
        let baseURL = UserDefaults.standard.string(forKey: SettingsKeys.baseURL)
            ?? ProviderType.lmStudio.defaultBaseURL
        let model = UserDefaults.standard.string(forKey: SettingsKeys.currentModel) ?? ""

        return [
            Provider(
                id: UUID(),
                name: "LM Studio (Local)",
                type: .lmStudio,
                baseURL: baseURL,
                model: model
            )
        ]
    }
}

private extension JSONEncoder {
    static let pretty: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()
}
