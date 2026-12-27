#if DEBUG
import AppKit

/// Debug builds only. `-SelkieSelfTest YES` sends pretend fingers through the whole app, the way the trackpad
/// would, and checks the Mac's real volume and brightness. Both go back to where they were.
@MainActor
enum SelfTest {
    private static var failures = 0
    private static var panel: HudPanel?

    static func runIfAsked(_ model: SelkieModel) -> Bool {
        guard UserDefaults.standard.bool(forKey: "SelkieSelfTest") else { return false }
        Task { await run(model) }
        return true
    }

    /// Finds and presses menu items the way copy, paste and undo do, but in our own app: no permission involved.
    private static func checkMenus() async {
        final class Target: NSObject, NSMenuItemValidation {
            var pressed: [String] = []
            @objc func press(_ item: NSMenuItem) { pressed.append(item.title) }
            func validateMenuItem(_ item: NSMenuItem) -> Bool { item.title != "Paste" }
        }
        let target = Target(), old = NSApp.mainMenu
        let bar = NSMenu(), edit = NSMenu(title: "Edit")
        bar.addItem(withTitle: "App", action: nil, keyEquivalent: "").submenu = NSMenu(title: "App")
        bar.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        for (title, key, shift) in [("Redo", "z", true), ("Undo", "z", false), ("Copy", "c", false), ("Paste", "v", false)] {
            let item = edit.addItem(withTitle: title, action: #selector(Target.press(_:)), keyEquivalent: key)
            item.keyEquivalentModifierMask = shift ? [.command, .shift] : .command
            item.target = target
        }
        NSApp.mainMenu = bar
        await pause(0.2)
        var outcomes: [String: OtherApps.Outcome] = [:]
        for letter in ["Z", "C", "V", "J"] {
            // On the main thread: an app can't read its own menus from any other. Other apps' menus don't mind.
            outcomes[letter] = OtherApps.chooseNow(letter, in: getpid())
        }
        await pause(0.2)
        NSApp.mainMenu = old
        check("menus: undo and copy, not redo", target.pressed == ["Undo", "Copy"], "pressed \(target.pressed)")
        check("menus: right answer each time", outcomes == ["Z": .done, "C": .done, "V": .unavailable, "J": .notFound], "\(outcomes)")
    }

    /// Really taps Windows and Screenshot, looks whether macOS shows them, and puts the screen back.
    private static func checkScreens(_ engine: PadEngine, _ model: SelkieModel) async {
        UserDefaults.standard.setVolatileDomain([Preferences.actions: "play,next,windows,screenshot"], forName: UserDefaults.argumentDomain)
        model.applyPreferences()
        func windows() -> Set<String> {
            let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
            return Set(list.map { "\($0[kCGWindowOwnerName as String] ?? "?") \($0[kCGWindowLayer as String] ?? 0)" })
        }
        func isShowingWindows() -> Bool { windows().contains("WindowManager 14") }
        var opened = 0.0
        func tap(_ index: Int) async {
            engine.pretendHeld = true
            engine.look()
            await pause(0.1)
            let spot = PadMachine.Touch(id: 40 + index, x: (Double(index) + 0.5) / 4, y: 0.95)
            engine.receive(device: 1, fingers: [spot], size: (12480, 7680))
            await pause(0.08)
            engine.receive(device: 1, fingers: [], size: (12480, 7680))
            let start = Date()
            opened = 0
            while Date().timeIntervalSince(start) < 1.8 {
                if opened == 0, isShowingWindows() { opened = Date().timeIntervalSince(start) }
                await pause(0.05)
            }
            let click = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseDown)
            if click < Date().timeIntervalSince(start) { print("     note: someone clicked during this test, which can close Mission Control") }
        }
        await tap(2)
        check("windows: waits for the click of the tap", opened > PointerGuard.clickTime, String(format: "%.2f s", opened))
        check("windows: opens, with the key still down", isShowingWindows())
        await tap(2)
        check("windows: tapping again closes it", !isShowingWindows())
        let before = windows()
        await tap(3)
        let new = windows().subtracting(before)
        check("screenshot: its bar appears", new.contains { $0.localizedCaseInsensitiveContains("screen") }, "\(new)")
        for app in NSWorkspace.shared.runningApplications where app.bundleIdentifier == "com.apple.screencaptureui" { app.terminate() }
        engine.pretendHeld = false
        engine.look()
        await pause(1)
    }

    private static func check(_ name: String, _ passed: Bool, _ detail: String = "") {
        if !passed { failures += 1 }
        print("\(passed ? "ok  " : "FAIL") \(name) \(detail)")
    }

    private static func run(_ model: SelkieModel) async {
        setvbuf(stdout, nil, _IONBF, 0)
        let engine = model.engine
        let hud = HudPanel(model: model)
        panel = hud
        model.onHudChange = { hud.update($0) }
        engine.ignoresRealFingers = true
        model.begin()
        await pause(0.3)
        if UserDefaults.standard.bool(forKey: "SelkieScreensOnly") {
            await checkScreens(engine, model)
            model.finish()
            print(failures == 0 ? "ALL GOOD" : "\(failures) FAILED")
            return NSApp.terminate(nil)
        }
        check("trackpad found", model.hasTrackpad)
        check("trackpad can tick", !engine.multitouch.hapticIDs.isEmpty)

        let display = Brightness.display()
        let restoreVolume = Volume.snapshot()
        let oldVolume = Volume.read(), oldLight = display.flatMap(Brightness.read)
        print("     before: volume \(oldVolume ?? -1), brightness \(oldLight ?? -1)")

        await checkMenus()

        // Without the key, an edge is just an edge.
        engine.pretendHeld = false
        await slide(engine, x: 0.97, from: 0.3, to: 0.6)
        check("no key, no change", Volume.read() == oldVolume && model.hud == .hidden)

        engine.pretendHeld = true
        engine.look()
        let asked = Date()
        while !(model.hud == .map && hud.isVisible), Date().timeIntervalSince(asked) < 2 { await pause(0.02) }
        let wait = Date().timeIntervalSince(asked)
        check("map appears after a moment", model.hud == .map && hud.isVisible, String(format: "%.2f s", wait))

        if let oldVolume {
            let down = oldVolume > 0.5
            await slide(engine, x: 0.97, from: down ? 0.6 : 0.3, to: down ? 0.3 : 0.6)
            await pause(0.1)
            let now = Volume.read() ?? -1
            check("volume follows the right edge", abs(now - model.volume) < 0.04 && abs(now - oldVolume) > 0.2, "\(oldVolume) to \(now), shown \(model.volume)")
            restoreVolume()
            await pause(0.1)
            check("volume restored", abs((Volume.read() ?? -1) - oldVolume) < 0.02)
        }
        if let display, let oldLight {
            let down = oldLight > 0.5
            await slide(engine, x: 0.03, from: down ? 0.6 : 0.3, to: down ? 0.45 : 0.45)
            await pause(0.15)
            let now = Brightness.read(display) ?? -1
            check("brightness follows the left edge", abs(now - model.brightness) < 0.04 && abs(now - oldLight) > 0.08, "\(oldLight) to \(now), shown \(model.brightness)")
            Brightness.write(oldLight, to: display)
            await pause(0.15)
            check("brightness restored", abs((Brightness.read(display) ?? -1) - oldLight) < 0.03)
        }

        // Key up in the middle of a slide.
        send(engine, [.init(id: 5, x: 0.97, y: 0.5)])
        await pause(0.05)
        check("pointer held, clicks caught", engine.isClaiming && model.pointer.isHolding && model.pointer.isShielding)
        engine.pretendHeld = false
        await pause(0.15)
        check("letting go gives it back", !engine.isClaiming && model.active == nil && !model.pointer.isHolding)
        await pause(0.35)
        check("clicks go through again", !model.pointer.isShielding)
        send(engine, [])
        await pause(1.6)
        check("bar goes away", model.hud == .hidden && !hud.isVisible)

        // Many quick starts and stops, from another thread, as the trackpad does.
        let handle = engine
        await Task.detached {
            for round in 0..<400 {
                handle.pretendHeld = round % 3 != 0
                for step in 0..<5 {
                    handle.receive(device: 1, fingers: [.init(id: round, x: 0.5, y: 0.2 + Double(step) * 0.01)], size: (12480, 7680))
                }
                handle.receive(device: 1, fingers: [], size: (12480, 7680))
            }
            handle.pretendHeld = false
        }.value
        engine.look()
        await pause(1.4)
        check("calm after a storm", model.hud == .hidden && model.active == nil && !engine.isClaiming)

        weak var closed: WelcomeWindow?
        autoreleasepool {
            let welcome = WelcomeWindow(model: model)
            closed = welcome
            welcome.windowDidBecomeKey(Notification(name: NSWindow.didBecomeKeyNotification))
            let practises = model.isRehearsing && model.hidesHud
            welcome.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification))
            check("welcome: practice in front, for real behind", practises && !model.isRehearsing && !model.hidesHud)
            welcome.contentView = nil
        }
        await pause(0.5)
        check("welcome: gone from memory once closed", closed == nil)

        await checkScreens(engine, model)

        restoreVolume()
        if let display, let oldLight { Brightness.write(oldLight, to: display) }

        var before = rusage(), after = rusage()
        engine.ignoresRealFingers = false
        let framesBefore = engine.multitouch.frames
        getrusage(RUSAGE_SELF, &before)
        await pause(5)
        getrusage(RUSAGE_SELF, &after)
        func seconds(_ use: rusage) -> Double {
            Double(use.ru_utime.tv_sec + use.ru_stime.tv_sec) + Double(use.ru_utime.tv_usec + use.ru_stime.tv_usec) / 1e6
        }
        let load = (seconds(after) - seconds(before)) / 5 * 100
        check("idle costs nothing", load < 1, String(format: "%.2f%% CPU, %d frames from real fingers", load, engine.multitouch.frames - framesBefore))

        model.finish()
        print("     real fingers during the test: \(engine.realFrames) frames, ignored")
        print(failures == 0 ? "ALL GOOD" : "\(failures) FAILED")
        NSApp.terminate(nil)
    }

    private static func send(_ engine: PadEngine, _ fingers: [PadMachine.Touch]) {
        engine.receive(device: 1, fingers: fingers, size: (12480, 7680))
    }

    private static func slide(_ engine: PadEngine, x: Double, from: Double, to: Double) async {
        for step in 0...40 {
            send(engine, [.init(id: 3, x: x, y: from + (to - from) * Double(step) / 40)])
            await pause(0.008)
        }
        send(engine, [])
        await pause(0.05)
    }

    private static func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
}
#endif
