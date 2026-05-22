import AppKit
import SwiftUI

struct MenuBarView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        Button("Open Clipboard Assistant") { }
            .keyboardShortcut(KeyEquivalent(" "), modifiers: [.command, .shift])
        Divider()

        providerMenu

        Divider()
        Button("About ClipMind") {
            NSApp.activate(ignoringOtherApps: true)
            NSApp.orderFrontStandardAboutPanel(options: [
                .applicationName: "ClipMind",
                .applicationVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? "1.0",
                .version: Bundle.main.infoDictionary?["CFBundleVersion"] ?? "1",
                .credits: NSAttributedString(
                    string: "A menu bar utility for local LLM actions.\nhttps://github.com/your-handle/clipmind"
                )
            ])
        }
        Button("Check Connection") {
            Task {
                do {
                    let models = try await appState.client.listModels()
                    await MainActor.run {
                        let list = models.prefix(5).joined(separator: ", ")
                        let suffix = models.count > 5 ? " …" : ""
                        showAlert(
                            title: "Connected",
                            message: "Found \(models.count) model(s): \(list)\(suffix)"
                        )
                    }
                } catch {
                    await MainActor.run {
                        showAlert(title: "Cannot Connect", message: error.localizedDescription)
                    }
                }
            }
        }
        Divider()
        SettingsLink { Text("Settings…") }
        Divider()
        Button("Quit ClipMind") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
#if DEBUG
        Divider()
        Button("Debug: Show Picker") {
            let clipboard = NSPasteboard.general.string(forType: .string)
            ActionPickerWindowController.shared.toggle(
                actions: appState.actionsStore.actions,
                clipboardText: clipboard,
                activeProviderName: appState.providersStore.activeProvider.name,
                onPick: { _ in }
            )
        }
#endif
    }

    // MARK: - Provider submenu

    @ViewBuilder
    private var providerMenu: some View {
        let providers = appState.providersStore.providers
        let activeID = appState.providersStore.activeProviderID

        Menu("Provider") {
            ForEach(providers) { provider in
                Button {
                    appState.providersStore.setActive(provider.id)
                } label: {
                    if provider.id == activeID {
                        Label(provider.name, systemImage: "checkmark")
                    } else {
                        Text(provider.name)
                    }
                }
            }
            Divider()
            SettingsLink {
                Text("Manage Providers…")
            }
        }
    }

    // MARK: - Helpers

    private func showAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}
