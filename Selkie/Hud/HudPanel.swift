import AppKit
import SwiftUI

/// Holds the bar at the foot of the screen. Clicks go straight through and it never takes the keyboard.
final class HudPanel: NSPanel {
    static let size = NSSize(width: 460, height: 260)
    private var hide: DispatchWorkItem?

    init(model: SelkieModel) {
        super.init(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        ignoresMouseEvents = true
        animationBehavior = .none
        let host = NSHostingView(rootView: HudView(model: model))
        host.sizingOptions = []
        host.frame = NSRect(origin: .zero, size: Self.size)
        host.autoresizingMask = [.width, .height]
        contentView = host
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func update(_ hud: SelkieModel.Hud) {
        hide?.cancel()
        if hud == .hidden {
            // Let it slide away first.
            let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.orderOut(nil) } }
            hide = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
        } else if !isVisible, let screen = NSScreen.underPointer {
            let bottom = max(screen.visibleFrame.minY, screen.frame.minY + 24)
            setFrameOrigin(NSPoint(x: (screen.frame.midX - Self.size.width / 2).rounded(), y: (bottom + 8).rounded()))
            orderFrontRegardless()
        }
    }
}
