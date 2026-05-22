import Foundation

final class AppState: ObservableObject {
    var actionsStore: ActionsStore
    var providersStore: ProvidersStore
    var settings: Settings
    let client: LLMClient

    init() {
        actionsStore = ActionsStore()
        let ps = ProvidersStore()
        providersStore = ps
        let s = Settings()
        settings = s

        client = LLMClient(
            providerProvider: { ps.activeProvider },
            apiKeyProvider: { id in ps.apiKey(for: id) },
            timeoutProvider: {
                let t = UserDefaults.standard.double(forKey: SettingsKeys.requestTimeout)
                return t > 0 ? t : 60
            }
        )
    }
}
