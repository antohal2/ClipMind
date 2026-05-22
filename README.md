# ClipMind

A macOS menu bar utility that applies local LLM actions to clipboard contents via a global hotkey. Everything runs on your Mac through [LM Studio](https://lmstudio.ai) — no data leaves your machine, no subscriptions, no telemetry.

## Screenshots

_Screenshots coming soon._

## Requirements

- macOS 14.0 (Sonoma) or later
- LM Studio 0.2.20+ with a model loaded and the local server started
- Approximately 8 GB RAM for a 7B parameter model

## Setup

1. Download and install [LM Studio](https://lmstudio.ai)
2. Load a model (Qwen2.5-7B-Instruct recommended)
3. In LM Studio, open Developer → Start Server
4. Launch ClipMind, complete the onboarding wizard
5. Grant Accessibility permission when prompted (needed for auto-paste)

## Default Actions

- **Translate** — auto-detect language, translate EN ↔ RU
- **Improve Writing** — fix grammar and phrasing, preserve meaning
- **Summarize** — condense to ≤30% of original length
- **Explain** — explain code, terms, or regex in simple language
- **Rewrite Formal** — convert to business-email register
- **Rewrite Casual** — convert to friendly conversational register

## Hotkey

Default: ⌘⇧Space. Change it in Settings → General.

## Privacy

Everything runs on your Mac. No telemetry. No analytics. The only network requests ClipMind makes are to your configured LM Studio endpoint (default `http://localhost:1234/v1`).

## Building from Source

Requires Xcode 15.4+. Open `ClipMind.xcodeproj` and press ⌘R.

To regenerate the app icon:

```
swift Tools/GenerateIcon.swift
```

## License

MIT — see LICENSE.
