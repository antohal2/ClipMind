# ClipMind — Project Context

## What this app is
ClipMind is a macOS menu bar utility that applies local LLM actions to clipboard 
contents via a global hotkey. The LLM runs in LM Studio on the user's machine 
(OpenAI-compatible API at http://localhost:1234/v1 by default).

## User flow
1. User copies text in any app (Cmd+C)
2. Presses global hotkey (default ⌘⇧Space)
3. A floating panel appears at cursor with a list of actions
4. User picks an action (e.g. "Translate", "Improve Writing")
5. App sends clipboard text + action's system prompt to LM Studio
6. Result appears in a response window
7. User confirms — result is copied to clipboard and auto-pasted into the 
   previously active app

## Technical stack
- Swift 5.9+, SwiftUI for views, AppKit for menu bar and NSPanel
- macOS 14.0+ minimum deployment target
- @main App lifecycle with MenuBarExtra (no AppDelegate unless strictly needed)
- LSUIElement = true (menu bar only, no Dock icon)
- One external dependency: https://github.com/sindresorhus/KeyboardShortcuts
- No other dependencies in MVP

## Architecture
ClipMind/
├── App/
│   ├── ClipMindApp.swift        @main entry, MenuBarExtra, scenes
│   └── AppState.swift            ObservableObject, single source of truth
├── Core/
│   ├── ClipboardService.swift    NSPasteboard read + CGEvent paste
│   ├── HotkeyService.swift       KeyboardShortcuts wrapper
│   └── LMStudioClient.swift      Actor, OpenAI-compatible HTTP client
├── Models/
│   ├── Action.swift              Codable action (id, name, icon, prompt, temp)
│   ├── Settings.swift            @AppStorage wrappers
│   └── ChatMessage.swift         API request/response models
├── UI/
│   ├── ActionPickerWindow.swift  NSPanel + SwiftUI, floating picker
│   ├── ResponseWindow.swift      NSPanel + SwiftUI, result viewer
│   ├── SettingsView.swift        3-tab settings: General, Actions, Advanced
│   ├── MenuBarView.swift         menu bar dropdown content
│   └── OnboardingView.swift      first-launch wizard
└── Resources/
    └── DefaultActions.json       6 built-in actions

## Out of scope for MVP
- Clipboard history (separate app category)
- Image/file inputs
- Cloud providers (LM Studio only)
- Streaming responses (use stream: false; add streaming in v1.1)
- iCloud sync of settings

## Code conventions
- Swift concurrency (async/await, actors) — no Combine for new code, no callbacks
- SwiftUI for views, AppKit only where SwiftUI lacks capability (NSPanel, CGEvent)
- All persistent paths under: ~/Library/Application Support/ClipMind/
- All UserDefaults keys prefixed with "clipmind."
- All errors are typed enums conforming to LocalizedError
- All public APIs have doc comments (///)
- No force-unwraps in production code (XCTUnwrap in tests is fine)
- No print() in production code — use os.Logger with subsystem "com.clipmind.app"

## Build/run
- Open ClipMind.xcodeproj in Xcode 15.4+
- Build target: ClipMind (My Mac)
- ⌘R to run, ⌘U to test
- Code signing: "Sign to Run Locally" is fine for development
