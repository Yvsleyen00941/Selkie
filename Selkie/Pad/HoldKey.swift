import CoreGraphics

/// The key you hold. Only keys that do nothing on their own.
enum HoldKey: String, CaseIterable, Identifiable {
    case rightCommand, rightOption, rightControl, rightShift, leftControl, fn

    var id: String { rawValue }

    var keyCode: CGKeyCode {
        switch self {
        case .rightCommand: 54
        case .rightOption: 61
        case .rightControl: 62
        case .rightShift: 60
        case .leftControl: 59
        case .fn: 63
        }
    }

    /// The bit for this exact key (left and right apart) in a modifier flags value, from IOLLEvent.h.
    var deviceBit: UInt64 {
        switch self {
        case .rightCommand: 0x10
        case .rightOption: 0x40
        case .rightControl: 0x2000
        case .rightShift: 0x4
        case .leftControl: 0x1
        case .fn: 0x800000
        }
    }

    /// The bit shared by the left and right key.
    var family: CGEventFlags {
        switch self {
        case .rightCommand: .maskCommand
        case .rightOption: .maskAlternate
        case .rightControl, .leftControl: .maskControl
        case .rightShift: .maskShift
        case .fn: .maskSecondaryFn
        }
    }

    var isOnTheLeft: Bool { self == .leftControl || self == .fn }

    var symbol: String {
        switch self {
        case .rightCommand: "⌘"
        case .rightOption: "⌥"
        case .rightControl, .leftControl: "⌃"
        case .rightShift: "⇧"
        case .fn: "fn"
        }
    }

    /// What is printed on the key.
    var word: String {
        switch self {
        case .rightCommand: "command"
        case .rightOption: "option"
        case .rightControl, .leftControl: "control"
        case .rightShift: "shift"
        case .fn: "globe"
        }
    }

    var title: String {
        switch self {
        case .rightCommand: "Right ⌘ Command"
        case .rightOption: "Right ⌥ Option"
        case .rightControl: "Right ⌃ Control"
        case .rightShift: "Right ⇧ Shift"
        case .leftControl: "Left ⌃ Control"
        case .fn: "fn (Globe)"
        }
    }

    /// For in a sentence: "Hold right ⌘".
    var short: String {
        switch self {
        case .rightCommand: "right ⌘"
        case .rightOption: "right ⌥"
        case .rightControl: "right ⌃"
        case .rightShift: "right ⇧"
        case .leftControl: "left ⌃"
        case .fn: "fn"
        }
    }
}
