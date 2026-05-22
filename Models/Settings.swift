import Foundation
import SwiftUI

enum SettingsKeys {
    static let baseURL          = "clipmind.baseURL"
    static let currentModel     = "clipmind.currentModel"
    static let autoPaste        = "clipmind.autoPaste"
    static let requestTimeout   = "clipmind.requestTimeout"
    static let openPickerLogged = "clipmind.openPickerLogged"
    static let playSounds       = "clipmind.playSounds"
}

/// Persists and publishes user-facing settings via AppStorage (UserDefaults).
final class Settings: ObservableObject {
    @AppStorage(SettingsKeys.baseURL) var baseURL: String = "http://localhost:1234/v1"
    @AppStorage(SettingsKeys.currentModel) var currentModel: String = ""
    @AppStorage(SettingsKeys.autoPaste) var autoPaste: Bool = true
    @AppStorage(SettingsKeys.requestTimeout) var requestTimeout: Double = 60
    @AppStorage(SettingsKeys.playSounds) var playSounds: Bool = true
}
