import Foundation
import SwiftUI

enum SettingsKeys {
    // Legacy keys — kept for migration from v1.0; no longer written by new code.
    static let baseURL          = "clipmind.baseURL"
    static let currentModel     = "clipmind.currentModel"

    static let autoPaste           = "clipmind.autoPaste"
    static let requestTimeout      = "clipmind.requestTimeout"
    static let openPickerLogged    = "clipmind.openPickerLogged"
    static let playSounds          = "clipmind.playSounds"
    static let activeProviderID    = "clipmind.activeProviderID"
}

/// Persists and publishes user-facing settings via AppStorage (UserDefaults).
final class Settings: ObservableObject {
    @AppStorage(SettingsKeys.autoPaste) var autoPaste: Bool = true
    @AppStorage(SettingsKeys.requestTimeout) var requestTimeout: Double = 60
    @AppStorage(SettingsKeys.playSounds) var playSounds: Bool = true
}
