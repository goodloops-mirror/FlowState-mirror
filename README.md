# FlowState

A native macOS menu bar app for recurring wellness and productivity reminders.

## Features

- Menu bar app (no dock icon) built with SwiftUI
- Create recurring reminders like "Drink Water" or "Stretch"
- Interval-based scheduling with active hours and days
- System notifications, custom overlay, or both
- Snooze and dismiss actions
- Preset templates for quick setup
- Launch at login
- SwiftData persistence

## Requirements

- macOS 14.0 (Sonoma) or later
- Xcode 16+

## Getting Started

1. Open `FlowState.xcodeproj` in Xcode
2. Select the **FlowState** scheme
3. Build and run (`Cmd+R`)
4. Click the droplet icon in the menu bar to manage reminders
5. Grant notification permission when prompted

## Project Structure

```
FlowState/
  App/           Application entry point and environment
  Models/        SwiftData models
  Views/         SwiftUI views
  Services/      Scheduling, notifications, overlay
  Utilities/     Date helpers and presets
  Resources/     Assets and Info.plist
FlowStateTests/  Unit tests
```

## Usage Tips

- Use **Presets** (sparkles button) to add common reminders quickly
- Set active hours so reminders only fire during work hours
- Choose notification style per reminder: System, Overlay, or Both
- Configure global snooze duration and overlay auto-dismiss in Settings

## License

Copyright © 2026 FlowState. All rights reserved.
