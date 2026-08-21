import Foundation

enum NotificationStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case system
    case overlay
    case both

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return "System"
        case .overlay: return "Overlay"
        case .both: return "Both"
        }
    }

    var detail: String {
        switch self {
        case .system: return "macOS notification banner"
        case .overlay: return "Floating on-screen window"
        case .both: return "System notification and overlay"
        }
    }
}
