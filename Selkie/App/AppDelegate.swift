import AppKit
import SwiftUI

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static let delegate = AppDelegate()
    private let model = SelkieModel()
    private var hud: HudPanel!
    private var statusItem: NSStatusItem!
    private let hintItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let pauseItem = NSMenuItem(title: "Pause", action: #selector(togglePause), keyEquivalent: "")
    private var welcome: WelcomeWindow?
    private var settingsWindow: NSWindow?
    private var monitor: Any?
    private var observers: [NSObjectProtocol] = []

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Preferences.register()
        #if DEBUG
        if Shots.runIfAsked(model) || SelfTest.runIfAsked(model) { return }
        #endif
        // Two copies would both move the volume.
        let twins = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
        if twins.contains(where: { $0 != .current && !$0.isTerminated }) { return NSApp.terminate(nil) }

        hud = HudPanel(model: model)
        model.onHudChange = { [weak self] in self?.hud.update($0) }
        model.begin()
        NSApp.mainMenu = Self.mainMenu()
        buildStatusItem()
        listen()
        if !Preferences.isOn(Preferences.welcomed) { showWelcome() }
    }

    func applicationWillTerminate(_ notification: Notification) { model.finish() }

    /// Opening Selkie again from Finder or Spotlight: there's no Dock icon, so show something.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if welcome?.isVisible == true { welcome?.present() } else { showSettings() }
        return false
    }

    private func listen() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.model.engine.keyChanged(code: event.keyCode, flags: UInt64(event.modifierFlags.rawValue))
            return event
        }
        observers = [
            NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.model.applyPreferences() }
            },
            NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.model.applyPreferences() }
            },
            // The trackpad stops reporting after sleep until it's started again.
            NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                onMain(after: 1) { self?.model.reconnect() }
            },
            NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.model.screenIsAsleep = true }
            },
            NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.model.screenIsAsleep = false }
            },
            // A closed window's drawings shouldn't stay in memory.
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { [weak self] note in
                let closed = (note.object as? NSWindow).map(ObjectIdentifier.init)
                onMain {
                    guard let self, let closed else { return }
                    if self.settingsWindow.map(ObjectIdentifier.init) == closed, self.settingsWindow?.isVisible == false { self.settingsWindow = nil }
                    if self.welcome.map(ObjectIdentifier.init) == closed, self.welcome?.isVisible == false { self.welcome = nil }
                }
            },
        ]
    }

    // MARK: Menu bar

    private func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = SelkieMark.templateImage()
        statusItem.button?.setAccessibilityLabel("Selkie")

        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        hintItem.isEnabled = false
        menu.addItem(hintItem)
        menu.addItem(.separator())
        menu.addItem(pauseItem)
        menu.addItem(NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ","))
        menu.addItem(NSMenuItem(title: "Show Me How Again", action: #selector(showWelcome), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Buy me a coffee…", action: #selector(openCoffee), keyEquivalent: ""))
        for item in menu.items where item.action != nil { item.target = self }
        menu.addItem(NSMenuItem(title: "Quit Selkie", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        model.applyPreferences()
        hintItem.title = !model.hasTrackpad ? "No trackpad found"
            : model.isPaused ? "Paused" : "Hold \(model.key.short) and slide an edge"
        pauseItem.title = model.isPaused ? "Resume" : "Pause"
    }

    @objc private func togglePause() {
        model.isPaused.toggle()
        statusItem.button?.appearsDisabled = model.isPaused
    }

    /// Selkie is free; this opens the tip page in the browser. Selkie itself never goes online.
    @objc private func openCoffee() { NSWorkspace.shared.open(URL(string: "https://yorben.me/coffee/")!) }

    @objc private func showWelcome() {
        if model.isPaused { togglePause() }
        settingsWindow?.close()
        if welcome == nil || welcome?.isVisible == false { welcome = WelcomeWindow(model: model) }
        welcome?.present()
    }

    @objc private func showSettings() {
        model.readLevels()
        if settingsWindow == nil {
            let host = NSHostingController(rootView: SettingsView(model: model))
            host.sizingOptions = .preferredContentSize   // grows and shrinks with what you switch on
            let window = NSWindow(contentViewController: host)
            window.title = "Selkie"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.setContentSize(window.contentViewController?.view.fittingSize ?? .zero)
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    /// Never visible, but it makes ⌘W and ⌘Q work in Selkie's windows.
    private static func mainMenu() -> NSMenu {
        let bar = NSMenu()
        let app = NSMenuItem()
        app.submenu = NSMenu()
        app.submenu?.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        app.submenu?.addItem(withTitle: "Quit Selkie", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        bar.addItem(app)
        return bar
    }
}
