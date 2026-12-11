import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.appEnvironment) private var appEnvironment
    @Query private var settingsQuery: [AppSettings]

    @State private var launchAtLogin: Bool = LaunchAtLoginService.isEnabled
    @State private var launchAtLoginError: String?

    private let onClose: () -> Void

    init(onClose: @escaping () -> Void = {}) {
        self.onClose = onClose
    }

    private var settings: AppSettings? {
        settingsQuery.first
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    onClose()
                } label: {
                    Label("Back", systemImage: "chevron.left")
                }
                .buttonStyle(.borderless)

                Spacer()

                Text("Settings")
                    .font(.headline)

                Spacer()

                // Balance the leading Back button so the title stays centered
                Label("Back", systemImage: "chevron.left")
                    .hidden()
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            Divider()

            Form {
                Section("Startup") {
                    Toggle("Launch at login", isOn: $launchAtLogin)
                        .onChange(of: launchAtLogin) { _, newValue in
                            updateLaunchAtLogin(newValue)
                        }

                    if let launchAtLoginError {
                        Text(launchAtLoginError)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                if let settings {
                    Section("Scheduling") {
                        Stepper(value: Binding(
                            get: { settings.overlapSeparationMinutes },
                            set: {
                                settings.overlapSeparationMinutes = $0
                                save()
                                appEnvironment?.schedulerService.refreshAllReminders()
                            }
                        ), in: 1...3) {
                            Text("Overlap separation: \(settings.overlapSeparationMinutes) min")
                        }

                        Text("When reminders would fire at the same time, later ones are delayed by this amount.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Section("Overlay") {
                        Stepper(value: Binding(
                            get: { settings.snoozeDurationMinutes },
                            set: { settings.snoozeDurationMinutes = $0; save() }
                        ), in: 1...60) {
                            Text("Snooze duration: \(settings.snoozeDurationMinutes) min")
                        }

                        Stepper(value: Binding(
                            get: { settings.overlayAutoDismissSeconds },
                            set: { settings.overlayAutoDismissSeconds = $0; save() }
                        ), in: 3...60) {
                            Text("Auto-dismiss: \(settings.overlayAutoDismissSeconds)s")
                        }
                    }
                }
            }
            .formStyle(.grouped)
        }
        .toolbar(.hidden)
        .onAppear {
            launchAtLogin = LaunchAtLoginService.isEnabled
        }
    }

    private func updateLaunchAtLogin(_ enabled: Bool) {
        do {
            try LaunchAtLoginService.setEnabled(enabled)
            settings?.launchAtLogin = enabled
            save()
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = error.localizedDescription
            launchAtLogin = LaunchAtLoginService.isEnabled
        }
    }

    private func save() {
        try? modelContext.save()
    }
}

#Preview {
    SettingsView()
        .modelContainer(for: [Reminder.self, AppSettings.self], inMemory: true)
}
