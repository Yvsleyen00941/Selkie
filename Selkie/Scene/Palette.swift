import SwiftUI

/// Selkie's two halves: cool water for sound, warm light for the screen, on Rime's pastel ice.
enum Palette {
    static let peach = Color(hex: 0xF7D3BF)
    static let peachDeep = Color(hex: 0xEFA57F)
    static let periwinkle = Color(hex: 0xC4D2F1)
    static let water = Color(hex: 0x6D97EC)
    static let waterDeep = Color(hex: 0x4470CF)
    static let foam = Color(hex: 0xE6EFFF)
    static let sun = Color(hex: 0xFFE9C4)
    static let ink = Color(hex: 0x1D1F27)
    static let night = Color(hex: 0x151A30)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

/// The same springs everywhere, so everything moves like one thing.
enum Motion {
    static let settle = Animation.spring(response: 0.42, dampingFraction: 0.84)
    static let drop = Animation.spring(response: 0.6, dampingFraction: 0.72)
    static let smooth = Animation.smooth(duration: 0.5)
    static let press = Animation.spring(response: 0.28, dampingFraction: 0.72)
    /// Follows a finger: fast enough to feel attached, soft enough to hide the steps.
    static let follow = Animation.interactiveSpring(response: 0.14, dampingFraction: 0.9)
}

/// Fine frosted grain, drawn once and tiled.
struct Grain: View {
    var body: some View {
        Image(decorative: Self.tile, scale: 2)
            .resizable(resizingMode: .tile)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @MainActor private static let tile: CGImage = {
        let side = 256
        var seed: UInt32 = 0x9E3779B9
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        for index in 0..<side * side {
            seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5
            let alpha = UInt8(seed % 26)
            let white: UInt8 = seed & 0x10000 == 0 ? 0 : alpha   // premultiplied: black or white specks
            pixels[index * 4] = white
            pixels[index * 4 + 1] = white
            pixels[index * 4 + 2] = white
            pixels[index * 4 + 3] = alpha
        }
        let provider = CGDataProvider(data: Data(pixels) as CFData)!
        return CGImage(
            width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )!
    }()
}
