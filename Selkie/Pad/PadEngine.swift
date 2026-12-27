import AppKit

/// Connects the trackpad, the key and the pointer to `PadMachine`, and reports what happened on the main actor.
///
/// It only asks macOS "is that one key down?", which needs no permission: it can't see what you type.
final class PadEngine: @unchecked Sendable {
    let multitouch = Multitouch()

    private let lock = NSLock()
    private var machine = PadMachine()
    private var touches: [Int: [PadMachine.Touch]] = [:]
    private var key = HoldKey.rightCommand
    private var isPaused = false
    private var topIsOn = false
    private var watched = false          // the key as seen in events, next to polling
    private var heldSince: TimeInterval = 0
    private var showsTouches = false
    #if DEBUG
    /// Demo runs hold a pretend key.
    var pretendHeld: Bool?
    /// The self test counts real fingers instead of listening to them.
    var ignoresRealFingers = false
    private(set) var realFrames = 0
    #endif

    /// Everything below is only touched on the main actor.
    @MainActor var onEvent: ((PadMachine.Event) -> Void)?
    @MainActor var onTouches: (([PadMachine.Touch]) -> Void)?
    private var timer: DispatchSourceTimer?
    private var idleTimer: DispatchSourceTimer?

    // MARK: Settings

    func configure(key: HoldKey, topIsOn: Bool, isPaused: Bool) {
        lock.withLock {
            self.key = key
            self.topIsOn = topIsOn
            self.isPaused = isPaused
            watched = false
            machine.layout.topIsOn = topIsOn
        }
        look()
    }

    func reportTouches(_ on: Bool) { lock.withLock { showsTouches = on } }

    // MARK: Input

    func begin() {
        multitouch.begin { [weak self] device, fingers, size in
            #if DEBUG
            if let self, self.ignoresRealFingers { self.realFrames += 1; return }
            #endif
            self?.receive(device: device, fingers: fingers, size: size)
        }
    }

    func receive(device: Int, fingers: [PadMachine.Touch], size: (width: Int, height: Int)) {
        lock.lock()
        if !fingers.isEmpty, !machine.isClaiming {
            machine.layout = .fitting(width: size.width, height: size.height, topIsOn: topIsOn)
        }
        // Two trackpads can use the same finger numbers.
        touches[device] = fingers.isEmpty ? nil : fingers.map { .init(id: $0.id ^ (device << 8), x: $0.x, y: $0.y) }
        let shown = showsTouches ? fingers : nil
        let events = step()
        lock.unlock()
        deliver(events, touches: shown)
    }

    /// The key as an event reported it, for the moments no finger is down.
    func keyChanged(code: CGKeyCode, flags: UInt64) {
        lock.lock()
        if code == key.keyCode { watched = flags & key.deviceBit != 0 }
        lock.unlock()
        look()
    }

    /// Looks at the key again without a new touch.
    func look() {
        lock.lock()
        let events = step()
        lock.unlock()
        deliver(events, touches: nil)
    }

    var isClaiming: Bool { lock.withLock { machine.isClaiming } }

    // MARK: The step

    /// Call with the lock held.
    private func step() -> [PadMachine.Event] {
        let now = ProcessInfo.processInfo.systemUptime
        let held = !isPaused && isKeyDown()
        if held, !machine.isHeld { heldSince = now }
        var typed = false
        if held, machine.isHeld {
            let lastKey = now - CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
            typed = lastKey > heldSince + 0.03
        }
        #if DEBUG
        if pretendHeld != nil { typed = false }
        #endif
        return machine.step(touches: touches.values.flatMap { $0 }, held: held, typed: typed, now: now)
    }

    private func isKeyDown() -> Bool {
        #if DEBUG
        if let pretendHeld { return pretendHeld }
        #endif
        let flags = CGEventSource.flagsState(.combinedSessionState)
        // An event we missed can't leave the key stuck: the plain ⌘ (or ⌥, ⌃…) state has the last word.
        guard flags.contains(key.family) || CGEventSource.keyState(.combinedSessionState, key: key.keyCode) else {
            watched = false
            return false
        }
        return watched || flags.rawValue & key.deviceBit != 0 || CGEventSource.keyState(.combinedSessionState, key: key.keyCode)
    }

    private func deliver(_ events: [PadMachine.Event], touches: [PadMachine.Touch]?) {
        guard !events.isEmpty || touches != nil else { return }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if let touches { self.onTouches?(touches) }
                for event in events {
                    if event == .keyDown { self.watchForRelease() }
                    self.onEvent?(event)
                }
            }
        }
    }

    /// For the map: notices the key when no finger is down. A few looks a second, and none while the screen sleeps.
    @MainActor func watchWhileIdle(_ on: Bool) {
        guard on != (idleTimer != nil) else { return }
        idleTimer?.cancel()
        idleTimer = nil
        guard on else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 0.12, repeating: 0.12, leeway: .milliseconds(40))
        timer.setEventHandler { [weak self] in
            guard let self, self.timer == nil else { return }
            self.look()
        }
        idleTimer = timer
        timer.resume()
    }

    /// While the key is held, checks for its release even if no finger moves. Stops by itself.
    @MainActor private func watchForRelease() {
        guard timer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 0.03, repeating: 0.03, leeway: .milliseconds(5))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            self.look()
            if !self.lock.withLock({ self.machine.isHeld }) {
                self.timer?.cancel()
                self.timer = nil
            }
        }
        self.timer = timer
        timer.resume()
    }
}
