import AppKit
import SwiftUI

/// A small note beside System Settings that says which button to press, and which one to leave alone.
@MainActor
final class AccessGuide {
    static let shared = AccessGuide()
    private var panel: NSPanel?
    private var timer: Timer?
    private var hasSeenSettings = false
    private var patience = 0

    func open() {
        OtherApps.openSettings()
        guard OtherApps.asksPerApp else { return }   // older systems have a plain switch
        if panel == nil { panel = makePanel() }
        hasSeenSettings = false
        patience = 0
        place()
        panel?.orderFrontRegardless()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.follow() }
        }
    }

    func close() {
        timer?.invalidate()
        timer = nil
        panel?.orderOut(nil)
    }

    /// Stays beside System Settings and leaves with it.
    private func follow() {
        if Self.settingsFrame() != nil {
            hasSeenSettings = true
            place()
        } else {
            patience += 1
            let isRunning = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences").isEmpty == false
            if (hasSeenSettings && !isRunning) || (!hasSeenSettings && patience > 40) { close() }
        }
    }

    private func place() {
        guard let panel, let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let size = panel.frame.size
        guard let settings = Self.settingsFrame() else {
            if !hasSeenSettings {
                panel.setFrameOrigin(NSPoint(x: screen.visibleFrame.maxX - size.width - 24, y: screen.visibleFrame.midY - size.height / 2))
            }
            return
        }
        let area = (NSScreen.screens.first { $0.frame.intersects(settings) } ?? screen).visibleFrame
        var x = settings.maxX + 14
        if x + size.width > area.maxX { x = settings.minX - 14 - size.width }
        if x < area.minX { x = area.maxX - size.width - 10 }   // no room on either side: the far edge
        let y = min(max(settings.maxY - size.height, area.minY + 10), area.maxY - size.height)
        let origin = NSPoint(x: x.rounded(), y: y.rounded())
        guard origin != panel.frame.origin else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = panel.isVisible ? 0.25 : 0
            panel.animator().setFrameOrigin(origin)
        }
    }

    /// Where System Settings is. Window positions are open to every app; their contents are not.
    private static func settingsFrame() -> NSRect? {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences")
        guard let pid = running.first?.processIdentifier,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        let frames = list.compactMap { info -> CGRect? in
            guard info[kCGWindowOwnerPID as String] as? pid_t == pid, info[kCGWindowLayer as String] as? Int == 0,
                  let bounds = info[kCGWindowBounds as String] else { return nil }
            return CGRect(dictionaryRepresentation: bounds as! CFDictionary)
        }
        guard let frame = frames.max(by: { $0.width * $0.height < $1.width * $1.height }), frame.width > 300 else { return nil }
        let height = NSScreen.screens.first?.frame.height ?? 0
        return NSRect(x: frame.minX, y: height - frame.maxY, width: frame.width, height: frame.height)
    }

    private func makePanel() -> NSPanel {
        let host = NSHostingView(rootView: AccessGuideView { [weak self] in self?.close() })
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        panel.contentView = host
        return panel
    }
}

struct AccessGuideView: View {
    let close: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Only the apps you pick")
                        .font(.system(size: 20, weight: .bold))
                        .tracking(-0.6)
                    Text("Selkie doesn’t need your whole Mac.")
                        .font(.system(size: 13, weight: .medium))
                        .opacity(0.62)
                }
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(.primary.opacity(0.08)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }

            step(1, "Find Selkie in the list. Not there? Click **+** and choose it.")
            VStack(alignment: .leading, spacing: 10) {
                step(2, "macOS shows two buttons. Take the blue one.")
                VStack(spacing: 7) {
                    choice("Choose Apps", isRight: true, note: "This one")
                    choice("Override System Protections", isRight: false, note: "Not needed")
                }
                .padding(.leading, 34)
            }
            step(3, "Add the apps you copy and paste in, like Notes or Safari.")
            step(4, "Each one starts on **Ask First**. Change that if you don’t want to be asked again.")

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "hand.raised.fill").foregroundStyle(Palette.peachDeep)
                Text("Seeing a red screen with five OK buttons? That’s the other button. Click Cancel and go back.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.system(size: 12, weight: .medium))
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.peach.opacity(scheme == .dark ? 0.14 : 0.38)))
        }
        .padding(20)
        .frame(width: 372)
        .foregroundStyle(scheme == .dark ? Color(white: 0.96) : Palette.ink)
        .background {
            let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
            ZStack {
                shape.fill(LinearGradient(
                    colors: scheme == .dark ? [Color(hex: 0x252A44), Color(hex: 0x3A3248)] : [Color(hex: 0xE6EDFB), Color(hex: 0xFAEBE2)],
                    startPoint: .topTrailing, endPoint: .bottomLeading
                ))
                Grain().opacity(0.6).clipShape(shape)
                shape.strokeBorder(.white.opacity(scheme == .dark ? 0.16 : 0.8), lineWidth: 1)
            }
        }
    }

    private func step(_ number: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 11) {
            Text("\(number)")
                .font(.system(size: 12, weight: .bold))
                .frame(width: 23, height: 23)
                .background(Circle().fill(.primary.opacity(0.08)))
            Text(text)
                .font(.system(size: 13, weight: .medium))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func choice(_ title: String, isRight: Bool, note: String) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .fixedSize()
                .foregroundStyle(isRight ? .white : .primary.opacity(0.4))
                .padding(.horizontal, 11)
                .frame(height: 25)
                .background(Capsule().fill(isRight ? AnyShapeStyle(Color(hex: 0x0A7AFF)) : AnyShapeStyle(.primary.opacity(0.07))))
            Text(note)
                .font(.system(size: 11.5, weight: isRight ? .semibold : .medium))
                .opacity(isRight ? 1 : 0.45)
            Spacer(minLength: 0)
        }
    }
}
