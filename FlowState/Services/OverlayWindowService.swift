import AppKit
import Foundation
import SwiftUI

@MainActor
final class OverlayWindowService {
    static let shared = OverlayWindowService()

    private var panel: NSPanel?
    private var dismissTask: Task<Void, Never>?

    private init() {}

    func show(
        reminder: Reminder,
        settings: AppSettings,
        onSnooze: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        dismissTask?.cancel()
        panel?.orderOut(nil)
        panel = nil

        let contentView = OverlayView(
            reminder: reminder,
            autoDismissSeconds: settings.overlayAutoDismissSeconds,
            onSnooze: { [weak self] in
                onSnooze()
                self?.hide()
            },
            onDismiss: { [weak self] in
                onDismiss()
                self?.hide()
            }
        )

        let hostingView = NSHostingView(rootView: contentView)
        hostingView.frame.size = hostingView.intrinsicContentSize

        // WINDOW SIZE: floor so the panel never shrinks below these values (points)
        // Actual size is max(floor, SwiftUI intrinsic size from OverlayView)
        let panelWidth = max(360, hostingView.frame.width)
        let panelHeight = max(120, hostingView.frame.height)

        // POSITION: origin is the bottom-left corner of the panel, in screen coordinates
        let origin = overlayOrigin(
            panelSize: NSSize(width: panelWidth, height: panelHeight),
            on: NSScreen.main?.visibleFrame ?? .zero
        )

        let panel = NSPanel(
            contentRect: NSRect(origin: origin, size: NSSize(width: panelWidth, height: panelHeight)),
            // WINDOW CHROME: .borderless = no title bar; .nonactivatingPanel = click buttons without focusing the app
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        // Z-ORDER: .floating sits above most app windows; .statusBar is even higher
        panel.level = .floating
        // COLOR / OPACITY: false + clear so rounded SwiftUI corners show through (no square window fill)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // SHADOW: AppKit window drop shadow (in addition to OverlayView's card shadow)
        panel.hasShadow = true
        // INTERACTION: true would let the user drag the overlay by clicking empty space
        panel.isMovableByWindowBackground = false
        // SPACES / FULL SCREEN: follow the user across Spaces and sit over full-screen apps
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.contentView = hostingView
        // OPACITY: start fully transparent for the fade-in below
        panel.alphaValue = 0

        self.panel = panel
        panel.orderFrontRegardless()

        // ANIMATION: fade-in duration (seconds) and final opacity (1 = fully visible)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            panel.animator().alphaValue = 1
        }

        if settings.playSoundOnNotification {
            NSSound.beep()
        }

        dismissTask = Task {
            try? await Task.sleep(for: .seconds(settings.overlayAutoDismissSeconds))
            guard !Task.isCancelled else { return }
            hide()
        }
    }

    func hide() {
        dismissTask?.cancel()
        dismissTask = nil

        guard let panel else { return }

        // ANIMATION: fade-out duration (seconds)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.2
            panel.animator().alphaValue = 0
        }, completionHandler: {
            panel.orderOut(nil)
        })

        self.panel = nil
    }

    /// POSITION: returns the panel's bottom-left origin.
    /// `visibleFrame` is the screen minus the menu bar and Dock — macOS does not pin this window.
    private func overlayOrigin(panelSize: NSSize, on screenFrame: NSRect) -> NSPoint {
        // MARGIN: gap from the screen edge (points). macOS Y grows upward.
        let margin: CGFloat = 24

        // Current: top-right, 150 points lower than the top edge
        // On macOS, Y grows upward — subtract to move the window down the screen
        return NSPoint(
            x: screenFrame.maxX - panelSize.width - 16, // 16 points from the right edge
            y: screenFrame.maxY - panelSize.height - margin - 150
        )

        // Other useful options (swap in as needed):
        //
        // Top-center:
        // return NSPoint(
        //     x: screenFrame.midX - panelSize.width / 2,
        //     y: screenFrame.maxY - panelSize.height - margin
        // )
        //
        // Top-right:
        // return NSPoint(
        //     x: screenFrame.maxX - panelSize.width - margin,
        //     y: screenFrame.maxY - panelSize.height - margin
        // )
        //
        // Top-left:
        // return NSPoint(
        //     x: screenFrame.minX + margin,
        //     y: screenFrame.maxY - panelSize.height - margin
        // )
        //
        // Bottom-center:
        // return NSPoint(
        //     x: screenFrame.midX - panelSize.width / 2,
        //     y: screenFrame.minY + margin
        // )
    }
}
