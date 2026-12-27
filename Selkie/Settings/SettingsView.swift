import ServiceManagement
import SwiftUI

struct SettingsView: View {
    let model: SelkieModel
    @AppStorage(Preferences.holdKey) private var key: HoldKey = .rightCommand
    @AppStorage(Preferences.isSwapped) private var isSwapped = false
    @AppStorage(Preferences.topButtons) private var topButtons = true
    @AppStorage(Preferences.actions) private var actions = ""
    @AppStorage(Preferences.haptics) private var haptics = true
    @AppStorage(Preferences.showsMap) private var showsMap = true

    /// The most the window may take; on a low screen the rest scrolls.
    var tallest: CGFloat = (NSScreen.main?.visibleFrame.height ?? 900) - 48
    @State private var height: CGFloat = 700

    var body: some View {
        ScrollView {
            form.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: 460, height: min(height, tallest))
    }

    private var form: some View {
        Form {
            Section {
                TrackpadView(
                    volume: model.volume, brightness: model.brightness, isSwapped: isSwapped, actions: model.actions,
                    buttons: topButtons ? 1 : 0, active: model.active, pressed: model.pressed, stir: model.stir
                )
                .frame(width: 200)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .animation(Motion.settle, value: isSwapped)
                .animation(Motion.settle, value: topButtons)
                .animation(Motion.follow, value: model.volume)
                .animation(Motion.follow, value: model.brightness)
                Picker("Hold", selection: $key) {
                    ForEach(HoldKey.allCases) { Text($0.title).tag($0) }
                }
                Picker("Volume", selection: $isSwapped) {
                    Text("Right edge").tag(false)
                    Text("Left edge").tag(true)
                }
            }
            Section {
                Toggle("Buttons along the top", isOn: $topButtons)
                if topButtons {
                    Grid(horizontalSpacing: 18, verticalSpacing: 8) {
                        ForEach([0, 2], id: \.self) { first in
                            GridRow {
                                ActionPicker(slot: first, actions: $actions)
                                ActionPicker(slot: first + 1, actions: $actions)
                            }
                        }
                    }
                    if Preferences.parse(actions).contains(where: PadAction.asking.contains) { AskingNote() }
                }
            }
            Section {
                Toggle("Show the map while you hold the key", isOn: $showsMap)
                Toggle("Ticks under your finger", isOn: $haptics)
                LoginToggle(title: "Open at login")
            } footer: {
                Text("Selkie never looks at what you type and never goes online.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            CoffeeSection()
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// One of the four buttons.
private struct ActionPicker: View {
    let slot: Int
    @Binding var actions: String

    var body: some View {
        Picker("Button \(slot + 1)", selection: Binding(get: { Preferences.parse(actions)[slot] }, set: choose)) {
            Section("Ready to use") { ForEach(PadAction.free) { row($0) } }
            Section("Asks you per app") { ForEach(PadAction.asking) { row($0) } }
        }
        .labelsHidden()
        .frame(maxWidth: .infinity)
    }

    private func row(_ action: PadAction) -> some View { Label(action.title, systemImage: action.symbol).tag(action) }

    /// Picking one that's already there swaps the two.
    private func choose(_ action: PadAction) {
        var all = Preferences.parse(actions)
        if let other = all.firstIndex(of: action) { all[other] = all[slot] }
        all[slot] = action
        actions = all.map(\.rawValue).joined(separator: ",")
    }
}

/// Only there once you pick copy, paste or undo.
private struct AskingNote: View {
    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Text(OtherApps.asksPerApp
                ? "The first time you use Copy, Paste or Undo in an app, macOS asks if that’s all right. Only for that app, never your whole Mac."
                : "Copy, Paste and Undo work in other apps, so macOS asks for Accessibility the first time.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(OtherApps.asksPerApp ? "Choose Apps…" : "Open Settings…") { AccessGuide.shared.open() }
        }
    }
}

struct LoginToggle: View {
    let title: String
    @State private var isOn = SMAppService.mainApp.status == .enabled
    @State private var problem: String?

    var body: some View {
        Toggle(title, isOn: Binding(get: { isOn }, set: set))
            .help(problem ?? "")
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                isOn = SMAppService.mainApp.status == .enabled
            }
        if let problem {
            Text(problem).font(.callout).foregroundStyle(.secondary)
        }
    }

    private func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            problem = nil
        } catch {
            problem = "macOS didn’t allow it. Try System Settings › General › Login Items."
        }
        isOn = SMAppService.mainApp.status == .enabled
    }
}

/// A small, optional way to say thanks. The link goes through yorben.me so it can change without an update.
private struct CoffeeSection: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Section {
            HStack(spacing: 12) {
                Image(systemName: "cup.and.saucer.fill")
                    .font(.system(size: 17))
                    .foregroundStyle(.orange)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Selkie is free")
                    Text("Made by one person. If you like it, you can buy me a coffee.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button("Buy me a coffee") { openURL(URL(string: "https://yorben.me/coffee/")!) }
            }
        }
    }
}
