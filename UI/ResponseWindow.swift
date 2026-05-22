import AppKit
import QuartzCore
import SwiftUI
import os

// MARK: - State

enum ResponseState: Equatable {
    case loading
    case success(String)
    case error(String)
}

// MARK: - View model

@MainActor
final class ResponseViewModel: ObservableObject {
    @Published var state: ResponseState = .loading
}

// MARK: - Window controller

/// Manages the floating response panel. Use `shared` to show results.
final class ResponseWindowController: NSWindowController {
    static let shared = ResponseWindowController()

    private var currentLLMTask: Task<String, Error>?
    private var awaitingTask: Task<Void, Never>?
    private let logger = Logger(subsystem: "com.clipmind.app", category: "ResponseWindow")

    private init() {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 360),
            styleMask: [.nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden

        super.init(window: panel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// Shows the response panel, starts the LLM task, and transitions state as the task completes.
    @MainActor
    func show(
        actionName: String,
        modelName: String,
        baseURL: String,
        anchorFrame: NSRect,
        makeTask: @escaping @Sendable () -> Task<String, Error>,
        onConfirm: @escaping (String) -> Void
    ) {
        cancelCurrent()

        let vm = ResponseViewModel()
        let task = makeTask()
        currentLLMTask = task

        let contentView = ResponseView(
            actionName: actionName,
            modelName: modelName,
            vm: vm,
            onConfirm: { [weak self] text in
                self?.closeWithAnimation { onConfirm(text) }
            },
            onCancel: { [weak self] in
                self?.cancelCurrent()
                self?.closeWithAnimation { }
            },
            onClose: { [weak self] in
                self?.awaitingTask?.cancel()
                self?.closeWithAnimation { }
            },
            onRetry: { [weak self] in
                guard let self else { return }
                self.cancelCurrent()
                let newTask = makeTask()
                self.currentLLMTask = newTask
                vm.state = .loading
                self.awaitingTask = Task { @MainActor [weak self] in
                    await self?.process(newTask, vm: vm, baseURL: baseURL)
                }
            }
        )

        positionAndShow(contentView: AnyView(contentView), anchorFrame: anchorFrame)

        awaitingTask = Task { @MainActor [weak self] in
            await self?.process(task, vm: vm, baseURL: baseURL)
        }
    }

    /// Shows the panel immediately in an error state (for pre-flight errors like empty clipboard).
    @MainActor
    func showError(_ message: String, anchorFrame: NSRect) {
        cancelCurrent()

        let vm = ResponseViewModel()
        vm.state = .error(message)

        let contentView = ResponseView(
            actionName: "",
            modelName: "",
            vm: vm,
            onConfirm: { _ in },
            onCancel: { [weak self] in self?.closeWithAnimation { } },
            onClose: { [weak self] in self?.closeWithAnimation { } },
            onRetry: nil
        )

        positionAndShow(contentView: AnyView(contentView), anchorFrame: anchorFrame)
    }

    // MARK: - Private

    private func cancelCurrent() {
        awaitingTask?.cancel()
        awaitingTask = nil
        currentLLMTask?.cancel()
        currentLLMTask = nil
    }

    private func positionAndShow(contentView: AnyView, anchorFrame: NSRect) {
        guard let panel = window else { return }

        let size = NSSize(width: 480, height: 360)
        var origin = anchorFrame.origin

        if let screen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) })
            ?? NSScreen.main {
            let safe = screen.visibleFrame.insetBy(dx: 16, dy: 16)
            origin.x = min(max(origin.x, safe.minX), safe.maxX - size.width)
            origin.y = min(max(origin.y, safe.minY), safe.maxY - size.height)
        }

        panel.contentView = NSHostingView(rootView: contentView)
        panel.setFrame(NSRect(origin: origin, size: size), display: false)

        showWithAnimation()
    }

    // MARK: - Animations

    private func showWithAnimation() {
        guard let panel = window else { return }

        panel.contentView?.wantsLayer = true

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        panel.contentView?.layer?.transform = CATransform3DMakeScale(0.97, 0.97, 1.0)
        CATransaction.commit()

        panel.alphaValue = 0
        panel.orderFront(nil)
        panel.makeKey()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1.0
        }

        CATransaction.begin()
        CATransaction.setAnimationDuration(0.12)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        panel.contentView?.layer?.transform = CATransform3DIdentity
        CATransaction.commit()
    }

    private func closeWithAnimation(completion: @escaping () -> Void) {
        guard let panel = window, panel.isVisible else {
            completion()
            return
        }

        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.10
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        }, completionHandler: {
            panel.orderOut(nil)
            panel.alphaValue = 1.0
            completion()
        })
    }

    @MainActor
    private func process(
        _ task: Task<String, Error>,
        vm: ResponseViewModel,
        baseURL: String
    ) async {
        do {
            let result = try await task.value
            guard !Task.isCancelled else { return }
            vm.state = .success(result)
            playSoundIfEnabled("Tink")
        } catch let error as LMStudioError {
            guard !Task.isCancelled else { return }
            if case .cancelled = error {
                closeWithAnimation { }
            } else {
                vm.state = .error(userFacingMessage(for: error, baseURL: baseURL))
                playSoundIfEnabled("Funk")
            }
        } catch {
            guard !Task.isCancelled else { return }
            if error is CancellationError {
                closeWithAnimation { }
            } else {
                vm.state = .error(error.localizedDescription)
                playSoundIfEnabled("Funk")
            }
        }
    }

    private func playSoundIfEnabled(_ name: String) {
        let enabled: Bool
        if UserDefaults.standard.object(forKey: SettingsKeys.playSounds) == nil {
            enabled = true
        } else {
            enabled = UserDefaults.standard.bool(forKey: SettingsKeys.playSounds)
        }
        if enabled {
            NSSound(named: name)?.play()
        }
    }

    private func userFacingMessage(for error: LMStudioError, baseURL: String) -> String {
        switch error {
        case .notReachable:
            return "Cannot reach LM Studio at \(baseURL). Is the server running? Open LM Studio → Developer tab → Start Server."
        case .modelNotFound(let model):
            return "Model '\(model)' is not loaded in LM Studio. Open LM Studio and load a model."
        case .httpError(let status, _):
            return "LM Studio returned HTTP \(status). Check the LM Studio console."
        case .emptyResponse:
            return "The model returned an empty response. Try a different model or rephrase."
        case .decodingFailed:
            return "Unexpected response format from LM Studio."
        case .cancelled:
            return ""
        }
    }
}

// MARK: - SwiftUI content

struct ResponseView: View {
    let actionName: String
    let modelName: String
    @ObservedObject var vm: ResponseViewModel
    let onConfirm: (String) -> Void
    let onCancel: () -> Void
    let onClose: () -> Void
    let onRetry: (() -> Void)?

    var body: some View {
        ZStack {
            ResponseVisualEffect()
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(spacing: 0) {
                headerView
                Divider()
                contentView
                if case .success(let text) = vm.state {
                    Divider()
                    footerView(text: text)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .frame(width: 480, height: 360)
    }

    // MARK: Header

    private var headerView: some View {
        HStack(spacing: 8) {
            if !actionName.isEmpty {
                Text(actionName)
                    .font(.headline)
            }
            if case .loading = vm.state {
                ProgressView()
                    .scaleEffect(0.7)
                    .controlSize(.small)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: Body

    @ViewBuilder
    private var contentView: some View {
        switch vm.state {
        case .loading:
            loadingView
        case .success(let text):
            successView(text: text)
        case .error(let message):
            errorView(message: message)
        }
    }

    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
            Text(modelName.isEmpty ? "Generating…" : "Generating with \(modelName)…")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button("Cancel") { onCancel() }
                .keyboardShortcut(.escape)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func successView(text: String) -> some View {
        ScrollView {
            Text(text)
                .font(looksLikeCode(text) ? .system(.body, design: .monospaced) : .body)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
    }

    private func errorView(message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 32))
                .foregroundStyle(.orange)
            Text(message)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            HStack(spacing: 12) {
                if let onRetry {
                    Button("Retry") { onRetry() }
                        .keyboardShortcut(.return)
                }
                Button("Close") { onClose() }
                    .keyboardShortcut(.escape)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    // MARK: Footer (success only)

    private func footerView(text: String) -> some View {
        HStack(spacing: 8) {
            Button("Copy & Paste") {
                onConfirm(text)
            }
            .keyboardShortcut(.return)
            .buttonStyle(.borderedProminent)

            Button("Copy Only") {
                ClipboardService.shared.setText(text)
                onClose()
            }
            .keyboardShortcut("c", modifiers: .command)

            Button("Close") {
                onClose()
            }
            .keyboardShortcut(.escape)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    // MARK: Helpers

    private func looksLikeCode(_ text: String) -> Bool {
        if text.contains("{") || text.contains("def ") || text.contains("function ") {
            return true
        }
        return text.components(separatedBy: "\n").contains { $0.hasPrefix("    ") }
    }
}

// MARK: - Visual effect background

private struct ResponseVisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
