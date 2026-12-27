import AppKit

/// The brightness of a display, through macOS's own DisplayServices (looked up at run time, like the trackpad).
enum Brightness {
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias Can = @convention(c) (CGDirectDisplayID) -> Bool

    private static let library = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
    private static func symbol<T>(_ name: String, as type: T.Type) -> T? {
        guard let library, let pointer = dlsym(library, name) else { return nil }
        return unsafeBitCast(pointer, to: type)
    }
    private static let get = symbol("DisplayServicesGetBrightness", as: Get.self)
    private static let set = symbol("DisplayServicesSetBrightness", as: Set.self)
    private static let can = symbol("DisplayServicesCanChangeBrightness", as: Can.self)

    /// The lowest Selkie goes. At zero the backlight is off and you couldn't see the way back.
    static let floor = 0.03

    /// The display under the pointer if it can be dimmed, otherwise the Mac's own.
    @MainActor static func display() -> CGDirectDisplayID? {
        var candidates: [CGDirectDisplayID] = []
        if let screen = NSScreen.underPointer?.displayID { candidates.append(screen) }
        candidates += NSScreen.screens.compactMap(\.displayID).filter { CGDisplayIsBuiltin($0) != 0 }
        return candidates.first { can?($0) ?? (CGDisplayIsBuiltin($0) != 0) }
    }

    /// 0…1 between the floor and full brightness.
    static func read(_ display: CGDirectDisplayID) -> Double? {
        var value: Float = 0
        guard let get, get(display, &value) == 0 else { return nil }
        return min(1, max(0, (Double(value) - floor) / (1 - floor)))
    }

    static func write(_ level: Double, to display: CGDirectDisplayID) {
        _ = set?(display, Float(floor + min(1, max(0, level)) * (1 - floor)))
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber).map { CGDirectDisplayID($0.uint32Value) }
    }

    static var underPointer: NSScreen? {
        let point = NSEvent.mouseLocation
        return screens.first { NSMouseInRect(point, $0.frame, false) } ?? main
    }
}
