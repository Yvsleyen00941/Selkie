import AppKit

/// Small ticks under the finger. AppKit only taps for the app in front, so this asks the trackpad directly.
final class Haptics: @unchecked Sendable {
    enum Tick: Int32 { case light = 3, medium = 4, firm = 6 }

    private typealias Create = @convention(c) (UInt64) -> Unmanaged<CFTypeRef>?
    private typealias Open = @convention(c) (CFTypeRef) -> Int32
    private typealias Actuate = @convention(c) (CFTypeRef, Int32, UInt32, Float, Float) -> Int32

    private let create = Multitouch.symbol("MTActuatorCreateFromDeviceID", as: Create.self)
    private let open = Multitouch.symbol("MTActuatorOpen", as: Open.self)
    private let close = Multitouch.symbol("MTActuatorClose", as: Open.self)
    private let actuate = Multitouch.symbol("MTActuatorActuate", as: Actuate.self)
    private let queue = DispatchQueue(label: "Selkie.haptics", qos: .userInteractive)
    private var actuators: [CFTypeRef] = []

    func connect(_ ids: [UInt64]) {
        queue.async { [self] in
            actuators.forEach { _ = close?($0) }
            actuators = ids.compactMap { create?($0)?.takeRetainedValue() }.filter { open?($0) == 0 }
        }
    }

    func play(_ tick: Tick) {
        queue.async { [self] in
            for actuator in actuators { _ = actuate?(actuator, tick.rawValue, 0, 0, 0) }
        }
    }
}
