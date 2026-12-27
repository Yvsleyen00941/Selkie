import AppKit
import ApplicationServices

/// Copy, paste and undo in the app you're working in, by choosing them from that app's own menu.
///
/// It never needs control of the whole Mac: access is checked and asked for one app at a time.
enum OtherApps {
    enum Outcome: Equatable, Sendable { case done, unavailable, notFound, notAllowed }

    /// macOS 27.3 lets you allow single apps. Before that it was one switch for everything.
    static var asksPerApp: Bool { if #available(macOS 27.3, *) { true } else { false } }

    static func isAllowed(_ bundleID: String) -> Bool {
        if #available(macOS 27.3, *) {
            return AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionTargetBundleIdentifier as String: bundleID] as CFDictionary)
        }
        return AXIsProcessTrusted()
    }

    /// Has macOS put the question to you, for this one app.
    static func ask(_ bundleID: String) {
        var options: [String: Any] = ["AXTrustedCheckOptionPrompt": true]
        if #available(macOS 27.3, *) { options[kAXTrustedCheckOptionTargetBundleIdentifier as String] = bundleID }
        _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    static func openSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }

    private static let queue = DispatchQueue(label: "Selkie.menus", qos: .userInitiated)

    /// Chooses the menu item with this ⌘ shortcut. Off the main thread: a busy app may take a while to answer.
    static func choose(_ letter: String, in pid: pid_t, completion: @escaping @MainActor (Outcome) -> Void) {
        queue.async {
            let outcome = chooseNow(letter, in: pid)
            DispatchQueue.main.async { MainActor.assumeIsolated { completion(outcome) } }
        }
    }

    /// Waits for the app's answer.
    static func chooseNow(_ letter: String, in pid: pid_t) -> Outcome {
        let app = AXUIElementCreateApplication(pid)
        // On the system-wide element it counts for every question, so an app that hangs can't keep us waiting.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.6)
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(app, kAXMenuBarAttribute as CFString, &value)
        if status == .apiDisabled { return .notAllowed }
        guard status == .success, let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return .notFound }
        let bar = value as! AXUIElement
        // The first menu is the Apple menu; Edit is usually the third, so it's found quickly.
        for title in children(of: bar).dropFirst() {
            for menu in children(of: title) {
                for item in children(of: menu) where matches(item, letter) {
                    let isEnabled = attribute(item, kAXEnabledAttribute) as? Bool ?? true
                    let pressed = AXUIElementPerformAction(item, kAXPressAction as CFString)
                    if pressed == .apiDisabled { return .notAllowed }
                    return pressed == .success && isEnabled ? .done : .unavailable
                }
            }
        }
        return .notFound
    }

    private static func matches(_ item: AXUIElement, _ letter: String) -> Bool {
        guard let character = attribute(item, kAXMenuItemCmdCharAttribute) as? String, character.uppercased() == letter else { return false }
        // 0 is ⌘ alone; ⇧⌘Z is redo and ⌥⇧⌘V pastes in another way.
        return (attribute(item, kAXMenuItemCmdModifiersAttribute) as? Int ?? 0) == 0
    }

    private static func children(of element: AXUIElement) -> [AXUIElement] {
        attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> Any? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }
}
