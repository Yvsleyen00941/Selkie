import SwiftUI

/// The trackpad as Selkie sees it: light on one edge, water on the other, four buttons along the top.
/// The same drawing is the map on screen, the welcome window and the icon.
struct TrackpadView: View {
    var volume: Double
    var brightness: Double
    var isSwapped = false
    var actions = PadAction.standard
    /// How present each part is, 0…1.
    var water: Double = 1
    var light: Double = 1
    var buttons: Double = 1
    var active: Control?
    var pressed: Int?
    var fingers: [PadMachine.Touch] = []
    var stir: Double = 0

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let gap = size.width * 0.016
            let strip = size.width * 0.115
            let top = size.height * 0.185
            let corner = size.width * 0.055
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(surface)
                    .shadow(color: .black.opacity(scheme == .dark ? 0.35 : 0.10), radius: size.width * 0.035, y: size.width * 0.018)
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(.white.opacity(scheme == .dark ? 0.16 : 0.9), lineWidth: 1)

                HStack(spacing: gap) {
                    ForEach(Array(actions.enumerated()), id: \.offset) { index, action in
                        PadButton(action: action, isPressed: pressed == index, unit: size.width, radius: corner - gap)
                    }
                }
                .frame(width: size.width - gap * 2, height: top - gap)
                .offset(x: gap, y: gap)
                .opacity(buttons)
                .offset(y: (1 - buttons) * -6)

                let stripTop = gap + (top) * buttons
                edge(isSwapped ? .volume : .brightness, radius: corner - gap)
                    .frame(width: strip, height: size.height - stripTop - gap)
                    .offset(x: gap, y: stripTop)
                edge(isSwapped ? .brightness : .volume, radius: corner - gap)
                    .frame(width: strip, height: size.height - stripTop - gap)
                    .offset(x: size.width - strip - gap, y: stripTop)

                ForEach(fingers, id: \.id) { finger in
                    FingerDot(diameter: size.width * 0.085)
                        .position(x: finger.x * size.width, y: (1 - finger.y) * size.height)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
        }
        .aspectRatio(1.62, contentMode: .fit)
        .animation(Motion.press, value: pressed)
        .animation(Motion.settle, value: active)
        .accessibilityHidden(true)
    }

    private var surface: LinearGradient {
        scheme == .dark
            ? LinearGradient(colors: [Color(hex: 0x3A3F50), Color(hex: 0x2B2F3E)], startPoint: .top, endPoint: .bottom)
            : LinearGradient(colors: [.white, Color(hex: 0xF3F5FA)], startPoint: .top, endPoint: .bottom)
    }

    @ViewBuilder private func edge(_ control: Control, radius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let presence = control == .volume ? water : light
        ZStack {
            shape.fill(.primary.opacity(0.055))
            Group {
                if control == .volume {
                    WaterFill(level: volume, stir: active == .volume ? stir : 0)
                } else {
                    SkyFill(level: brightness)
                }
            }
            .clipShape(shape)
            shape.strokeBorder(.white.opacity(scheme == .dark ? 0.14 : 0.5), lineWidth: 0.75)
        }
        .shadow(color: (control == .volume ? Palette.water : Palette.peachDeep).opacity(active == control ? 0.55 : 0), radius: 10)
        .opacity(presence)
    }
}

enum Control: Equatable { case volume, brightness }

private struct PadButton: View {
    let action: PadAction
    let isPressed: Bool
    let unit: CGFloat
    let radius: CGFloat

    var body: some View {
        VStack(spacing: unit * 0.008) {
            Image(systemName: action.symbol)
                .font(.system(size: unit * 0.036, weight: .medium))
                .contentTransition(.symbolEffect(.replace))
                .frame(height: unit * 0.042)
            if unit > 300 {
                Text(action.title)
                    .font(.system(size: unit * 0.025, weight: .medium))
            }
        }
        .foregroundStyle(.primary.opacity(isPressed ? 1 : 0.62))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(isPressed ? AnyShapeStyle(Palette.peach) : AnyShapeStyle(.primary.opacity(0.055)))
        }
        .scaleEffect(isPressed ? 0.95 : 1)
    }
}

/// Where a finger really is on the glass.
struct FingerDot: View {
    let diameter: CGFloat

    var body: some View {
        Circle()
            .fill(.white.opacity(0.55))
            .overlay { Circle().strokeBorder(.white, lineWidth: 1.5) }
            .overlay { Circle().strokeBorder(Palette.ink.opacity(0.18), lineWidth: 0.5) }
            .shadow(color: Palette.ink.opacity(0.28), radius: 5, y: 2)
            .frame(width: diameter, height: diameter)
    }
}

/// The mark for the menu bar: a trackpad with one edge filled.
enum SelkieMark {
    static func templateImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 19, height: 14), flipped: false) { rect in
            NSColor.black.set()
            let pad = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: 3.4, yRadius: 3.4)
            pad.lineWidth = 1.4
            pad.stroke()
            NSBezierPath(roundedRect: NSRect(x: 3.4, y: 3.4, width: 2.2, height: 3.4), xRadius: 1.1, yRadius: 1.1).fill()
            NSBezierPath(roundedRect: NSRect(x: rect.maxX - 5.6, y: 3.4, width: 2.2, height: 7.2), xRadius: 1.1, yRadius: 1.1).fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}
