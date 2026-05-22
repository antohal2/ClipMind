import SwiftUI

struct AdvancedSettingsTab: View {
    @EnvironmentObject private var appState: AppState

    @State private var showResetAlert = false

    var body: some View {
        Form {
            requestSection
            resetSection
            aboutSection
        }
        .formStyle(.grouped)
    }

    // MARK: - Request section

    private var requestSection: some View {
        Section("Request Timeout") {
            HStack {
                Slider(
                    value: Binding(
                        get: { appState.settings.requestTimeout },
                        set: { appState.settings.requestTimeout = $0 }
                    ),
                    in: 5...300,
                    step: 5
                )
                Text("\(Int(appState.settings.requestTimeout)) seconds")
                    .monospacedDigit()
                    .frame(width: 90)
            }
        }
    }

    // MARK: - Reset section

    private var resetSection: some View {
        Section("Reset") {
            Button("Reset All Settings") {
                showResetAlert = true
            }
            .foregroundStyle(.red)
            .alert("Reset All Settings", isPresented: $showResetAlert) {
                Button("Reset", role: .destructive) { resetAll() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This will clear all settings, restore default actions, and reset providers to the default LM Studio provider. Continue?")
            }
        }
    }

    // MARK: - About section

    private var aboutSection: some View {
        Section("About") {
            LabeledContent(
                "Version",
                value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
            )
            LabeledContent(
                "Build",
                value: Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
            )
            Link("GitHub", destination: URL(string: "https://github.com/your-handle/clipmind")!)
        }
    }

    // MARK: - Actions

    private func resetAll() {
        let dict = UserDefaults.standard.dictionaryRepresentation()
        for key in dict.keys where key.hasPrefix("clipmind.") {
            UserDefaults.standard.removeObject(forKey: key)
        }
        appState.actionsStore.resetToDefaults()
        appState.providersStore.resetToDefaults()
    }
}
