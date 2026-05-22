import Foundation

final class AppState: ObservableObject {
    var actionsStore: ActionsStore
    var settings: Settings
    var client: LMStudioClient

    init() {
        actionsStore = ActionsStore()
        let s = Settings()
        settings = s
        client = LMStudioClient(
            baseURLProvider: {
                let stored = UserDefaults.standard.string(forKey: SettingsKeys.baseURL) ?? ""
                return URL(string: stored) ?? URL(string: "http://localhost:1234/v1")!
            },
            timeoutProvider: {
                let t = UserDefaults.standard.double(forKey: SettingsKeys.requestTimeout)
                return t > 0 ? t : 60
            }
        )
    }
}
