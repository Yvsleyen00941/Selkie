import AppKit

/// Keeps the pointer still while a finger is on one of Selkie's edges, and catches the click of a tap.
///
/// Needs no permission: instead of listening in on other apps' clicks, it puts a small invisible window of its
/// own under the pointer for as long as the finger is there.
@MainActor
final class PointerGuard {
    /// How long after a tap its click can still arrive.
    static let clickTime = 0.35
    private var anchor: CGPoint?
    private lazy var shield = Shield()
    private var lower: DispatchWorkItem?

    func hold() {
        lower?.cancel()
        shield.raise(at: NSEvent.mouseLocation)
        guard anchor == nil else { return }
        anchor = CGEvent(source: nil)?.location
        CGAssociateMouseAndMouseCursorPosition(0)
    }

    /// Puts the pointer back if it moved anyway.
    func steady() {
        guard let anchor, let now = CGEvent(source: nil)?.location, hypot(now.x - anchor.x, now.y - anchor.y) > 1 else { return }
        CGWarpMouseCursorPosition(anchor)
    }

    func release() {
        guard anchor != nil else { return }
        steady()
        anchor = nil
        CGAssociateMouseAndMouseCursorPosition(1)
        // A tap-to-click arrives a moment after the finger is gone.
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.shield.orderOut(nil) } }
        lower = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.clickTime, execute: work)
    }

    var isHolding: Bool { anchor != nil }
    var isShielding: Bool { shield.isVisible }

    private final class Shield: NSPanel {
        init() {
            super.init(contentRect: NSRect(x: 0, y: 0, width: 80, height: 80), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            level = .screenSaver
            collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
            // Just enough to be there: a fully clear window lets clicks through.
            backgroundColor = NSColor(white: 0.5, alpha: 0.004)
            isOpaque = false
            hasShadow = false
            hidesOnDeactivate = false
            isReleasedWhenClosed = false
            animationBehavior = .none
            ignoresMouseEvents = false
            setAccessibilityElement(false)
        }

        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }

        func raise(at point: NSPoint) {
            setFrameOrigin(NSPoint(x: point.x - frame.width / 2, y: point.y - frame.height / 2))
            orderFrontRegardless()
        }
    }
}
