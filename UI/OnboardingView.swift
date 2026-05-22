import AppKit
import ApplicationServices
import QuartzCore
import SwiftUI

// MARK: - Window controller

/// Manages the first-launch onboarding wizard window.
final class OnboardingWindowController: NSWindowController, NSWindowDelegate {
    static let shared = OnboardingWindowController()

    private init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 480),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.level = .floating
        window.center()

        super.init(window: window)
        window.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// Shows the onboarding wizard, injecting the provided AppState as an environment object.
    func show(appState: AppState) {
        let contentView = OnboardingView(
            onStepChange: { [weak self] step in
                self?.window?.standardWindowButton(.closeButton)?.isHidden = (step == 2)
            },
            onFinish: { [weak self] in
                self?.finish()
            }
        )
        .environmentObject(appState)

        window?.contentView = NSHostingView(rootView: AnyView(contentView))
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        UserDefaults.standard.set(true, forKey: "clipmind.didCompleteOnboarding")
        return true
    }

    private func finish() {
        UserDefaults.standard.set(true, forKey: "clipmind.didCompleteOnboarding")
        pulseMenuBarIcon()
        window?.orderOut(nil)
    }

    private func pulseMenuBarIcon() {
        for window in NSApp.windows {
            guard window.className.contains("StatusBar"),
                  let contentView = window.contentView,
                  let button = firstButton(in: contentView) else { continue }
            button.wantsLayer = true
            guard let layer = button.layer else { break }
            let animation = CAKeyframeAnimation(keyPath: "opacity")
            animation.values = [1.0, 0.3, 1.0, 0.3, 1.0]
            animation.keyTimes = [0, 0.15, 0.3, 0.45, 0.6]
            animation.duration = 0.6
            animation.isRemovedOnCompletion = true
            layer.add(animation, forKey: "clipmind.pulse")
            break
        }
    }

    private func firstButton(in view: NSView) -> NSButton? {
        if let button = view as? NSButton { return button }
        for sub in view.subviews {
            if let found = firstButton(in: sub) { return found }
        }
        return nil
    }
}

// MARK: - SwiftUI view

struct OnboardingView: View {
    @EnvironmentObject private var appState: AppState

    let onStepChange: (Int) -> Void
    let onFinish: () -> Void

    @State private var currentStep = 1
    @State private var isAccessibilityGranted = AXIsProcessTrusted()

    // Step 2 state
    @State private var chosenType: ProviderType? = nil
    @State private var remoteURL = ""
    @State private var remoteAPIKey = ""
    @State private var testStatus = TestStatus.idle

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            stepContent
            Spacer()
            Divider()
            footer
        }
        .frame(width: 560, height: 480)
        .onChange(of: currentStep) { _, newStep in
            onStepChange(newStep)
        }
        .task(id: currentStep) {
            guard currentStep == 3 else { return }
            while !Task.isCancelled {
                isAccessibilityGranted = AXIsProcessTrusted()
                try? await Task.sleep(for: .milliseconds(1500))
            }
        }
    }

    // MARK: - Step content

    @ViewBuilder
    private var stepContent: some View {
        switch currentStep {
        case 1:  step1
        case 2:  step2
        default: step3
        }
    }

    // MARK: Step 1 — Welcome

    private var step1: some View {
        VStack(spacing: 20) {
            Image(systemName: "brain.head.profile")
                .font(.system(size: 64))
                .foregroundStyle(.tint)

            Text("Welcome to ClipMind")
                .font(.largeTitle)
                .bold()

            Text("A menu bar assistant for your clipboard, powered by an LLM server. Your text stays on your network.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 40)

            Button("Get Started") { currentStep = 2 }
                .buttonStyle(.borderedProminent)
                .padding(.top, 8)

            stepIndicator
        }
        .padding(40)
    }

    // MARK: Step 2 — Connect to LLM

    private var step2: some View {
        VStack(spacing: 20) {
            Image(systemName: "server.rack")
                .font(.system(size: 48))
                .foregroundStyle(.tint)

            Text("Connect to an LLM Server")
                .font(.title)
                .bold()

            Text("ClipMind talks to an OpenAI-compatible LLM server. You can use a local one (LM Studio) or a remote one (Open WebUI).")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 20)
                .fixedSize(horizontal: false, vertical: true)

            if chosenType == nil {
                providerTypePicker
            } else if chosenType == .lmStudio {
                lmStudioSetup
            } else {
                openWebUISetup
            }

            stepIndicator

            HStack {
                if chosenType != nil {
                    Button("Back") {
                        chosenType = nil
                        testStatus = .idle
                    }
                } else {
                    Button("Skip") { currentStep = 3 }
                }
                Spacer()
                Button("Next") { currentStep = 3 }
                    .buttonStyle(.borderedProminent)
                    .disabled(chosenType == .openWebUI && !step2CanProceed)
            }
            .frame(maxWidth: 440)
        }
        .padding(40)
    }

    private var step2CanProceed: Bool {
        if case .success = testStatus { return true }
        return false
    }

    private var providerTypePicker: some View {
        HStack(spacing: 16) {
            providerTypeButton(
                title: "LM Studio",
                subtitle: "Local, free",
                icon: "desktopcomputer",
                type: .lmStudio
            )
            providerTypeButton(
                title: "Open WebUI",
                subtitle: "Remote server",
                icon: "network",
                type: .openWebUI
            )
        }
    }

    private func providerTypeButton(title: String, subtitle: String, icon: String, type: ProviderType) -> some View {
        Button {
            chosenType = type
            testStatus = .idle
            if type == .lmStudio {
                configureLocalProvider()
            }
        } label: {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 32))
                    .foregroundStyle(.tint)
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 150, height: 100)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    private var lmStudioSetup: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 8) {
                Text("1.").bold()
                HStack(spacing: 0) {
                    Text("Download LM Studio from ")
                    Link("lmstudio.ai", destination: URL(string: "https://lmstudio.ai")!)
                }
            }
            HStack(alignment: .top, spacing: 8) {
                Text("2.").bold()
                Text("Load a model — we recommend Qwen2.5-7B-Instruct")
            }
            HStack(alignment: .top, spacing: 8) {
                Text("3.").bold()
                Text("Open the Developer tab and click Start Server")
            }

            HStack(spacing: 12) {
                Button("Test Connection") { runLMStudioTest() }
                step2StatusView
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: 440, alignment: .leading)
    }

    private var openWebUISetup: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Base URL (e.g. https://my-server.example.com/api)", text: $remoteURL)
                .textFieldStyle(.roundedBorder)
            SecureField("API Key (Bearer token)", text: $remoteAPIKey)
                .textFieldStyle(.roundedBorder)

            HStack(spacing: 12) {
                Button("Test Connection") { runOpenWebUITest() }
                step2StatusView
            }
            .padding(.top, 4)

            Text("Connection required to continue.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: 440, alignment: .leading)
    }

    @ViewBuilder
    private var step2StatusView: some View {
        switch testStatus {
        case .idle:
            EmptyView()
        case .testing:
            ProgressView().controlSize(.small)
        case .success(let count):
            HStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text("Connected. Found \(count) model(s).").font(.caption)
            }
        case .failure(let message):
            HStack(spacing: 4) {
                Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
                Text(message).font(.caption).lineLimit(2)
            }
        }
    }

    // MARK: Step 3 — Accessibility

    private var step3: some View {
        VStack(spacing: 20) {
            Image(systemName: "lock.shield")
                .font(.system(size: 48))
                .foregroundStyle(.tint)

            Text("Grant Accessibility Permission")
                .font(.title)
                .bold()

            Text("ClipMind needs Accessibility permission to paste results into other apps after you confirm them.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 40)

            HStack(spacing: 8) {
                Image(systemName: isAccessibilityGranted
                      ? "checkmark.circle.fill"
                      : "xmark.circle.fill")
                    .foregroundStyle(isAccessibilityGranted ? Color.green : Color.orange)
                Text(isAccessibilityGranted ? "Accessibility granted" : "Not granted yet")
            }

            Button("Grant Access") {
                ClipboardService.shared.requestAccessibilityPermission()
            }

            stepIndicator

            HStack {
                Spacer()
                Button("Finish") { onFinish() }
                    .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: 400)
        }
        .padding(40)
    }

    // MARK: - Step indicator

    private var stepIndicator: some View {
        HStack(spacing: 8) {
            ForEach(1...3, id: \.self) { step in
                Circle()
                    .fill(step == currentStep ? Color.accentColor : Color.secondary.opacity(0.3))
                    .frame(width: 8, height: 8)
            }
        }
    }

    // MARK: - Footer

    private var footer: some View {
        Text("Hotkey: ⌘⇧Space  •  Quit from menu bar")
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.vertical, 10)
    }

    // MARK: - Actions

    private func configureLocalProvider() {
        // Ensure there's at least the default LM Studio provider.
        if appState.providersStore.providers.allSatisfy({ $0.type != .lmStudio }) {
            let p = Provider(
                id: UUID(),
                name: "LM Studio (Local)",
                type: .lmStudio,
                baseURL: ProviderType.lmStudio.defaultBaseURL,
                model: ""
            )
            appState.providersStore.add(p)
            appState.providersStore.setActive(p.id)
        } else if let local = appState.providersStore.providers.first(where: { $0.type == .lmStudio }) {
            appState.providersStore.setActive(local.id)
        }
    }

    private func runLMStudioTest() {
        testStatus = .testing
        Task {
            do {
                let models = try await appState.client.listModels()
                testStatus = .success(models.count)
                // Auto-select first model if none chosen.
                if let first = models.first {
                    let active = appState.providersStore.activeProvider
                    if active.model.isEmpty {
                        var updated = active
                        updated.model = first
                        appState.providersStore.update(updated)
                    }
                }
            } catch let error as LLMError {
                testStatus = .failure(error.errorDescription ?? error.localizedDescription)
            } catch {
                testStatus = .failure(error.localizedDescription)
            }
        }
    }

    private func runOpenWebUITest() {
        guard !remoteURL.isEmpty else {
            testStatus = .failure("Enter a base URL first.")
            return
        }
        testStatus = .testing
        let url = remoteURL
        let key = remoteAPIKey
        let timeout = appState.settings.requestTimeout
        Task {
            let tempProvider = Provider(
                id: UUID(),
                name: "Open WebUI",
                type: .openWebUI,
                baseURL: url,
                model: ""
            )
            let tempClient = LLMClient(
                providerProvider: { tempProvider },
                apiKeyProvider: { _ in key.isEmpty ? nil : key },
                timeoutProvider: { timeout }
            )
            do {
                let models = try await tempClient.listModels()
                testStatus = .success(models.count)
                // Create + activate an Open WebUI provider.
                await MainActor.run {
                    let newProvider = Provider(
                        id: UUID(),
                        name: "Open WebUI",
                        type: .openWebUI,
                        baseURL: url,
                        model: models.first ?? ""
                    )
                    appState.providersStore.add(newProvider)
                    if !key.isEmpty {
                        appState.providersStore.setAPIKey(key, for: newProvider.id)
                    }
                    appState.providersStore.setActive(newProvider.id)
                }
            } catch let error as LLMError {
                testStatus = .failure(error.errorDescription ?? error.localizedDescription)
            } catch {
                testStatus = .failure(error.localizedDescription)
            }
        }
    }
}
