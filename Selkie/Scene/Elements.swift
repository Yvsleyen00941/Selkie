import SwiftUI

/// Sound as water. It rises from the bottom (on the trackpad) or rolls in from the left (in the bar).
struct WaterFill: View, Animatable {
    var level: Double
    var axis: Axis = .vertical
    /// Taller waves while a finger is moving it.
    var stir: Double = 0
    /// Slow, wide water doesn't need every frame.
    var frameRate: Double = 60
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var animatableData: AnimatablePair<Double, Double> {
        get { .init(level, stir) }
        set { level = newValue.first; stir = newValue.second }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / frameRate, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1000)
            Canvas { context, size in draw(context, size, time) }
        }
        .accessibilityHidden(true)
    }

    private func draw(_ context: GraphicsContext, _ size: CGSize, _ time: Double) {
        let level = min(1, max(0, level))
        guard level > 0.001 else { return }
        let across = axis == .vertical ? size.width : size.height
        // Flat when empty or full, so 0 is really empty and 100 really full.
        let calm = min(1, level * 9) * min(1, (1 - level) * 9)
        let height = min(across * 0.1, 5) * (0.55 + stir * 0.9) * calm

        let back = surface(size, level, height, time * 1.7 + 2.1, 1.25, lift: height * 0.9)
        context.fill(back, with: .color(Palette.water.opacity(0.42)))
        let front = surface(size, level, height, -time * 2.3, 1, lift: 0)
        let ends: (CGPoint, CGPoint) = axis == .vertical
            ? (CGPoint(x: 0, y: size.height * (1 - level)), CGPoint(x: 0, y: size.height))
            : (CGPoint(x: size.width * level, y: 0), .zero)
        context.fill(front, with: .linearGradient(
            Gradient(colors: [Color(hex: 0x8FB2F6), Palette.water, Palette.waterDeep]), startPoint: ends.0, endPoint: ends.1
        ))
        // A thin line of foam on the waterline.
        if calm > 0.05 {
            var foam = context
            foam.clip(to: front)
            foam.stroke(front, with: .color(Palette.foam.opacity(0.85 * calm)), lineWidth: 2)
        }
    }

    private func surface(_ size: CGSize, _ level: Double, _ height: Double, _ phase: Double, _ rate: Double, lift: Double) -> Path {
        let length = axis == .vertical ? size.height : size.width
        let across = axis == .vertical ? size.width : size.height
        func point(_ along: Double, _ line: Double) -> CGPoint {
            axis == .vertical ? CGPoint(x: along, y: size.height - line) : CGPoint(x: line, y: along)
        }
        var path = Path()
        path.move(to: point(-3, -3))
        let steps = 28
        for step in 0...steps {
            let along = -3 + (across + 6) * Double(step) / Double(steps)
            let turn = along / across * .pi * 2 * rate
            let wave = sin(turn + phase) * 0.7 + sin(turn * 1.9 - phase * 0.6) * 0.3
            // Full means past the end, so no wave trough shows.
            let line = length * level + (level >= 0.999 ? 4 : 0) + wave * height + lift
            path.addLine(to: point(along, line))
        }
        path.addLine(to: point(across + 3, -3))
        path.closeSubpath()
        return path
    }
}

/// The screen's light as a sky: stars when it's low, a sun that climbs, plain day when it's high.
struct SkyFill: View, Animatable {
    var level: Double
    var axis: Axis = .vertical
    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let level = min(1, max(0, level))
            let bounds = Path(CGRect(origin: .zero, size: size))
            context.fill(bounds, with: .linearGradient(
                Gradient(colors: [Self.high(level), Self.low(level)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)
            ))

            let stars = max(0, 1 - level * 2.2)
            if stars > 0 {
                for star in Self.stars {
                    let point = axis == .vertical ? CGPoint(x: star.x * size.width, y: star.y * size.height) : CGPoint(x: star.y * size.width, y: star.x * size.height)
                    let radius = star.size
                    context.fill(Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)), with: .color(.white.opacity(stars * star.glow)))
                }
            }

            let across = axis == .vertical ? size.width : size.height
            let radius = across * 0.25
            let inset = across * 0.5
            let centre: CGPoint
            if axis == .vertical {
                centre = CGPoint(x: size.width / 2, y: size.height - inset - (size.height - inset * 2) * level)
            } else {
                // A shallow arc, like the real thing.
                centre = CGPoint(x: inset + (size.width - inset * 2) * level, y: size.height * (0.56 - 0.12 * sin(level * .pi)))
            }
            let glow = across * (0.9 + level * 0.9)
            context.fill(bounds, with: .radialGradient(
                Gradient(colors: [Palette.sun.opacity(0.35 + level * 0.5), Palette.sun.opacity(0)]), center: centre, startRadius: 0, endRadius: glow
            ))
            let disc = Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
            context.fill(disc, with: .linearGradient(
                Gradient(colors: [Color(hex: 0xFFF7E6), Color(hex: 0xFFC79A).mix(with: Color(hex: 0xFFE3AE), by: level)]),
                startPoint: CGPoint(x: 0, y: centre.y - radius), endPoint: CGPoint(x: 0, y: centre.y + radius)
            ))
        }
        .accessibilityHidden(true)
    }

    private static func high(_ level: Double) -> Color {
        level < 0.45
            ? Color(hex: 0x1C2347).mix(with: Color(hex: 0x8793D6), by: level / 0.45)
            : Color(hex: 0x8793D6).mix(with: Color(hex: 0x8DB6F6), by: (level - 0.45) / 0.55)
    }

    private static func low(_ level: Double) -> Color {
        level < 0.45
            ? Color(hex: 0x4B4579).mix(with: Color(hex: 0xF3AE8B), by: level / 0.45)
            : Color(hex: 0xF3AE8B).mix(with: Color(hex: 0xFBE3CF), by: (level - 0.45) / 0.55)
    }

    private struct Star { let x, y, size, glow: Double }
    private static let stars: [Star] = [
        Star(x: 0.24, y: 0.07, size: 0.8, glow: 0.9), Star(x: 0.7, y: 0.15, size: 0.6, glow: 0.7), Star(x: 0.4, y: 0.27, size: 0.55, glow: 0.8),
        Star(x: 0.8, y: 0.38, size: 0.85, glow: 0.9), Star(x: 0.2, y: 0.47, size: 0.6, glow: 0.6), Star(x: 0.62, y: 0.57, size: 0.5, glow: 0.8),
        Star(x: 0.3, y: 0.68, size: 0.75, glow: 0.7), Star(x: 0.76, y: 0.76, size: 0.55, glow: 0.7), Star(x: 0.5, y: 0.88, size: 0.6, glow: 0.6),
    ]
}
