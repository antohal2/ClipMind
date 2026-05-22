import SwiftUI

struct ProvidersSettingsTab: View {
    @EnvironmentObject private var appState: AppState

    @State private var selectedID: Provider.ID? = nil
    @State private var draft = Provider(id: UUID(), name: "", type: .lmStudio, baseURL: "", model: "")
    @State private var lastSavedDraft = Provider(id: UUID(), name: "", type: .lmStudio, baseURL: "", model: "")
    @State private var saveTask: Task<Void, Never>? = nil
    @State private var showSaved = false
    @State private var showDeleteAlert = false
    @State private var showDeleteLastAlert = false

    // Per-provider model fetching state, keyed by draft ID (updated after test)
    @State private var fetchedModels: [UUID: [String]] = [:]
    @State private var testStatus = TestStatus.idle
    @State private var apiKeyDraft = ""
    @State private var apiKeySaved = false
    @State private var apiKeySaveTask: Task<Void, Never>? = nil

    private var store: ProvidersStore { appState.providersStore }

    var body: some View {
        HSplitView {
            leftPanel
                .frame(minWidth: 190, idealWidth: 220, maxWidth: 300)
            rightPanel
                .frame(minWidth: 340, maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Left panel

    private var leftPanel: some View {
        VStack(spacing: 0) {
            List(selection: $selectedID) {
                ForEach(store.providers) { provider in
                    providerRow(provider)
                        .tag(provider.id)
                }
            }
            .listStyle(.sidebar)
            .onChange(of: selectedID) { _, newID in
                commitDraftIfNeeded()
                if let id = newID,
                   let provider = store.providers.first(where: { $0.id == id }) {
                    draft = provider
                    lastSavedDraft = provider
                    testStatus = .idle
                    apiKeyDraft = store.apiKey(for: id) ?? ""
                    apiKeySaved = false
                }
            }

            Divider()
            providerToolbar
        }
    }

    private func providerRow(_ provider: Provider) -> some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(provider.name)
                    .lineLimit(1)
                Text(provider.type.displayName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if provider.id == store.activeProviderID {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color.accentColor)
                    .imageScale(.small)
            }
        }
    }

    private var providerToolbar: some View {
        HStack(spacing: 4) {
            Menu {
                Button("Add LM Studio") { addProvider(type: .lmStudio) }
                Button("Add Open WebUI") { addProvider(type: .openWebUI) }
            } label: {
                Image(systemName: "plus")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .buttonStyle(.borderless)
            .controlSize(.small)

            Button {
                if store.providers.count <= 1 {
                    showDeleteLastAlert = true
                } else {
                    showDeleteAlert = true
                }
            } label: {
                Image(systemName: "minus")
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
            .disabled(selectedID == nil)
            .alert(deleteAlertTitle, isPresented: $showDeleteAlert) {
                Button("Delete", role: .destructive) { deleteSelected() }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Cannot Delete", isPresented: $showDeleteLastAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("You must have at least one provider.")
            }

            Spacer()

            Button("Set as Active") {
                if let id = selectedID {
                    store.setActive(id)
                }
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
            .disabled(selectedID == nil || selectedID == store.activeProviderID)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    private var deleteAlertTitle: String {
        if let id = selectedID,
           let provider = store.providers.first(where: { $0.id == id }) {
            return "Delete '\(provider.name)'?"
        }
        return "Delete provider?"
    }

    // MARK: - Right panel

    @ViewBuilder
    private var rightPanel: some View {
        if selectedID == nil {
            VStack(spacing: 12) {
                Image(systemName: "arrow.left")
                    .font(.largeTitle)
                    .foregroundStyle(.tertiary)
                Text("Select a provider to edit")
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            editForm
        }
    }

    private var editForm: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Form {
                    Section("Name") {
                        TextField("Provider name", text: $draft.name)
                    }

                    Section("Type") {
                        Picker("Type", selection: $draft.type) {
                            ForEach(ProviderType.allCases) { type in
                                Text(type.displayName).tag(type)
                            }
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: draft.type) { _, newType in
                            if draft.baseURL.isEmpty || draft.baseURL == lastSavedDraft.type.defaultBaseURL {
                                draft.baseURL = newType.defaultBaseURL
                            }
                        }
                    }

                    Section("Base URL") {
                        TextField("https://…", text: $draft.baseURL)
                        urlValidationCaption
                    }

                    if draft.type.requiresAPIKey {
                        Section("API Key") {
                            HStack {
                                SecureField("Bearer token", text: $apiKeyDraft)
                                    .onSubmit { saveAPIKey() }
                                Button("Save") { saveAPIKey() }
                                    .buttonStyle(.borderless)
                                if apiKeySaved {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.green)
                                        .transition(.opacity)
                                }
                            }
                            Text("Stored securely in the Keychain.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Section("Connection") {
                        HStack(spacing: 12) {
                            Button("Test Connection") { runConnectionTest() }
                            Button("Refresh Models") { runConnectionTest() }
                                .buttonStyle(.borderless)
                            testStatusView
                        }
                        Picker("Model", selection: $draft.model) {
                            let models = fetchedModels[draft.id] ?? []
                            if models.isEmpty {
                                Text("(test connection to load models)").tag("")
                            } else {
                                ForEach(models, id: \.self) { model in
                                    Text(model).tag(model)
                                }
                            }
                        }
                    }
                }
                .formStyle(.grouped)

                if showSaved {
                    Text("Saved ✓")
                        .font(.caption)
                        .foregroundStyle(.green)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)
                        .transition(.opacity)
                }
            }
        }
        .onChange(of: draft) { _, newDraft in
            scheduleSave(newDraft)
        }
    }

    // MARK: - URL validation

    @ViewBuilder
    private var urlValidationCaption: some View {
        let urlString = draft.baseURL
        if let url = URL(string: urlString), let scheme = url.scheme,
           (scheme == "http" || scheme == "https") {
            if draft.type == .openWebUI && scheme == "http" {
                let host = url.host ?? ""
                let isLocal = host == "localhost" || host == "127.0.0.1"
                if !isLocal {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text("API key will be sent over an unencrypted connection. Use HTTPS or a trusted local network.")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                } else {
                    validCaption
                }
            } else {
                validCaption
            }
        } else if !urlString.isEmpty {
            HStack(spacing: 4) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.red)
                Text("Must start with http:// or https://")
                    .font(.caption)
            }
        }
    }

    private var validCaption: some View {
        HStack(spacing: 4) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
            Text("Valid URL")
                .font(.caption)
        }
    }

    // MARK: - Test status view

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

    // MARK: - Helpers

    private func addProvider(type: ProviderType) {
        let newProvider = Provider(
            id: UUID(),
            name: type == .lmStudio ? "LM Studio" : "Open WebUI",
            type: type,
            baseURL: type.defaultBaseURL,
            model: ""
        )
        store.add(newProvider)
        selectedID = newProvider.id
    }

    private func deleteSelected() {
        guard let id = selectedID else { return }
        saveTask?.cancel()
        store.remove(id: id)
        selectedID = nil
    }

    private func commitDraftIfNeeded() {
        guard selectedID != nil, draft != lastSavedDraft else { return }
        saveTask?.cancel()
        store.update(draft)
        lastSavedDraft = draft
    }

    private func scheduleSave(_ provider: Provider) {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            store.update(provider)
            lastSavedDraft = provider
            withAnimation { showSaved = true }
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            withAnimation { showSaved = false }
        }
    }

    private func saveAPIKey() {
        store.setAPIKey(apiKeyDraft, for: draft.id)
        apiKeySaveTask?.cancel()
        apiKeySaveTask = Task {
            withAnimation { apiKeySaved = true }
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            withAnimation { apiKeySaved = false }
        }
    }

    private func runConnectionTest() {
        // Commit any unsaved name/URL changes before testing.
        saveTask?.cancel()
        store.update(draft)
        lastSavedDraft = draft

        // Save API key if it has been typed but not yet committed.
        if draft.type.requiresAPIKey {
            store.setAPIKey(apiKeyDraft, for: draft.id)
        }

        testStatus = .testing
        let testProvider = draft
        let apiKey = store.apiKey(for: testProvider.id)
        let timeout = appState.settings.requestTimeout

        Task {
            do {
                let tempClient = LLMClient(
                    providerProvider: { testProvider },
                    apiKeyProvider: { _ in apiKey },
                    timeoutProvider: { timeout }
                )
                let models = try await tempClient.listModels()
                testStatus = .success(models.count)
                fetchedModels[testProvider.id] = models
                if draft.model.isEmpty, let first = models.first {
                    draft.model = first
                }
            } catch let error as LLMError {
                testStatus = .failure(error.errorDescription ?? error.localizedDescription)
            } catch {
                testStatus = .failure(error.localizedDescription)
            }
        }
    }
}
