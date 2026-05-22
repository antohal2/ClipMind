import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    static let openPicker = Self("openPicker", default: .init(.space, modifiers: [.command, .shift]))
}

/// Registers the global hotkey that opens the action picker.
final class HotkeyService {
    init(onOpenPicker: @escaping @MainActor () -> Void) {
        KeyboardShortcuts.onKeyUp(for: .openPicker) { [onOpenPicker] in
            Task { @MainActor in onOpenPicker() }
        }
    }
}
