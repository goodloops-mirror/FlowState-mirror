import SwiftUI

struct OverlayView: View {
    let reminder: Reminder
    let autoDismissSeconds: Int
    let onSnooze: () -> Void
    let onDismiss: () -> Void

    // ANIMATION: true = darker pulse peak
    @State private var isPulsingDarker = false

    var body: some View {
        // LAYOUT: main row — icon | text | spacer | buttons
        // spacing: gap between those groups (points)
        HStack(spacing: 16) {
            // ICON: SF Symbol from the reminder
            Image(systemName: reminder.icon)
                // FONT / FONT SIZE / WEIGHT: icon glyph
                .font(.system(size: 28, weight: .semibold))
                // COLOR: icon tint (try Color.accentColor, .primary, or a custom RGB)
                .foregroundStyle(.blue)
                // SIZE: tap/visual box around the icon (independent of glyph size)
                .frame(width: 44, height: 44)
                // COLOR / CORNER RADIUS: icon badge background
                .background(Color.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))

            // LAYOUT: title stacked above message
            // alignment: .leading keeps text left-aligned in the column
            // spacing: gap between title and message
            VStack(alignment: .leading, spacing: 4) {
                // FONT / FONT SIZE / WEIGHT: title (SwiftUI .headline ≈ 13pt semibold on macOS)
                Text(reminder.title)
                    .font(.largeTitle)
                    // COLOR: title text (default is .primary — add .foregroundStyle if you want a custom color)

                // FONT / FONT SIZE / WEIGHT: message (SwiftUI .body ≈ 13pt)
                // message is optional — fall back to empty so this always compiles
                Text(reminder.message ?? "")
                    .font(.body)
                    // COLOR: message text (.secondary follows light/dark mode)
                    .foregroundStyle(.secondary)
                    // LINE LIMIT: max lines before truncation
                    .lineLimit(4)

                // EXTRA BODY LINES: replace the strings to add more overlay copy
                Text(" ")
                    .font(.body)
                    .foregroundStyle(.secondary)
                Text(" ")
                    .font(.body)
                    .foregroundStyle(.secondary)
                Text(" ")
                    .font(.body)
                    .foregroundStyle(.secondary)
                Text(" ")
                    .font(.body)
                    .foregroundStyle(.secondary)
                Text(" ")
                    .font(.body)
                    .foregroundStyle(.secondary)
                Text(" ")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }

            // LAYOUT: pushes buttons to the trailing edge
            // minLength: smallest gap allowed between text and buttons
            Spacer(minLength: 8)

            // LAYOUT: action buttons in a row
            // spacing: gap between Snooze and Dismiss
            HStack(spacing: 8) {
                // BUTTON STYLE / COLOR: Snooze — .bordered is a outlined system button
                Button("Snooze", action: onSnooze)
                    .buttonStyle(.bordered)
                // BUTTON STYLE / COLOR: Dismiss — .borderedProminent uses the accent color fill
                Button("Dismiss", action: onDismiss)
                    .buttonStyle(.borderedProminent)
            }
        }
        // PADDING: inner inset around all content (points)
        .padding(16)
        // WINDOW / CARD SIZE: minimum content width (height comes from content)
        .frame(minWidth: 500)
        // BACKGROUND / COLOR / CORNER RADIUS / SHADOW: the card itself
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                // COLOR / MATERIAL: card fill
                // .regularMaterial blurs whatever is behind the window
                // solid fill example: Color(red: 0.12, green: 0.12, blue: 0.14)
                .fill(.regularMaterial)
                // ANIMATION: thin dark wash that fades in/out over the material
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.black.opacity(isPulsingDarker ? 0.22 : 0))
                }
                // SHADOW: color, blur radius, vertical offset
                .shadow(color: .black.opacity(0.15), radius: 16, y: 8)
        }
        // LAYOUT: auto-dismiss label pinned to the bottom-right of the card
        .overlay(alignment: .bottomTrailing) {
            Text("Auto-dismiss in \(autoDismissSeconds)s")
                // FONT / FONT SIZE: caption2 is the smallest system text style
                .font(.caption)
                // COLOR: muted tertiary label (follows light/dark mode)
                .foregroundStyle(.tertiary)
                // PADDING: offset from the card edges
                .padding(.trailing, 12)
                .padding(.bottom, 6)
        }
        .onAppear {
            // ANIMATION: duration is one half-cycle (seconds); autoreverses back to the original color
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                isPulsingDarker = true
            }
        }
    }
}

#Preview {
    OverlayView(
        reminder: Reminder(
            title: "Drink Water",
            message: "Stay hydrated.",
            icon: "drop.fill"
        ),
        autoDismissSeconds: 30,
        onSnooze: {},
        onDismiss: {}
    )
    .padding()
}
