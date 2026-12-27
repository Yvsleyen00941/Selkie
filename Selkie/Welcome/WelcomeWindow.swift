import AppKit
import SwiftUI

/// The first thing you see: no slides, but your own trackpad, live.
final class WelcomeWindow: NSWindow, NSWindowDelegate {
    static let size = NSSize(width: 780, height: 620)
    private let model: SelkieModel
    private let guide: WelcomeGuide

    init(model: SelkieModel) {
        self.model = model
        guide = WelcomeGuide(model: model)
        super.init(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        title = "Welcome to Selkie"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = true
        isReleasedWhenClosed = false
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true
        delegate = self
        guide.onFinish = { [weak self] in self?.leave() }
        let host = NSHostingView(rootView: WelcomeView(model: model, guide: guide))
        host.sizingOptions = []
        contentView = host
        setContentSize(Self.size)
        center()
    }

    func present() {
        let isNew = !isVisible
        if isNew {
            model.listener = { [weak self] in self?.guide.hear($0) }
            model.engine.onTouches = { [weak self] in self?.guide.feel($0) }
            model.engine.reportTouches(true)
            alphaValue = 0
        }
        NSApp.activate(ignoringOtherApps: true)
        makeKeyAndOrderFront(nil)
        guard isNew else { return }
        NSAnimationContext.runAnimationGroup { $0.duration = 0.35; animator().alphaValue = 1 }
        guide.play()
    }

    // While this window is in front, Selkie shows itself here and the buttons are practice. Behind another
    // window everything works as usual, so a forgotten welcome never makes the buttons look broken.
    func windowDidBecomeKey(_ notification: Notification) { rehearse(true) }
    func windowDidResignKey(_ notification: Notification) { rehearse(false) }

    private func rehearse(_ on: Bool) {
        model.isRehearsing = on
        model.hidesHud = on
    }

    private func leave() {
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.3; animator().alphaValue = 0 }) { [weak self] in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    func windowWillClose(_ notification: Notification) {
        guide.stop()
        contentView = nil   // stops the water; nothing should keep moving in a closed window
        model.listener = nil
        rehearse(false)
        model.engine.onTouches = nil
        model.engine.reportTouches(false)
        // Closing halfway counts too: it shouldn't nag at every launch. The menu can bring it back.
        UserDefaults.standard.set(true, forKey: Preferences.welcomed)
    }
}
