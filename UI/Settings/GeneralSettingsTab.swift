import AppKit
import ApplicationServices
import KeyboardShortcuts
import ServiceManagement
import SwiftUI

struct GeneralSettingsTab: View {
    @EnvironmentObject private var appState: AppState

    @State private var launchAtLogin = false
    @State private var launchAtLoginError: String? = nil
    @State private var isAccessibilityGranted = AXIsProcessTrusted()

    var body: some View {
        Form {
            Section("Launch") {
                Toggle("Launch at login", isOn: Binding(
                    get: { launchAtLogin },
                    set: { toggleLaunchAtLogin($0) }
                ))
                if let error = launchAtLoginError {
                    Text(error)
                        .foregroundStyle(.red)
                        .font(.caption)
                }
            }

            Section("Behavior") {
                Toggle("Auto-paste result after confirmation", isOn: $appState.settings.autoPaste)
                Toggle("Play sound on success", isOn: $appState.settings.playSounds)
            }

            Section("Hotkey") {
                KeyboardShortcuts.Recorder("Open Clipboard Assistant:", name: .openPicker)
                Text("Press the keys you want to use, or ⌫ to clear.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Permissions") {
                HStack {
                    Image(systemName: isAccessibilityGranted
                          ? "checkmark.circle.fill"
                          : "exclamationmark.triangle.fill")
                        .foregroundStyle(isAccessibilityGranted ? Color.green : Color.orange)
                    Text(isAccessibilityGranted ? "Accessibility: Granted" : "Accessibility: Not granted")
                }
                Button("Open System Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            isAccessibilityGranted = AXIsProcessTrusted()
        }
        .task {
            while !Task.isCancelled {
                isAccessibilityGranted = AXIsProcessTrusted()
                try? await Task.sleep(for: .milliseconds(1500))
            }
        }
    }

    private func toggleLaunchAtLogin(_ enable: Bool) {
        do {
            if enable {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = SMAppService.mainApp.status == .enabled
            launchAtLoginError = nil
        } catch {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            launchAtLoginError = error.localizedDescription
        }
    }
}
