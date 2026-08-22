import AppKit
import Foundation
import SwiftUI

@MainActor
final class OverlayWindowService {
    static let shared = OverlayWindowService()

    private var panel: NSPanel?
    private var dismissTask: Task<Void, Never>?
    private var queue: [(reminder: Reminder, settings: AppSettings, onSnooze: () -> Void, onDismiss: () -> Void)] = []
    private var isShowingOverlay = false

    private init() {}

    func show(
        reminder: Reminder,
        settings: AppSettings,
        onSnooze: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        let entry = (reminder: reminder, settings: settings, onSnooze: onSnooze, onDismiss: onDismiss)

        if isShowingOverlay {
            if queue.contains(where: { $0.reminder.id == reminder.id }) {
                print("[OVERLAY SHOW] show() — \"\(reminder.title)\" already queued, skipping duplicate (queue=\(queue.count))")
            } else {
                queue.append(entry)
                print("[OVERLAY SHOW] show() — \"\(reminder.title)\" queued (isShowingOverlay=true, queue=\(queue.count))")
            }
        } else {
            print("[OVERLAY SHOW] show() — \"\(reminder.title)\" presenting immediately")
            present(entry)
        }
    }

    func hide() {
        print("[OVERLAY HIDE] hide() — isShowingOverlay=\(isShowingOverlay) queue=\(queue.count)")
        dismissTask?.cancel()
        dismissTask = nil

        let currentPanel = panel
        panel = nil
        isShowingOverlay = false

        if let currentPanel {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.2
                currentPanel.animator().alphaValue = 0
            }, completionHandler: {
                currentPanel.orderOut(nil)
            })
        }

        showNext()
    }

    private func showNext() {
        guard !queue.isEmpty else {
            print("[OVERLAY NEXT] showNext() — queue empty, done")
            return
        }
        let next = queue.removeFirst()
        print("[OVERLAY NEXT] showNext() — next=\"\(next.reminder.title)\" remaining=\(queue.count)")

        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else {
                print("[OVERLAY NEXT] showNext() — task cancelled before present")
                return
            }
            self?.present(next)
        }
    }

    private func present(_ entry: (reminder: Reminder, settings: AppSettings, onSnooze: () -> Void, onDismiss: () -> Void)) {
        print("[OVERLAY PRESENT] present() — \"\(entry.reminder.title)\" autoDismiss=\(entry.settings.overlayAutoDismissSeconds)s")
        isShowingOverlay = true

        let contentView = OverlayView(
            reminder: entry.reminder,
            autoDismissSeconds: entry.settings.overlayAutoDismissSeconds,
            onSnooze: { [weak self] in
                print("[OVERLAY PRESENT] Snooze tapped for \"\(entry.reminder.title)\"")
                entry.onSnooze()
                self?.hide()
            },
            onDismiss: { [weak self] in
                print("[OVERLAY PRESENT] Dismiss tapped for \"\(entry.reminder.title)\"")
                entry.onDismiss()
                self?.hide()
            }
        )

        let hostingView = NSHostingView(rootView: contentView)
        hostingView.frame.size = hostingView.intrinsicContentSize

        // WINDOW SIZE: floor so the panel never shrinks below these values (points)
        let panelWidth = max(360, hostingView.frame.width)
        let panelHeight = max(120, hostingView.frame.height)

        // POSITION: origin is the bottom-left corner of the panel, in screen coordinates
        let origin = overlayOrigin(
            panelSize: NSSize(width: panelWidth, height: panelHeight),
            on: NSScreen.main?.visibleFrame ?? .zero
        )

        let newPanel = NSPanel(
            contentRect: NSRect(origin: origin, size: NSSize(width: panelWidth, height: panelHeight)),
            // WINDOW CHROME: .borderless = no title bar; .nonactivatingPanel = click buttons without focusing the app
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        // Z-ORDER: .floating sits above most app windows; .statusBar is even higher
        newPanel.level = .floating
        // COLOR / OPACITY: false + clear so rounded SwiftUI corners show through (no square window fill)
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        // SHADOW: AppKit window drop shadow (in addition to OverlayView's card shadow)
        newPanel.hasShadow = true
        // INTERACTION: true would let the user drag the overlay by clicking empty space
        newPanel.isMovableByWindowBackground = false
        // SPACES / FULL SCREEN: follow the user across Spaces and sit over full-screen apps
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        newPanel.contentView = hostingView
        // OPACITY: start fully transparent for the fade-in below
        newPanel.alphaValue = 0

        self.panel = newPanel
        newPanel.orderFrontRegardless()

        // ANIMATION: fade-in duration (seconds) and final opacity (1 = fully visible)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            newPanel.animator().alphaValue = 1
        }

        if entry.reminder.playSound {
            NSSound.beep()
        }

        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(entry.settings.overlayAutoDismissSeconds))
            guard !Task.isCancelled else {
                print("[OVERLAY PRESENT] auto-dismiss cancelled for \"\(entry.reminder.title)\"")
                return
            }
            print("[OVERLAY PRESENT] auto-dismiss firing for \"\(entry.reminder.title)\"")
            self?.hide()
        }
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
