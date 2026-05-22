import AppKit
import QuartzCore
import SwiftUI

// MARK: - Window controller

/// Manages the floating action-picker panel. Use `shared` to toggle it.
final class ActionPickerWindowController: NSWindowController {
    static let shared = ActionPickerWindowController()

    private var onPick: ((Action) -> Void)?
    private var actions: [Action] = []
    private var clipboardText: String?

    private init() {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 420),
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

    /// Shows the picker near the current mouse location, or hides it if already visible.
    func toggle(
        actions: [Action],
        clipboardText: String?,
        activeProviderName: String?,
        onPick: @escaping (Action) -> Void
    ) {
        guard let panel = window else { return }

        if panel.isVisible {
            closeWithAnimation { }
            return
        }

        self.actions = actions
        self.clipboardText = clipboardText
        self.onPick = onPick

        let contentView = ActionPickerView(
            actions: actions,
            clipboardText: clipboardText,
            activeProviderName: activeProviderName,
            onPick: { [weak self] action in
                self?.closeWithAnimation { onPick(action) }
            },
            onDismiss: { [weak self] in
                self?.closeWithAnimation { }
            }
        )

        panel.contentView = NSHostingView(rootView: contentView)

        let mouseLocation = NSEvent.mouseLocation
        let panelSize = panel.frame.size
        var origin = NSPoint(
            x: mouseLocation.x,
            y: mouseLocation.y - panelSize.height
        )

        if let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
            ?? NSScreen.main {
            let safe = screen.visibleFrame.insetBy(dx: 16, dy: 16)
            origin.x = min(max(origin.x, safe.minX), safe.maxX - panelSize.width)
            origin.y = min(max(origin.y, safe.minY), safe.maxY - panelSize.height)
        }

        panel.setFrameOrigin(origin)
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
}

// MARK: - SwiftUI content

private struct ActionPickerView: View {
    let actions: [Action]
    let clipboardText: String?
    let activeProviderName: String?
    let onPick: (Action) -> Void
    let onDismiss: () -> Void

    @State private var query = ""
    @State private var selectedIndex = 0
    @State private var showEmptyClipboardError = false
    @FocusState private var searchFocused: Bool

    private var filtered: [Action] {
        guard !query.isEmpty else { return actions }
        return actions.filter {
            $0.name.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        ZStack {
            VisualEffectBackground()
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(spacing: 0) {
                searchField
                Divider()
                actionList
                Divider()
                clipboardFooter
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .frame(width: 360, height: 420)
        .onAppear { searchFocused = true }
    }

    // MARK: Search field

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search actions…", text: $query)
                .textFieldStyle(.plain)
                .focused($searchFocused)
                .onChange(of: query) { _, _ in selectedIndex = 0 }
                .onKeyPress(.upArrow) {
                    moveSelection(by: -1)
                    return .handled
                }
                .onKeyPress(.downArrow) {
                    moveSelection(by: 1)
                    return .handled
                }
                .onKeyPress(.return) {
                    confirmSelection()
                    return .handled
                }
                .onKeyPress(.escape) {
                    onDismiss()
                    return .handled
                }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    // MARK: Action list

    private var actionList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(filtered.enumerated()), id: \.element.id) { index, action in
                        ActionRow(action: action, isSelected: index == selectedIndex)
                            .id(index)
                            .contentShape(Rectangle())
                            .onTapGesture { confirmPickAt(index: index) }
                    }
                }
                .padding(.vertical, 4)
            }
            .onChange(of: selectedIndex) { _, newIndex in
                withAnimation(.easeInOut(duration: 0.1)) {
                    proxy.scrollTo(newIndex, anchor: .center)
                }
            }
        }
    }

    // MARK: Clipboard footer

    private var clipboardFooter: some View {
        HStack(spacing: 8) {
            if showEmptyClipboardError {
                Text("Clipboard is empty")
                    .font(.caption)
                    .foregroundStyle(.red)
            } else {
                let preview = clipboardText.flatMap { $0.isEmpty ? nil : $0 }
                Text("📋 " + (preview.map { String($0.prefix(60)) + ($0.count > 60 ? "…" : "") } ?? "Clipboard is empty"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if let name = activeProviderName {
                Text("via \(name)")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: Helpers

    private func moveSelection(by delta: Int) {
        guard !filtered.isEmpty else { return }
        selectedIndex = (selectedIndex + delta + filtered.count) % filtered.count
    }

    private func confirmSelection() {
        confirmPickAt(index: selectedIndex)
    }

    private func confirmPickAt(index: Int) {
        guard index < filtered.count else { return }
        let hasText = clipboardText.map { !$0.isEmpty } ?? false
        if !hasText {
            showEmptyClipboardError = true
            Task {
                try? await Task.sleep(for: .seconds(2))
                showEmptyClipboardError = false
            }
            return
        }
        onPick(filtered[index])
    }
}

// MARK: - Row

private struct ActionRow: View {
    let action: Action
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: action.iconSystemName)
                .font(.system(size: 16, weight: .medium))
                .frame(width: 24, height: 24)
                .foregroundStyle(isSelected ? .white : .primary)

            VStack(alignment: .leading, spacing: 2) {
                Text(action.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isSelected ? .white : .primary)
                Text(action.systemPrompt.prefix(50) + (action.systemPrompt.count > 50 ? "…" : ""))
                    .font(.caption)
                    .foregroundStyle(isSelected ? .white.opacity(0.8) : .secondary)
                    .lineLimit(1)
            }

            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(isSelected ? Color.accentColor : Color.clear)
    }
}

// MARK: - Visual effect background

private struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
