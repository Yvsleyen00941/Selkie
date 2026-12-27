import AppKit

/// What a button along the top can do. The first group is on from the start and needs nothing; the second
/// works inside other apps, so macOS asks you about each app the first time.
enum PadAction: String, CaseIterable, Identifiable {
    case play, next, previous, mute, windows, screenshot
    case copy, paste, undo

    static let standard: [PadAction] = [.play, .next, .windows, .screenshot]
    static let free: [PadAction] = [.play, .next, .previous, .mute, .windows, .screenshot]
    static let asking: [PadAction] = [.copy, .paste, .undo]

    var id: String { rawValue }

    var title: String {
        switch self {
        case .play: "Play / Pause"
        case .next: "Next"
        case .previous: "Previous"
        case .mute: "Mute"
        case .windows: "Windows"
        case .screenshot: "Screenshot"
        case .copy: "Copy"
        case .paste: "Paste"
        case .undo: "Undo"
        }
    }

    var symbol: String {
        switch self {
        case .play: "playpause.fill"
        case .next: "forward.fill"
        case .previous: "backward.fill"
        case .mute: "speaker.slash.fill"
        case .windows: "macwindow.on.rectangle"
        case .screenshot: "camera.viewfinder"
        case .copy: "doc.on.doc"
        case .paste: "clipboard"
        case .undo: "arrow.uturn.backward"
        }
    }

    /// These cover the screen themselves, so the bar should be gone by then.
    var takesOverTheScreen: Bool { self == .windows || self == .screenshot }

    /// The letter of its menu shortcut (⌘C, ⌘V, ⌘Z), for the ones that live in another app's menu.
    var menuLetter: String? {
        switch self {
        case .copy: "C"
        case .paste: "V"
        case .undo: "Z"
        default: nil
        }
    }

    /// The ones macOS does for any app that asks.
    @MainActor func performFreely() {
        switch self {
        case .play: Music.send(.togglePlayPause)
        case .next: Music.send(.nextTrack)
        case .previous: Music.send(.previousTrack)
        case .mute: Volume.toggleMute()
        case .windows: if !Dock.showWindows() { Self.open("/System/Applications/Mission Control.app") }
        case .screenshot: Self.open("/System/Applications/Utilities/Screenshot.app")
        case .copy, .paste, .undo: break
        }
    }

    @MainActor private static func open(_ path: String) {
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: NSWorkspace.OpenConfiguration())
    }
}

/// Asks the Dock for Mission Control, the way the Mission Control app itself does (looked up at run time).
private enum Dock {
    private typealias Send = @convention(c) (CFString, Int32) -> Int32
    private static let send: Send? = {
        guard let pointer = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CoreDockSendNotification") else { return nil }
        return unsafeBitCast(pointer, to: Send.self)
    }()

    static func showWindows() -> Bool {
        guard let send else { return false }
        return send("com.apple.expose.awake" as CFString, 0) == 0
    }
}

/// Play and skip for whichever app is playing, like the keys on the keyboard (looked up at run time).
private enum Music {
    enum Command: UInt32 { case togglePlayPause = 2, nextTrack = 4, previousTrack = 5 }

    private typealias Send = @convention(c) (UInt32, CFDictionary?) -> Bool
    private static let send: Send? = {
        guard let library = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW),
              let pointer = dlsym(library, "MRMediaRemoteSendCommand") else { return nil }
        return unsafeBitCast(pointer, to: Send.self)
    }()

    static func send(_ command: Command) { _ = send?(command.rawValue, nil) }
}
