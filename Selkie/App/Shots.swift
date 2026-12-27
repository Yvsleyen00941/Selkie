#if DEBUG
import AppKit
import ScreenCaptureKit
import SwiftUI

/// Debug builds only. Opened with `-SelkieShots <folder>`, Selkie photographs its own windows and quits. The
/// levels are made up: the real volume, brightness and pointer stay as they are.
@MainActor
enum Shots {
    private static var kept: [NSWindow] = []

    static func runIfAsked(_ model: SelkieModel) -> Bool {
        guard let path = UserDefaults.standard.string(forKey: "SelkieShots") else { return false }
        model.isDemo = true
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        Task { UserDefaults.standard.bool(forKey: "SelkieFilm") ? await film(model, into: folder) : await run(model, into: folder) }
        return true
    }

    private static func run(_ model: SelkieModel, into folder: URL) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let dark = UserDefaults.standard.bool(forKey: "SelkieDark")
        NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let name = dark ? "dark-" : ""

        let guide = WelcomeGuide(model: model)
        model.listener = { guide.hear($0) }
        model.hidesHud = true
        let window = stage(WelcomeView(model: model, guide: guide), WelcomeWindow.size)
        await pause(0.3)
        guide.play()
        for (index, wait) in [0.35, 0.3, 0.45, 0.45, 1.6].enumerated() {
            await pause(wait)
            await capture(window, "\(name)1-hello-\(index)", into: folder)
        }
        guide.go(to: .hold)
        await pause(1)
        for index in 0..<3 {
            await capture(window, "\(name)2-hold\(index == 0 ? "" : "-\(index)")", into: folder)
            await pause(0.35)
        }
        model.handle(.keyDown)
        await pause(0.5)
        await capture(window, "\(name)2-held", into: folder)
        await pause(1.5)   // moves on by itself
        for index in 0..<3 {
            await capture(window, "\(name)3-volume-ghost\(index == 0 ? "" : "-\(index)")", into: folder)
            await pause(0.5)
        }
        guide.feel([.init(id: 1, x: 0.93, y: 0.3)])
        model.handle(.began(.right))
        for step in 1...20 {
            model.handle(.moved(.right, 0.014))
            guide.feel([.init(id: 1, x: 0.93, y: 0.3 + Double(step) * 0.012)])
            await pause(0.016)
        }
        await capture(window, "\(name)3-volume", into: folder)
        guide.feel([])
        model.handle(.ended(.right))
        await pause(0.4)
        await capture(window, "\(name)3-volume-done", into: folder)
        await pause(1.5)
        model.handle(.began(.left))
        for _ in 1...20 { model.handle(.moved(.left, -0.02)); await pause(0.016) }
        await pause(0.4)
        await capture(window, "\(name)4-brightness", into: folder)
        model.handle(.ended(.left))
        await pause(2)
        await capture(window, "\(name)5-buttons", into: folder)
        guide.go(to: .ready)
        await pause(1)
        await capture(window, "\(name)6-ready", into: folder)
        window.orderOut(nil)

        model.listener = nil
        model.hidesHud = false
        let desk = stage(Desk(model: model), CGSize(width: 520, height: 300))
        model.handle(.keyDown)
        await pause(1.2)
        await capture(desk, "\(name)hud-map", into: folder)
        model.handle(.began(.right))
        await pause(0.7)
        await capture(desk, "\(name)hud-volume", into: folder)
        model.handle(.moved(.right, -1))
        await pause(0.7)
        await capture(desk, "\(name)hud-volume-0", into: folder)
        model.handle(.moved(.right, 1))
        await pause(0.7)
        await capture(desk, "\(name)hud-volume-100", into: folder)
        model.handle(.ended(.right))
        for (label, delta) in [("low", -1.0), ("mid", 0.5), ("high", 0.5)] {
            model.handle(.began(.left))
            model.handle(.moved(.left, delta))
            await pause(0.7)
            await capture(desk, "\(name)hud-brightness-\(label)", into: folder)
        }
        model.handle(.ended(.left))
        desk.orderOut(nil)

        let settings = stage(SettingsView(model: model), CGSize(width: 460, height: 800))
        await pause(0.6)
        await capture(settings, "\(name)settings", into: folder)
        settings.orderOut(nil)
        UserDefaults.standard.setVolatileDomain([Preferences.actions: "copy,paste,undo,play"], forName: UserDefaults.argumentDomain)
        model.applyPreferences()
        let picked = stage(SettingsView(model: model), CGSize(width: 460, height: 860))
        // The real window sizes itself: once with room to spare, once on a low screen.
        for (label, tallest) in [("tall", 2000.0), ("low", 560.0)] {
            let host = NSHostingController(rootView: SettingsView(model: model, tallest: tallest))
            host.sizingOptions = .preferredContentSize
            let real = NSWindow(contentViewController: host)
            real.styleMask = .borderless
            real.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
            real.isReleasedWhenClosed = false
            kept.append(real)
            real.orderFrontRegardless()
            await pause(0.8)
            print("settings \(label): \(real.frame.size)")
            await capture(real, "\(name)window-\(label)", into: folder)
            real.orderOut(nil)
        }
        let guide2 = stage(AccessGuideView {}.padding(20), CGSize(width: 412, height: 520))
        await pause(0.8)
        await capture(picked, "\(name)settings-copy", into: folder)
        await capture(guide2, "\(name)guide", into: folder)
        NSApp.terminate(nil)
    }

    // The pictures and the little film for the website and the README: Selkie's own drawings, on its own sky.
    @Observable final class Hand { var finger: PadMachine.Touch?; var held = false }

    private struct FilmSet: View {
        let model: SelkieModel
        let hand: Hand
        var body: some View {
            ZStack {
                Backdrop(volume: model.volume, brightness: model.brightness, stir: model.stir)
                TrackpadView(
                    volume: model.volume, brightness: model.brightness, actions: model.actions,
                    active: model.active, pressed: model.pressed, fingers: hand.finger.map { [$0] } ?? [], stir: model.stir
                )
                .animation(Motion.follow, value: model.volume)
                .animation(Motion.follow, value: model.brightness)
                .animation(Motion.follow, value: hand.finger)
                .frame(width: 420)
                .offset(y: -44)
                KeyCap(key: model.key, isHeld: hand.held, isAsking: false)
                    .animation(Motion.press, value: hand.held)
                    .offset(x: 276, y: 58)
                HudView(model: model)
            }
            .frame(width: 800, height: 500)
        }
    }

    private static func film(_ model: SelkieModel, into folder: URL) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let dark = UserDefaults.standard.bool(forKey: "SelkieDark")
        NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let hand = Hand()
        let window = stage(FilmSet(model: model, hand: hand), CGSize(width: 800, height: 500))
        await pause(0.6)
        var isRolling = true
        let start = Date()
        let camera = Task.detached {
            // Kept in memory while filming: writing files would make it stutter.
            guard let content = try? await SCShareableContent.currentProcess,
                  let target = await content.windows.first(where: { $0.windowID == CGWindowID(window.windowNumber) }) else { return }
            let config = SCStreamConfiguration()
            config.width = 1280
            config.height = 800
            config.showsCursor = false
            config.ignoreShadowsSingleWindow = true
            config.colorSpaceName = CGColorSpace.sRGB
            let filter = SCContentFilter(desktopIndependentWindow: target)
            var frames: [(Double, CGImage)] = []
            while await isRolling {
                let time = Date().timeIntervalSince(start)
                if let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) { frames.append((time, image)) }
            }
            for (number, frame) in frames.enumerated() {
                try? NSBitmapImageRep(cgImage: frame.1).representation(using: .png, properties: [:])?
                    .write(to: folder.appendingPathComponent(String(format: "f%04d.png", number)))
            }
            try? frames.map { String(format: "%.4f", $0.0) }.joined(separator: "\n").write(to: folder.appendingPathComponent("times.txt"), atomically: true, encoding: .utf8)
        }
        func slide(_ side: PadMachine.Side, from: Double, to: Double, seconds: Double) async {
            let x = side == .right ? 0.926 : 0.074, steps = Int(seconds * 60)
            hand.finger = .init(id: 1, x: x, y: from)
            model.handle(.began(side))
            await pause(0.25)
            var last = from
            for step in 1...steps {
                let t = Double(step) / Double(steps), y = from + (to - from) * t * t * (3 - 2 * t)
                hand.finger = .init(id: 1, x: x, y: y)
                model.handle(.moved(side, (y - last) / 0.72))
                last = y
                await pause(1 / 60)
            }
            await pause(0.45)
            hand.finger = nil
            model.handle(.ended(side))
        }
        await pause(0.5)
        hand.held = true
        model.handle(.keyDown)
        await pause(0.35)
        await slide(.right, from: 0.62, to: 0.24, seconds: 0.8)
        await pause(0.15)
        await slide(.right, from: 0.24, to: 0.62, seconds: 0.9)
        await pause(0.2)
        await slide(.left, from: 0.66, to: 0.2, seconds: 1)
        await pause(0.15)
        await slide(.left, from: 0.2, to: 0.66, seconds: 1)
        await pause(0.2)
        hand.finger = .init(id: 2, x: 0.125, y: 0.9)
        model.handle(.pressed(0))
        await pause(0.22)
        hand.finger = nil
        model.handle(.tapped(0))
        model.demoDone(.play)
        await pause(0.9)
        hand.held = false
        model.handle(.keyUp)
        await pause(1.1)
        isRolling = false
        await camera.value

        // Stills, in the same light.
        hand.held = true
        model.handle(.keyDown)
        hand.finger = .init(id: 3, x: 0.926, y: 0.6)
        model.handle(.began(.right))
        model.handle(.moved(.right, 0.1))
        await pause(0.7)
        await capture(window, "still-volume", into: folder)
        model.handle(.ended(.right))
        hand.finger = .init(id: 4, x: 0.074, y: 0.42)
        model.handle(.began(.left))
        model.handle(.moved(.left, -0.35))
        await pause(0.7)
        await capture(window, "still-brightness", into: folder)
        NSApp.terminate(nil)
    }

    private struct Desk: View {
        let model: SelkieModel
        var body: some View {
            HudView(model: model)
                .background(LinearGradient(colors: [Color(hex: 0x7FA3C9), Color(hex: 0xD9B79C)], startPoint: .top, endPoint: .bottom))
        }
    }

    private final class DemoWindow: NSWindow {
        override var isKeyWindow: Bool { true }
        override var isMainWindow: Bool { true }
    }

    /// Behind the desktop icons, so nothing flashes on screen.
    private static func stage(_ view: some View, _ size: CGSize) -> NSWindow {
        let window = DemoWindow(contentRect: CGRect(origin: CGPoint(x: 60, y: 60), size: size), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        window.contentView = host
        window.orderFrontRegardless()
        kept.append(window)
        return window
    }

    private static func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    private static func capture(_ window: NSWindow, _ name: String, into folder: URL) async {
        do {
            let content = try await SCShareableContent.currentProcess
            guard let target = content.windows.first(where: { $0.windowID == CGWindowID(window.windowNumber) }) else { return print("no window for \(name)") }
            let config = SCStreamConfiguration()
            config.width = Int(window.frame.width * 2)
            config.height = Int(window.frame.height * 2)
            config.showsCursor = false
            config.ignoreShadowsSingleWindow = true
            config.colorSpaceName = CGColorSpace.sRGB
            let image = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: target), configuration: config)
            try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("\(name).png"))
        } catch { print("\(name): \(error)") }
    }
}
#endif
