import AppKit
import Observation

/// The one place where touches become sound and light.
@MainActor
@Observable
final class SelkieModel {
    enum Hud: Equatable {
        case hidden
        case map
        case slider(Control)
        case done(PadAction)
        case trouble(String)
    }

    private(set) var hud: Hud = .hidden
    private(set) var volume = 0.5
    private(set) var brightness = 0.75
    private(set) var active: Control?
    private(set) var pressed: Int?
    /// Rises while a finger moves, then settles: the height of the waves.
    private(set) var stir = 0.0
    private(set) var isSwapped = false
    private(set) var key = HoldKey.rightCommand
    private(set) var actions = PadAction.standard
    private(set) var hasTrackpad = true
    var isPaused = false { didSet { applyPreferences() } }

    /// The welcome window listens along, and shows things itself instead of the bar on screen.
    @ObservationIgnored var listener: ((PadMachine.Event) -> Void)?
    /// While true, the top buttons only light up. Nobody wants a surprise undo from a tutorial.
    @ObservationIgnored var isRehearsing = false
    @ObservationIgnored var hidesHud = false { didSet { if hidesHud { show(.hidden) } } }
    @ObservationIgnored var onHudChange: ((Hud) -> Void)?

    @ObservationIgnored let engine = PadEngine()
    @ObservationIgnored let pointer = PointerGuard()
    @ObservationIgnored private let haptics = Haptics()
    @ObservationIgnored private let sound = Writer()
    @ObservationIgnored private let light = Writer()
    @ObservationIgnored private var display: CGDirectDisplayID?
    @ObservationIgnored private var isHolding = false
    @ObservationIgnored private var next: DispatchWorkItem?
    @ObservationIgnored private var calm: DispatchWorkItem?

    #if DEBUG
    /// Demo runs move the drawings, never the real volume, brightness or pointer.
    @ObservationIgnored var isDemo = false
    #else
    private let isDemo = false
    #endif

    func begin() {
        engine.onEvent = { [weak self] in self?.handle($0) }
        engine.multitouch.onDevicesChange = { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.hasTrackpad = self.engine.multitouch.hasTrackpad
                self.haptics.connect(self.engine.multitouch.hapticIDs)
            }
        }
        applyPreferences()
        engine.begin()
        readLevels()
    }

    func applyPreferences() {
        key = Preferences.key
        if actions != Preferences.topActions { actions = Preferences.topActions }
        isSwapped = Preferences.isOn(Preferences.isSwapped)
        engine.configure(key: key, topIsOn: topIsOn, isPaused: isPaused)
        updateIdleWatch()
    }

    var topIsOn: Bool { Preferences.isOn(Preferences.topButtons) }

    @ObservationIgnored var screenIsAsleep = false { didSet { updateIdleWatch() } }

    private func updateIdleWatch() {
        engine.watchWhileIdle(Preferences.isOn(Preferences.showsMap) && !isPaused && !screenIsAsleep)
    }

    func reconnect() { engine.multitouch.connect() }

    /// Before quitting: never leave the pointer stuck.
    func finish() { pointer.release() }

    func readLevels() {
        guard !isDemo else { return }
        if let level = Volume.read() { volume = level }
        display = Brightness.display()
        if let display, let level = Brightness.read(display) { brightness = level }
    }

    // MARK: Events

    func handle(_ event: PadMachine.Event) {
        switch event {
        case .keyDown:
            isHolding = true
            // Only for who waits: a quick slide or a normal shortcut never flashes the map.
            if Preferences.isOn(Preferences.showsMap) {
                after(0.35) { [weak self] in
                    guard let self, self.isHolding, self.active == nil else { return }
                    self.readLevels()
                    self.show(.map)
                }
            }
        case .keyUp:
            isHolding = false
            pressed = nil
            if hud == .map { show(.hidden) } else if hud == .hidden { next?.cancel() } else { settle() }
        case .began(let side):
            begin(control(on: side))
        case .moved(let side, let delta):
            move(control(on: side), by: delta)
        case .ended:
            pointer.release()
            active = nil
            settle()
        case .pressed(let index):
            if !isDemo { pointer.hold() }
            next?.cancel()
            pressed = index
            if hud == .hidden { readLevels() }
            show(.map)
            tick(.light)
        case .released:
            pointer.release()
            pressed = nil
            settle()
        case .tapped(let index):
            pointer.release()
            pressed = nil
            tick(.medium)
            if actions.indices.contains(index), !isRehearsing, !isDemo { perform(actions[index]) }
        }
        listener?(event)
    }

    private func control(on side: PadMachine.Side) -> Control { (side == .right) != isSwapped ? .volume : .brightness }

    private func begin(_ control: Control) {
        next?.cancel()
        active = control
        if isDemo { return show(.slider(control)) }
        pointer.hold()
        switch control {
        case .volume:
            guard let level = Volume.read() else { return trouble("This output has no volume of its own") }
            volume = level
        case .brightness:
            display = Brightness.display()
            guard let display, let level = Brightness.read(display) else { return trouble("This screen can’t be dimmed from here") }
            brightness = level
        }
        show(.slider(control))
        tick(.light)
    }

    private func trouble(_ message: String) {
        active = nil
        show(.trouble(message))
    }

    private func move(_ control: Control, by delta: Double) {
        pointer.steady()
        guard active == control else { return }
        let old = control == .volume ? volume : brightness
        let new = min(1, max(0, old + delta))
        guard new != old else { return }
        switch control {
        case .volume:
            volume = new
            if !isDemo { sound.write(new) { Volume.write($0) } }
        case .brightness:
            brightness = new
            if let display, !isDemo { light.write(new) { Brightness.write($0, to: display) } }
        }
        // One tick for each of the sixteen steps the keys have, a firmer one at either end.
        if new == 0 || new == 1 { tick(.firm) } else if Int(old * 16) != Int(new * 16) { tick(.light) }
        ripple()
    }

    private func ripple() {
        stir = 1
        calm?.cancel()
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.stir = 0 } }
        calm = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: work)
    }

    #if DEBUG
    /// For the film: shows the answer to a tap without doing it.
    func demoDone(_ action: PadAction) {
        show(.done(action))
        settle()
    }
    #endif

    private func perform(_ action: PadAction) {
        if let letter = action.menuLetter { return choose(action, letter) }
        if action.takesOverTheScreen {
            show(.hidden)
            return afterTheClick { action.performFreely() }
        }
        action.performFreely()
        if action == .mute {
            // Show where the sound is now: the same button also brings it back.
            guard let level = Volume.read() else { return say("This output has no volume of its own") }
            volume = level
            show(.slider(.volume))
            return settle()
        }
        show(.done(action))
        settle()
    }

    /// With tap to click on, macOS sends a click just after the finger lifts. That click would close Mission
    /// Control the moment it opens, so let the pointer guard catch it first.
    private func afterTheClick(tries: Int = 20, _ body: @escaping @MainActor () -> Void) {
        onMain(after: tries == 20 ? PointerGuard.clickTime + 0.03 : 0.05) { [weak self] in
            if tries > 0, CGEventSource.buttonState(.combinedSessionState, button: .left) {
                self?.afterTheClick(tries: tries - 1, body)
            } else {
                body()
            }
        }
    }

    /// Copy, paste and undo happen in the app in front. The first time there, macOS asks if that's all right.
    private func choose(_ action: PadAction, _ letter: String) {
        guard let app = NSWorkspace.shared.frontmostApplication, app != .current, let id = app.bundleIdentifier else { return settle() }
        let name = app.localizedName ?? "this app"
        guard OtherApps.isAllowed(id) else { return ask(id, name) }
        OtherApps.choose(letter, in: app.processIdentifier) { [weak self] outcome in
            guard let self, self.active == nil, self.pressed == nil else { return }
            switch outcome {
            case .done:
                self.show(.done(action))
                self.settle()
            case .unavailable: self.say("Nothing to \(action.title.lowercased()) here")
            case .notFound: self.say("\(name) has no \(action.title) in its menus")
            case .notAllowed: self.ask(id, name)
            }
        }
    }

    @ObservationIgnored private var asked: Set<String> = []

    private func ask(_ id: String, _ name: String) {
        // Asked before and still not allowed: macOS may stay silent now, so show the way once.
        if asked.contains(id) {
            say("Selkie isn’t allowed in \(name) yet")
            if asked.insert("guide").inserted { AccessGuide.shared.open() }
            return
        }
        asked.insert(id)
        OtherApps.ask(id)
        say("macOS will ask if Selkie may do this in \(name)")
    }

    private func say(_ message: String) {
        show(.trouble(message))
        settle(after: 2.6)
    }

    private func tick(_ tick: Haptics.Tick) {
        if Preferences.isOn(Preferences.haptics), !isDemo { haptics.play(tick) }
    }

    // MARK: The bar on screen

    private func show(_ new: Hud) {
        let new = hidesHud ? .hidden : new
        guard hud != new else { return }
        hud = new
        onHudChange?(new)
    }

    /// Stays a moment after the finger lifts, then goes away, or back to the map while the key is held.
    private func settle(after delay: TimeInterval = 0.8) {
        after(delay) { [weak self] in
            guard let self, self.active == nil, self.pressed == nil else { return }
            self.show(self.isHolding && Preferences.isOn(Preferences.showsMap) ? .map : .hidden)
        }
    }

    private func after(_ delay: TimeInterval, _ body: @escaping @MainActor () -> Void) {
        next?.cancel()
        let work = DispatchWorkItem { MainActor.assumeIsolated { body() } }
        next = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }
}

/// Writes levels off the main thread and skips the ones that are already out of date, so a slow
/// Bluetooth speaker can't make the slider lag.
private final class Writer: @unchecked Sendable {
    private let lock = NSLock()
    private let queue = DispatchQueue(label: "Selkie.levels", qos: .userInteractive)
    private var waiting: (() -> Void)?

    func write(_ level: Double, _ body: @escaping @Sendable (Double) -> Void) {
        let isFirst = lock.withLock {
            defer { waiting = { body(level) } }
            return waiting == nil
        }
        guard isFirst else { return }
        queue.async { [self] in
            let latest = lock.withLock {
                defer { waiting = nil }
                return waiting
            }
            latest?()
        }
    }
}
