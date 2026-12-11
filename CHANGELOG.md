# Changelog

All notable changes to FlowState are documented here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the
project uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html). Versions up to
1.0.0 were assigned retroactively from the git history.

## [Unreleased]

## [1.1.1] - 2026-12-11

### Changed

- FlowState is now open source under the MIT license.

## [1.1.0] - 2026-12-11

### Added

- Overlap separation setting (1–3 minutes, default 2) that spaces out reminders due at
  the same time.
- Signed and notarized DMG for installing by drag and drop, built with `scripts/release.sh`.

### Changed

- Snooze now defaults to 2 minutes. A previously saved snooze duration is reset to this
  default and can be changed again in Settings.
- Snooze runs on its own timer and no longer affects the reminder's regular interval.
  If the snooze and the regular reminder fall within 60 seconds of each other, the
  snooze is dropped.

### Fixed

- A snoozed reminder did not come back after the snooze duration when that was shorter
  than the reminder's interval.
- The project no longer needs the untracked `Images/` folder to build.

## [1.0.0] - 2026-08-22

### Added

- Per-reminder **Play sound** option.
- Delete button on each reminder in the list.
- Overlay queue, so reminders that arrive while one is showing appear afterwards.

### Changed

- New reminders are active every day by default instead of weekdays only.
- Presets, settings and the editor open inside the menu bar window with their own Back
  or Cancel buttons.
- The scheduler uses one-shot system timers.
- The "Rest Eyes" preset uses metres (6 m) instead of feet.

### Removed

- Global sound setting, replaced by the per-reminder option.

### Fixed

- Reminders are scheduled at launch, without first having to open the menu bar window.

## [0.2.0] - 2026-08-21

### Added

- App icon and custom menu bar icon.

## [0.1.0] - 2026-08-21

### Added

- First working version: menu bar app with recurring reminders, active hours and days,
  floating overlay with Snooze and Dismiss, presets, launch at login and SwiftData
  persistence.
