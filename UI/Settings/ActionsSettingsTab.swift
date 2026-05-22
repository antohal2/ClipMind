import AppKit
import SwiftUI

struct ActionsSettingsTab: View {
    @EnvironmentObject private var appState: AppState

    @State private var selectedID: Action.ID? = nil
    @State private var draft = Action(id: UUID(), name: "", iconSystemName: "sparkles", systemPrompt: "", temperature: 0.5)
    @State private var lastSavedDraft = Action(id: UUID(), name: "", iconSystemName: "sparkles", systemPrompt: "", temperature: 0.5)
    @State private var saveTask: Task<Void, Never>? = nil
    @State private var showSaved = false
    @State private var showDeleteAlert = false
    @State private var showResetAlert = false

    private var actionsStore: ActionsStore { appState.actionsStore }

    var body: some View {
        HSplitView {
            leftPanel
                .frame(minWidth: 180, idealWidth: 220, maxWidth: 300)
            rightPanel
                .frame(minWidth: 320, maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Left panel

    private var leftPanel: some View {
        VStack(spacing: 0) {
            List(selection: $selectedID) {
                ForEach(actionsStore.actions) { action in
                    HStack(spacing: 8) {
                        Image(systemName: action.iconSystemName)
                            .frame(width: 20)
                        Text(action.name)
                    }
                    .tag(action.id)
                }
                .onMove { source, destination in
                    actionsStore.move(from: source, to: destination)
                }
            }
            .listStyle(.sidebar)
            .onChange(of: selectedID) { _, newID in
                commitDraftIfNeeded()
                if let id = newID,
                   let action = actionsStore.actions.first(where: { $0.id == id }) {
                    draft = action
                    lastSavedDraft = action
                }
            }

            Divider()
            actionToolbar
        }
    }

    private var actionToolbar: some View {
        HStack(spacing: 4) {
            Button {
                addAction()
            } label: {
                Image(systemName: "plus")
            }
            .buttonStyle(.borderless)
            .controlSize(.small)

            Button {
                showDeleteAlert = true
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

            Spacer()

            Button("Reset to defaults") {
                showResetAlert = true
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
            .alert("Reset to Defaults", isPresented: $showResetAlert) {
                Button("Reset", role: .destructive) {
                    actionsStore.resetToDefaults()
                    selectedID = nil
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This will replace all actions with the defaults. Continue?")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    private var deleteAlertTitle: String {
        if let id = selectedID,
           let action = actionsStore.actions.first(where: { $0.id == id }) {
            return "Delete '\(action.name)'?"
        }
        return "Delete action?"
    }

    // MARK: - Right panel

    @ViewBuilder
    private var rightPanel: some View {
        if selectedID == nil {
            VStack(spacing: 12) {
                Image(systemName: "arrow.left")
                    .font(.largeTitle)
                    .foregroundStyle(.tertiary)
                Text("Select an action to edit")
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
                        TextField("Action name", text: $draft.name)
                    }

                    Section("Icon") {
                        HStack {
                            let isValidSymbol = NSImage(
                                systemSymbolName: draft.iconSystemName,
                                accessibilityDescription: nil
                            ) != nil
                            if isValidSymbol {
                                Image(systemName: draft.iconSystemName)
                                    .font(.title2)
                                    .frame(width: 32)
                            } else {
                                Image(systemName: "questionmark.circle")
                                    .font(.title2)
                                    .frame(width: 32)
                                    .foregroundStyle(.secondary)
                            }
                            TextField("SF Symbol name", text: $draft.iconSystemName)
                        }
                        Link("Browse SF Symbols",
                             destination: URL(string: "https://developer.apple.com/sf-symbols/")!)
                            .font(.caption)
                    }

                    Section("System Prompt") {
                        TextEditor(text: $draft.systemPrompt)
                            .frame(minHeight: 200)
                            .font(.system(.body, design: .monospaced))
                            .border(Color.secondary.opacity(0.3))
                    }

                    Section("Temperature") {
                        HStack {
                            Slider(value: $draft.temperature, in: 0...1.5, step: 0.1)
                            Text(String(format: "%.1f", draft.temperature))
                                .monospacedDigit()
                                .frame(width: 36)
                        }
                        Text("Lower = more focused. Higher = more creative.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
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

    // MARK: - Helpers

    private func addAction() {
        let newAction = Action(
            id: UUID(),
            name: "New Action",
            iconSystemName: "sparkles",
            systemPrompt: "Transform the text. Return ONLY the transformed text with no preamble, no explanation, no quotes around the output.",
            temperature: 0.5
        )
        actionsStore.add(newAction)
        selectedID = newAction.id
    }

    private func deleteSelected() {
        guard let id = selectedID else { return }
        saveTask?.cancel()
        actionsStore.remove(id: id)
        selectedID = nil
    }

    private func commitDraftIfNeeded() {
        guard selectedID != nil, draft != lastSavedDraft else { return }
        saveTask?.cancel()
        actionsStore.update(draft)
        lastSavedDraft = draft
    }

    private func scheduleSave(_ action: Action) {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            actionsStore.update(action)
            lastSavedDraft = action
            withAnimation { showSaved = true }
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            withAnimation { showSaved = false }
        }
    }
}
