import SwiftUI

struct HudView: View {
    let model: SelkieModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            Group {
                switch model.hud {
                case .hidden: EmptyView()
                case .map: map.transition(entrance)
                case .slider(let control): SliderBar(control: control, level: level(control), stir: model.stir).id("bar").transition(entrance)
                case .done(let action): note(action.symbol, action.title).transition(entrance)
                case .trouble(let message): note("exclamationmark.circle", message).transition(entrance)
                }
            }
        }
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : Motion.settle, value: model.hud)
    }

    private var entrance: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.92, anchor: .bottom)).combined(with: .offset(y: 14))
    }

    private func level(_ control: Control) -> Double { control == .volume ? model.volume : model.brightness }

    private var map: some View {
        TrackpadView(
            volume: model.volume, brightness: model.brightness, isSwapped: model.isSwapped, actions: model.actions,
            buttons: model.topIsOn ? 1 : 0, pressed: model.pressed
        )
        .frame(width: 236)
        .padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
    }

    private func note(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 9) {
            Image(systemName: symbol).font(.system(size: 14, weight: .medium))
            Text(text).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
        }
        .padding(.horizontal, 18)
        .frame(height: 44)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, 12)
    }
}

/// The bar while you slide: the tide coming in, or the sun coming up.
struct SliderBar: View {
    let control: Control
    let level: Double
    var stir: Double = 0
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol, variableValue: control == .volume ? level : 1)
                .font(.system(size: 15, weight: .medium))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 24)
            ZStack {
                Capsule().fill(.primary.opacity(0.08))
                Group {
                    if control == .volume {
                        WaterFill(level: level, axis: .horizontal, stir: stir)
                    } else {
                        SkyFill(level: level, axis: .horizontal)
                    }
                }
                .clipShape(Capsule())
                Capsule().strokeBorder(.white.opacity(scheme == .dark ? 0.16 : 0.55), lineWidth: 0.75)
            }
            .frame(width: 220, height: 30)
            Text("\(Int((level * 100).rounded()))")
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
                .frame(width: 28, alignment: .trailing)
        }
        .padding(.leading, 14)
        .padding(.trailing, 18)
        .frame(height: 52)
        .glassEffect(.regular, in: .capsule)
        .animation(Motion.follow, value: level)
        .animation(Motion.smooth, value: stir)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(control == .volume ? "Volume" : "Brightness")
        .accessibilityValue("\(Int((level * 100).rounded())) percent")
    }

    private var symbol: String {
        switch control {
        case .volume: level <= 0.001 ? "speaker.slash.fill" : "speaker.wave.3.fill"
        case .brightness: level < 0.3 ? "moon.stars.fill" : "sun.max.fill"
        }
    }
}
