import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var settingsQuery: [AppSettings]

    @State private var launchAtLogin: Bool = LaunchAtLoginService.isEnabled
    @State private var launchAtLoginError: String?

    private var settings: AppSettings? {
        settingsQuery.first
    }

    var body: some View {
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
                Section("Overlay") {
                    Toggle("Play sound", isOn: Binding(
                        get: { settings.playSoundOnNotification },
                        set: { settings.playSoundOnNotification = $0; save() }
                    ))

                    Stepper(value: Binding(
                        get: { settings.globalSnoozeMinutes },
                        set: { settings.globalSnoozeMinutes = $0; save() }
                    ), in: 1...60) {
                        Text("Snooze duration: \(settings.globalSnoozeMinutes) min")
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
        .navigationTitle("Settings")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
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
    NavigationStack {
        SettingsView()
    }
    .modelContainer(for: [Reminder.self, AppSettings.self], inMemory: true)
}
