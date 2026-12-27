import Foundation

/// Decides what a finger on the trackpad means while the key is held. Pure logic: no system calls, no clock.
///
/// The rule that keeps it calm: a touch belongs to Selkie only if it *lands* in a zone (or already rests there
/// when the key goes down). Everything else stays a normal trackpad.
struct PadMachine {
    struct Touch: Equatable {
        var id: Int
        /// 0…1 from the left and from the bottom of the trackpad.
        var x: Double
        var y: Double
    }

    enum Side: Equatable { case left, right }

    enum Zone: Equatable {
        case side(Side)
        case top(Int)
        case middle
    }

    struct Layout: Equatable {
        var edge = 0.12
        var top = 0.19
        var buttons = 4
        var topIsOn = true

        /// Finger-sized zones, whatever the size of the trackpad (in hundredths of a millimetre).
        static func fitting(width: Int, height: Int, topIsOn: Bool) -> Layout {
            guard width > 0, height > 0 else { return Layout(topIsOn: topIsOn) }
            return Layout(
                edge: min(0.16, max(0.08, 1500 / Double(width))),
                top: min(0.24, max(0.12, 1450 / Double(height))),
                topIsOn: topIsOn
            )
        }

        func zone(x: Double, y: Double) -> Zone {
            if topIsOn, y > 1 - top { return .top(min(buttons - 1, max(0, Int(x * Double(buttons))))) }
            if x < edge { return .side(.left) }
            if x > 1 - edge { return .side(.right) }
            return .middle
        }
    }

    enum Event: Equatable {
        case keyDown, keyUp
        case began(Side), moved(Side, Double), ended(Side)
        case pressed(Int), tapped(Int), released(Int)
    }

    private struct Claim {
        let id: Int
        let zone: Zone
        let start: Touch
        let time: TimeInterval
        var last: Touch
        var isSliding = false
        var hasDrifted = false
    }

    var layout = Layout()
    /// How far a finger has to travel for the whole range, as a part of the trackpad's height.
    static let fullTravel = 0.72
    /// A resting finger wobbles; nothing changes until it has really moved.
    static let slack = 0.018
    static let tapTime = 0.6
    static let tapDrift = 0.07

    private(set) var isHeld = false
    /// Another key was pressed while holding: this is a normal shortcut, so stay out of it until the key is up.
    private(set) var isSuspended = false
    private var claim: Claim?
    private var judged: Set<Int> = []

    var isClaiming: Bool { claim != nil }

    mutating func step(touches: [Touch], held: Bool, typed: Bool, now: TimeInterval) -> [Event] {
        var events: [Event] = []

        if held != isHeld {
            isHeld = held
            judged.removeAll()
            if held {
                isSuspended = false
                events.append(.keyDown)
            } else {
                events += letGo()
                if !isSuspended { events.append(.keyUp) }
                isSuspended = false
            }
        }
        guard isHeld, !isSuspended else { return events }

        if typed {
            events += letGo()
            isSuspended = true
            events.append(.keyUp)
            return events
        }

        if var current = claim {
            if let touch = touches.first(where: { $0.id == current.id }) {
                events += follow(touch, &current)
                claim = current
            } else {
                events += lift(current, now: now)
                claim = nil
            }
        }

        judged.formIntersection(touches.map(\.id))
        for touch in touches where !judged.contains(touch.id) {
            judged.insert(touch.id)
            guard claim == nil else { continue }
            let zone = layout.zone(x: touch.x, y: touch.y)
            switch zone {
            case .side(let side): events.append(.began(side))
            case .top(let index): events.append(.pressed(index))
            case .middle: continue
            }
            claim = Claim(id: touch.id, zone: zone, start: touch, time: now, last: touch)
        }
        return events
    }

    private func follow(_ touch: Touch, _ current: inout Claim) -> [Event] {
        guard case .side(let side) = current.zone else {
            if hypot(touch.x - current.start.x, touch.y - current.start.y) > Self.tapDrift { current.hasDrifted = true }
            return []
        }
        if !current.isSliding {
            guard abs(touch.y - current.start.y) > Self.slack else { return [] }
            current.isSliding = true
            // Start counting from here, so the first step isn't a jump.
            current.last = touch
            return []
        }
        let delta = touch.y - current.last.y
        guard delta != 0 else { return [] }
        current.last = touch
        return [.moved(side, delta / Self.fullTravel)]
    }

    private func lift(_ current: Claim, now: TimeInterval) -> [Event] {
        switch current.zone {
        case .side(let side): return [.ended(side)]
        case .top(let index):
            return now - current.time <= Self.tapTime && !current.hasDrifted ? [.tapped(index)] : [.released(index)]
        case .middle: return []
        }
    }

    private mutating func letGo() -> [Event] {
        defer { claim = nil }
        switch claim?.zone {
        case .side(let side): return [.ended(side)]
        case .top(let index): return [.released(index)]
        default: return []
        }
    }
}
