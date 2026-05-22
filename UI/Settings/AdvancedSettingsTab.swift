import SwiftUI

struct AdvancedSettingsTab: View {
    @EnvironmentObject private var appState: AppState

    @State private var testStatus = TestStatus.idle
    @State private var availableModels: [String] = []
    @State private var showResetAlert = false

    var body: some View {
        Form {
            lmStudioSection
            requestSection
            resetSection
            aboutSection
        }
        .formStyle(.grouped)
    }

    // MARK: - LM Studio section

    private var baseURLBinding: Binding<String> {
        Binding(
            get: { appState.settings.baseURL },
            set: { appState.settings.baseURL = $0 }
        )
    }

    private var currentModelBinding: Binding<String> {
        Binding(
            get: { appState.settings.currentModel },
            set: { appState.settings.currentModel = $0 }
        )
    }

    private var lmStudioSection: some View {
        Section("LM Studio") {
            TextField("Base URL", text: baseURLBinding)
            urlValidationRow

            HStack(spacing: 12) {
                Button("Test Connection") { runConnectionTest() }
                testStatusView
            }

            HStack {
                Picker("Model", selection: currentModelBinding) {
                    if availableModels.isEmpty {
                        Text("(none loaded — click Test Connection)").tag("")
                    } else {
                        ForEach(availableModels, id: \.self) { model in
                            Text(model).tag(model)
                        }
                    }
                }
                Button("Refresh") { runConnectionTest() }
                    .buttonStyle(.borderless)
            }
        }
    }

    private var urlValidationRow: some View {
        let urlString = appState.settings.baseURL
        let isValid: Bool = {
            guard let url = URL(string: urlString) else { return false }
            let scheme = url.scheme ?? ""
            return scheme == "http" || scheme == "https"
        }()

        return HStack(spacing: 4) {
            if isValid {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text("Valid URL")
                    .font(.caption)
            } else {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.red)
                Text("Must start with http:// or https://")
                    .font(.caption)
            }
        }
    }

    @ViewBuilder
    private var testStatusView: some View {
        switch testStatus {
        case .idle:
            EmptyView()
        case .testing:
            ProgressView()
                .controlSize(.small)
        case .success(let count):
            HStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text("Connected. Found \(count) model(s).")
                    .font(.caption)
            }
        case .failure(let message):
            HStack(spacing: 4) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.red)
                Text(message)
                    .font(.caption)
                    .lineLimit(2)
            }
        }
    }

    // MARK: - Request section

    private var requestTimeoutBinding: Binding<Double> {
        Binding(
            get: { appState.settings.requestTimeout },
            set: { appState.settings.requestTimeout = $0 }
        )
    }

    private var requestSection: some View {
        Section("Request Timeout") {
            HStack {
                Slider(value: requestTimeoutBinding, in: 5...300, step: 5)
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
                Text("This will clear all settings and restore default actions. Continue?")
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

    private func runConnectionTest() {
        testStatus = .testing
        Task {
            do {
                let models = try await appState.client.listModels()
                testStatus = .success(models.count)
                availableModels = models
            } catch let error as LMStudioError {
                testStatus = .failure(error.errorDescription ?? error.localizedDescription)
            } catch {
                testStatus = .failure(error.localizedDescription)
            }
        }
    }

    private func resetAll() {
        let dict = UserDefaults.standard.dictionaryRepresentation()
        for key in dict.keys where key.hasPrefix("clipmind.") {
            UserDefaults.standard.removeObject(forKey: key)
        }
        appState.actionsStore.resetToDefaults()
        testStatus = .idle
        availableModels = []
    }
}

// MARK: - TestStatus

enum TestStatus {
    case idle
    case testing
    case success(Int)
    case failure(String)
}
