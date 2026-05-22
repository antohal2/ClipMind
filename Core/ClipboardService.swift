import AppKit
import ApplicationServices
import os

/// Reads and writes the system clipboard, and posts synthetic paste events.
final class ClipboardService {
    static let shared = ClipboardService()
    private init() {}

    private let logger = Logger(subsystem: "com.clipmind.app", category: "ClipboardService")

    /// Returns clipboard text, or nil if the clipboard is empty or whitespace-only.
    func currentText() -> String? {
        guard let text = NSPasteboard.general.string(forType: .string),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return nil }
        return text
    }

    /// Replaces the clipboard contents with `text`.
    func setText(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.declareTypes([.string], owner: nil)
        pb.setString(text, forType: .string)
    }

    /// Posts a synthetic ⌘V event to the system.
    ///
    /// If Accessibility permission is not granted, posts
    /// `Notification.Name.clipMindAccessibilityMissing` instead.
    func paste() async {
        guard AXIsProcessTrusted() else {
            NotificationCenter.default.post(name: .clipMindAccessibilityMissing, object: nil)
            return
        }

        // Give the response window time to finish dismissing so the
        // previously-active app can regain focus before the paste fires.
        try? await Task.sleep(for: .milliseconds(50))

        let source = CGEventSource(stateID: .hidSystemState)

        guard
            let cmdDown = CGEvent(keyboardEventSource: source, virtualKey: 0x37, keyDown: true),
            let vDown   = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true),
            let vUp     = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false),
            let cmdUp   = CGEvent(keyboardEventSource: source, virtualKey: 0x37, keyDown: false)
        else {
            logger.error("Failed to create CGEvents for paste")
            return
        }

        cmdDown.flags = .maskCommand
        vDown.flags   = .maskCommand
        vUp.flags     = .maskCommand

        cmdDown.post(tap: .cghidEventTap)
        try? await Task.sleep(for: .milliseconds(10))
        vDown.post(tap: .cghidEventTap)
        try? await Task.sleep(for: .milliseconds(10))
        vUp.post(tap: .cghidEventTap)
        try? await Task.sleep(for: .milliseconds(10))
        cmdUp.post(tap: .cghidEventTap)
    }

    /// Returns whether the process already has Accessibility permission.
    func hasAccessibilityPermission() -> Bool {
        AXIsProcessTrusted()
    }

    /// Prompts the user to grant Accessibility permission in System Settings.
    func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }
}

extension Notification.Name {
    /// Posted by `ClipboardService.paste()` when Accessibility permission is missing.
    static let clipMindAccessibilityMissing = Notification.Name("clipmind.accessibilityMissing")
}
