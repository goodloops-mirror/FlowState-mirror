import SwiftUI

struct IconPickerView: View {
    @Binding var selectedIcon: String

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 6)

    private let icons = [
        "drop.fill", "bell.fill", "figure.flexibility", "figure.stand",
        "eye.fill", "wind", "heart.fill", "leaf.fill",
        "cup.and.saucer.fill", "figure.walk", "brain.head.profile", "moon.fill",
        "sun.max.fill", "bolt.fill", "hand.raised.fill", "clock.fill"
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(icons, id: \.self) { icon in
                Button {
                    selectedIcon = icon
                } label: {
                    Image(systemName: icon)
                        .font(.title3)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(selectedIcon == icon ? Color.accentColor.opacity(0.2) : Color.clear)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(selectedIcon == icon ? Color.accentColor : Color.secondary.opacity(0.2), lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
            }
        }
    }
}

#Preview {
    IconPickerView(selectedIcon: .constant("drop.fill"))
        .padding()
        .frame(width: 320)
}
