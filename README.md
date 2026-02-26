# SoundManagerApp

Menu bar per-app sound manager for macOS (Apple Silicon focused).

This project is a SwiftUI + CoreAudio prototype that lets you:
- detect active audio apps,
- adjust per-app volume,
- mute/unmute per app,
- switch output devices from the menu bar,
- persist per-app volume settings.

## Requirements
- macOS 14.2 or later (CoreAudio process tap APIs)
- Xcode 15+ / Swift 5.10+
- Apple Silicon (project target)

## Run
```bash
cd /path/to/mac-sound-manager
swift run SoundManagerApp
```

## Test
```bash
cd /path/to/mac-sound-manager
swift test
```

## Architecture
- `Sources/SoundManagerApp/App`: menu bar app and UI
- `Sources/SoundManagerApp/Domain`: models and protocols
- `Sources/SoundManagerApp/Features`: use cases and view models
- `Sources/SoundManagerApp/Infrastructure`: CoreAudio routing/mixing, persistence, system services

## Current Status
This project is functional but still an advanced prototype. It uses CoreAudio process taps and private aggregate routing, which can be sensitive to OS/audio stack changes.

## Known Limitations
- Browser tab-level control is not supported; control is app/process level.
- Some helper-process naming can vary between apps.
- Real-time audio routing code may need updates for future macOS versions.

## Safety and Distribution Notes
- This tool manipulates system audio routing.
- Public distribution should include strong crash recovery and fallback behavior.
- For distribution outside App Store, code signing and notarization are recommended.

## Publishing
A basic `.gitignore` is included for local Swift build artifacts.

## License
MIT (see `LICENSE`).
