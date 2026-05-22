import AppKit
import SwiftUI
import os

private let logger = Logger(subsystem: "com.clipmind.app", category: "App")

@main
struct ClipMindApp: App {
    @StateObject private var appState: AppState
    private let hotkeyService: HotkeyService

    init() {
        let store = AppState()
        _appState = StateObject(wrappedValue: store)

        hotkeyService = HotkeyService { @MainActor in
            let clipboard = ClipboardService.shared.currentText()

            ActionPickerWindowController.shared.toggle(
                actions: store.actionsStore.actions,
                clipboardText: clipboard,
                activeProviderName: store.providersStore.activeProvider.name,
                onPick: { action in
                    Task { @MainActor in
                        let anchorFrame = ActionPickerWindowController.shared.window?.frame
                            ?? NSRect(x: 100, y: 100, width: 360, height: 420)

                        guard let clipboardText = clipboard, !clipboardText.isEmpty else {
                            ResponseWindowController.shared.showError(
                                "Clipboard is empty",
                                anchorFrame: anchorFrame
                            )
                            return
                        }

                        let activeProvider = store.providersStore.activeProvider
                        let currentModel = activeProvider.model
                        guard !currentModel.isEmpty else {
                            ResponseWindowController.shared.showError(
                                "No model selected. Open Settings → Providers, select a provider, test the connection, and pick a model.",
                                anchorFrame: anchorFrame
                            )
                            return
                        }

                        let baseURL = activeProvider.baseURL
                        let text = clipboardText
                        let systemPrompt = action.systemPrompt
                        let temperature = action.temperature
                        let client = store.client

                        let makeTask: @Sendable () -> Task<String, Error> = {
                            let model = store.providersStore.activeProvider.model
                            return Task {
                                try await client.complete(
                                    model: model,
                                    systemPrompt: systemPrompt,
                                    userMessage: text,
                                    temperature: temperature
                                )
                            }
                        }

                        ResponseWindowController.shared.show(
                            actionName: action.name,
                            modelName: currentModel,
                            baseURL: baseURL,
                            anchorFrame: anchorFrame,
                            makeTask: makeTask,
                            onConfirm: { result in
                                ClipboardService.shared.setText(result)
                                let autoPaste = store.settings.autoPaste
                                if autoPaste {
                                    Task { await ClipboardService.shared.paste() }
                                }
                            }
                        )
                    }
                }
            )
        }

        setupAccessibilityNotification()
        showOnboardingIfNeeded(appState: store)
    }

    var body: some Scene {
        MenuBarExtra("ClipMind", systemImage: "brain.head.profile") {
            MenuBarView()
                .environmentObject(appState)
        }
        .menuBarExtraStyle(.menu)

        SwiftUI.Settings {
            SettingsView()
                .environmentObject(appState)
        }
        .windowResizability(.contentSize)
    }

    // MARK: - Private

    private func setupAccessibilityNotification() {
        NotificationCenter.default.addObserver(
            forName: .clipMindAccessibilityMissing,
            object: nil,
            queue: .main
        ) { _ in
            let alert = NSAlert()
            alert.messageText = "Accessibility Permission Required"
            alert.informativeText = "ClipMind needs Accessibility permission to paste into other apps. Open System Settings → Privacy & Security → Accessibility, and enable ClipMind."
            alert.addButton(withTitle: "Open System Settings")
            alert.addButton(withTitle: "Later")

            let response = alert.runModal()
            if response == .alertFirstButtonReturn,
               let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    private func showOnboardingIfNeeded(appState: AppState) {
        guard !UserDefaults.standard.bool(forKey: "clipmind.didCompleteOnboarding") else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            OnboardingWindowController.shared.show(appState: appState)
        }
    }
}
