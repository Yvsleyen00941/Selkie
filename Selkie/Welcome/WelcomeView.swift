import SwiftUI

struct WelcomeView: View {
    let model: SelkieModel
    let guide: WelcomeGuide
    @Environment(\.colorScheme) private var scheme

    private var isHello: Bool { guide.step == .hello }
    private var isReady: Bool { guide.step == .ready }

    var body: some View {
        ZStack {
            Backdrop(volume: isHello ? guide.introLevel : model.volume, brightness: isHello ? guide.introLevel : model.brightness, stir: model.stir)

            pad
                .offset(y: isHello || isReady ? -84 : 78)

            if isHello { hello.offset(y: 118).transition(.opacity.combined(with: .offset(y: 14))) }
            if isReady { ready.offset(y: 128).transition(.opacity.combined(with: .offset(y: 14))) }
            if !isHello, !isReady {
                instruction
                    .id(guide.step)
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(y: 16)).combined(with: .blur(8)),
                        removal: .opacity.combined(with: .offset(y: -10)).combined(with: .blur(6))
                    ))
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, 62)
                KeyCap(key: model.key, isHeld: guide.isHeld, isAsking: guide.step == .hold && !guide.isHeld)
                    .transition(.opacity.combined(with: .offset(y: 18)))
                    .offset(x: model.key.isOnTheLeft ? -152 : 152, y: -82)
            }

            footer
        }
        .frame(width: WelcomeWindow.size.width, height: WelcomeWindow.size.height)
        .ignoresSafeArea()
        .foregroundStyle(scheme == .dark ? Color(white: 0.96) : Palette.ink)
    }

    // MARK: The trackpad

    private var pad: some View {
        let wanted: Control? = guide.step == .volume ? .volume : guide.step == .brightness ? .brightness : nil
        return TrackpadView(
            volume: isHello ? guide.introLevel : model.volume,
            brightness: isHello ? guide.introLevel : model.brightness,
            isSwapped: model.isSwapped, actions: model.actions,
            water: presence(.volume), light: presence(.brightness),
            buttons: isHello || isReady || guide.step == .buttons ? 1 : 0,
            active: model.active ?? wanted, pressed: model.pressed, fingers: guide.fingers, stir: model.stir
        )
        .overlay {
            if let wanted, !guide.hasTouched {
                GhostFinger(isRight: (wanted == .volume) != model.isSwapped).transition(.opacity)
            }
        }
        .overlay {
            // Light passes over it once, at the end of the opening.
            GeometryReader { proxy in
                LinearGradient(
                    stops: [.init(color: .white.opacity(0), location: 0.35), .init(color: .white.opacity(0.6), location: 0.5), .init(color: .white.opacity(0), location: 0.65)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
                .frame(width: proxy.size.width * 1.4)
                .offset(x: guide.sweep * proxy.size.width * 1.5 - proxy.size.width * 0.2)
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .opacity(isHello ? 1 : 0)
            .allowsHitTesting(false)
        }
        .frame(width: 380)
        .scaleEffect(isHello || isReady ? 0.84 : 1)
        .animation(Motion.follow, value: model.volume)
        .animation(Motion.follow, value: model.brightness)
        .animation(Motion.smooth, value: model.stir)
        .opacity(guide.hasLanded ? 1 : 0)
        .scaleEffect(guide.hasLanded ? 1 : 1.12)
        .offset(y: guide.hasLanded ? 0 : -46)
    }

    /// Only what a step is about stands out.
    private func presence(_ control: Control) -> Double {
        switch guide.step {
        case .hold: guide.isHeld ? 1 : 0.3
        case .volume: control == .volume ? 1 : 0.3
        case .brightness: control == .brightness ? 1 : 0.3
        case .buttons: 0.45
        case .hello, .ready: 1
        }
    }

    // MARK: Words

    private var hello: some View {
        VStack(spacing: 10) {
            Text("Selkie")
                .font(.system(size: 52, weight: .bold))
                .tracking(-2)
                .opacity(guide.showsName ? 1 : 0)
                .blur(radius: guide.showsName ? 0 : 10)
                .offset(y: guide.showsName ? 0 : 12)
            Text("Your trackpad has a tide.")
                .font(.system(size: 16, weight: .medium))
                .opacity(guide.showsTagline ? 0.62 : 0)
                .offset(y: guide.showsTagline ? 0 : 8)
        }
    }

    private var ready: some View {
        VStack(spacing: 10) {
            Text("That’s all of it")
                .font(.system(size: 34, weight: .bold))
                .tracking(-1.2)
            Text("Hold \(model.key.short) and slide. Let go, and it’s your normal trackpad.\nSelkie waits in the menu bar.")
                .font(.system(size: 15, weight: .medium))
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .opacity(0.62)
            LoginToggle(title: "Open at login")
                .toggleStyle(.switch)
                .controlSize(.small)
                .font(.system(size: 13, weight: .medium))
                .padding(.top, 8)
        }
    }

    private var instruction: some View {
        VStack(spacing: 9) {
            HStack(spacing: 10) {
                Text(title)
                    .font(.system(size: 34, weight: .bold))
                    .tracking(-1.2)
                if guide.isDone {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(Palette.water)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
            Text(detail)
                .font(.system(size: 15, weight: .medium))
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .opacity(0.62)
                .contentTransition(.opacity)
        }
        .frame(width: 560)
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        switch guide.step {
        case .hold: "Hold \(model.key.short)"
        case .volume: "Bring in the tide"
        case .brightness: "Raise the sun"
        case .buttons: "Four more, up top"
        case .hello, .ready: ""
        }
    }

    private var detail: String {
        if !model.hasTrackpad { return "Selkie can’t find a trackpad. Connect a Magic Trackpad, or have a look around first." }
        switch guide.step {
        case .hold: return "The edges only wake up while you hold it."
        case .volume: return "Keep holding, and slide up the \(model.isSwapped ? "left" : "right") edge. That’s your volume."
        case .brightness: return "Same on the \(model.isSwapped ? "right" : "left") edge. That’s your screen’s brightness."
        case .buttons:
            return "Keep holding, and tap one. Nothing happens yet, it’s just practice.\nYou can swap them later in Settings."
        case .hello, .ready: return ""
        }
    }

    // MARK: Buttons

    private var footer: some View {
        ZStack {
            if !isHello {
                HStack(spacing: 7) {
                    ForEach(WelcomeGuide.Step.allCases.dropFirst(), id: \.self) { step in
                        Capsule()
                            .fill(.primary.opacity(step == guide.step ? 0.7 : 0.18))
                            .frame(width: step == guide.step ? 18 : 6, height: 6)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
                .transition(.opacity)
            }
            HStack(spacing: 16) {
                if isHello {
                    Button("Show me") { guide.advance() }
                        .buttonStyle(IceButton())
                        .keyboardShortcut(.defaultAction)
                        .opacity(guide.showsStart ? 1 : 0)
                        .offset(y: guide.showsStart ? 0 : 10)
                } else if isReady {
                    Button("Start") { guide.advance() }.buttonStyle(IceButton()).keyboardShortcut(.defaultAction)
                } else if guide.step == .buttons {
                    Button("Continue") { guide.advance() }.buttonStyle(IceButton()).keyboardShortcut(.defaultAction)
                } else {
                    Button("Skip") { guide.advance() }.buttonStyle(QuietButton())
                }
            }
            .frame(maxWidth: .infinity, alignment: isHello ? .center : .trailing)
        }
        .padding(.horizontal, 34)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, 30)
    }
}

// MARK: Pieces

/// Rime's pastel ice, with the tide at its foot and the sun at its side, both following the real levels.
struct Backdrop: View {
    let volume: Double
    let brightness: Double
    let stir: Double
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        GeometryReader { proxy in
            ZStack(alignment: .bottom) {
                LinearGradient(
                    colors: dark ? [Color(hex: 0x1A2036), Color(hex: 0x252A44), Color(hex: 0x3A3248)] : [Color(hex: 0xDEE7FA), Color(hex: 0xEDEAF4), Color(hex: 0xF9E4D8)],
                    startPoint: .topTrailing, endPoint: .bottomLeading
                )
                RadialGradient(
                    colors: [(dark ? Palette.peachDeep : Color(hex: 0xFFDDBF)).opacity(dark ? 0.34 : 0.95), .clear],
                    center: UnitPoint(x: 0.08, y: 0.95 - brightness * 0.75), startRadius: 0, endRadius: 380
                )
                .opacity(0.35 + brightness * 0.65)
                WaterFill(level: volume * 0.3, stir: stir, frameRate: 24)
                    .opacity(dark ? 0.34 : 0.3)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                Grain().opacity(dark ? 0.5 : 0.8)
            }
        }
        .animation(Motion.settle, value: brightness)
        .animation(Motion.settle, value: volume)
        .animation(Motion.smooth, value: stir)
        .accessibilityHidden(true)
    }
}

struct KeyCap: View {
    let key: HoldKey
    let isHeld: Bool
    let isAsking: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(key.symbol).font(.system(size: 15, weight: .medium)).frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            Text(key.word).font(.system(size: 11, weight: .medium)).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(width: 76, height: 54)
        .foregroundStyle(isHeld ? Palette.ink : (scheme == .dark ? Color(white: 0.95) : Palette.ink))
        .background {
            let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
            shape.fill(isHeld ? AnyShapeStyle(Palette.peach) : AnyShapeStyle(scheme == .dark ? Color(hex: 0x3A3F50) : .white))
                .shadow(color: isHeld ? Palette.peachDeep.opacity(0.75) : .black.opacity(0.14), radius: isHeld ? 12 : 4, y: isHeld ? 0 : 3)
            shape.strokeBorder(isHeld ? Palette.peachDeep : .white.opacity(scheme == .dark ? 0.16 : 0.9), lineWidth: 1)
        }
        .background {
            // Rings that go out from the key until you hold it.
            if isAsking, !reduceMotion {
                TimelineView(.animation) { timeline in
                    let turn = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.8) / 1.8
                    let out = 1 - (1 - turn) * (1 - turn)
                    RoundedRectangle(cornerRadius: 11 + 7 * out, style: .continuous)
                        .stroke(Palette.peachDeep, lineWidth: 2)
                        .padding(-13 * out)
                        .opacity(0.8 * (1 - turn))
                }
                .transition(.opacity)
            }
        }
        .scaleEffect(isHeld ? 0.94 : 1)
        .offset(y: isHeld ? 2 : 0)
        .accessibilityHidden(true)
    }
}

/// Shows the movement until your own finger takes over.
private struct GhostFinger: View {
    let isRight: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            GeometryReader { proxy in
                // Down, touch, slide up, lift: a 2.4 second loop.
                let turn = reduceMotion ? 0.5 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.4) / 2.4
                let slide = min(1, max(0, (turn - 0.18) / 0.5))
                let eased = slide * slide * (3 - 2 * slide)
                let shown = min(1, turn / 0.14) * min(1, max(0, (0.86 - turn) / 0.14))
                FingerDot(diameter: 34)
                    .scaleEffect(1.25 - 0.25 * min(1, turn / 0.14))
                    .opacity(shown * 0.95)
                    .position(x: proxy.size.width * (isRight ? 0.926 : 0.074), y: proxy.size.height * (0.8 - 0.56 * eased))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct IceButton: ButtonStyle {
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(scheme == .dark ? Palette.ink : .white)
            .padding(.horizontal, 24)
            .frame(height: 40)
            .background(Capsule().fill(scheme == .dark ? Color(white: 0.96) : Palette.ink))
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}

private struct QuietButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .medium))
            .opacity(configuration.isPressed ? 0.4 : 0.62)
            .padding(.horizontal, 6)
            .frame(height: 40)
            .contentShape(Rectangle())
    }
}

private struct Blur: ViewModifier {
    let radius: CGFloat
    func body(content: Content) -> some View { content.blur(radius: radius) }
}

private extension AnyTransition {
    static func blur(_ radius: CGFloat) -> AnyTransition { .modifier(active: Blur(radius: radius), identity: Blur(radius: 0)) }
}
