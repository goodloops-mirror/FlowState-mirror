# FlowState

A native macOS menu bar app for recurring wellness and productivity reminders. It lives in the menu bar and shows a floating overlay when a reminder fires.

## Features

- Menu bar app (no dock icon) built with SwiftUI
- Recurring reminders such as Drink Water, Stretch, Rest Eyes, Stand Up, and Breathe
- Interval scheduling from 1 minute up, with active hours and weekdays
- Custom overlay window (Snooze, Dismiss, auto-dismiss, optional sound)
- Fire a reminder immediately from the list
- Preset templates for quick setup
- Launch at login
- SwiftData persistence
- Quit from the menu bar window

## Requirements

- macOS 14.0 (Sonoma) or later
- Xcode 16+

## Getting Started

1. Open `FlowState.xcodeproj` in Xcode
2. Select the **FlowState** scheme
3. Build and run (`Cmd+R`)
4. Click the droplet icon in the menu bar to manage reminders

## Project Structure

```
FlowState/
  App/           Application entry point and environment
  Models/        SwiftData models
  Views/         SwiftUI views (list, editor, settings, overlay)
  Services/      Scheduler, overlay window, launch at login
  Utilities/     Date helpers and presets
  Resources/     Assets and Info.plist
FlowStateTests/  Unit tests
```

## Usage Tips

- Use **Presets** (sparkles button) to add common reminders quickly
- Set active hours so reminders only fire during those times
- Use the bell badge on a reminder to fire it now
- Configure snooze duration and overlay auto-dismiss in Settings
- Turn on **Play sound** per reminder if you want an audio cue
- Overlay look, size, and position live in `OverlayView.swift` and `OverlayWindowService.swift`

## Versioning

FlowState uses [Semantic Versioning](https://semver.org/); changes are listed in [CHANGELOG.md](CHANGELOG.md).
For a release, set `MARKETING_VERSION` (and raise `CURRENT_PROJECT_VERSION`) in the Xcode target settings and add a changelog entry.

## Releasing

`scripts/release.sh` builds, signs, notarizes and packages `dist/FlowState-<version>.dmg`.
It needs a Developer ID Application certificate and a `notarytool` keychain profile
(`flowstate-notary` by default; override with `NOTARY_PROFILE`).

## License

Copyright © 2026 FlowState. All rights reserved.
