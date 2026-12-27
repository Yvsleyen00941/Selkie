import Foundation
import IOKit

/// Reads finger positions from the trackpad through macOS's own MultitouchSupport. Apple doesn't document it,
/// so everything is looked up at run time: if a name ever disappears, Selkie says so instead of crashing.
final class Multitouch: @unchecked Sendable {
    typealias Handler = (_ device: Int, _ touches: [PadMachine.Touch], _ size: (width: Int, height: Int)) -> Void

    private typealias Device = UnsafeMutableRawPointer
    private typealias Callback = @convention(c) (UnsafeMutableRawPointer, UnsafeRawPointer?, Int32, Double, Int32) -> Int32
    private typealias CreateList = @convention(c) () -> Unmanaged<CFArray>?
    private typealias Register = @convention(c) (Device, Callback) -> Void
    private typealias Start = @convention(c) (Device, Int32) -> Int32
    private typealias Stop = @convention(c) (Device) -> Int32
    private typealias Size = @convention(c) (Device, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32
    private typealias Identify = @convention(c) (Device, UnsafeMutablePointer<UInt64>) -> Int32

    static let library = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)

    static func symbol<T>(_ name: String, as type: T.Type) -> T? {
        guard let library, let pointer = dlsym(library, name) else { return nil }
        return unsafeBitCast(pointer, to: type)
    }

    // The C callback can't capture anything, so the one listener lives here.
    private static let lock = NSLock()
    nonisolated(unsafe) private static var handler: Handler?
    nonisolated(unsafe) private static var sizes: [Int: (width: Int, height: Int)] = [:]

    private let create = symbol("MTDeviceCreateList", as: CreateList.self)
    private let register = symbol("MTRegisterContactFrameCallback", as: Register.self)
    private let unregister = symbol("MTUnregisterContactFrameCallback", as: Register.self)
    private let start = symbol("MTDeviceStart", as: Start.self)
    private let stop = symbol("MTDeviceStop", as: Stop.self)
    private let size = symbol("MTDeviceGetSensorSurfaceDimensions", as: Size.self)
    private let identify = symbol("MTDeviceGetDeviceID", as: Identify.self)

    private var list: CFArray?
    private var devices: [Device] = []
    private var notifyPort: IONotificationPortRef?
    private var iterators: [io_iterator_t] = []
    private var rescan: DispatchWorkItem?

    #if DEBUG
    nonisolated(unsafe) private static var frameCount = 0
    var frames: Int { Self.lock.withLock { Self.frameCount } }
    #endif
    private(set) var hapticIDs: [UInt64] = []
    var isAvailable: Bool { create != nil && register != nil && start != nil && size != nil }
    var hasTrackpad: Bool { !devices.isEmpty }
    /// Called on the main queue after trackpads were found, added or removed.
    var onDevicesChange: (() -> Void)?

    func begin(_ handler: @escaping Handler) {
        Self.lock.withLock { Self.handler = handler }
        connect()
        watchForDevices()
    }

    /// Looks for trackpads again: after sleep, or when a Magic Trackpad comes or goes.
    func connect() {
        disconnect()
        guard isAvailable, let found = create?()?.takeRetainedValue() else { return }
        list = found   // owns the devices
        for index in 0..<CFArrayGetCount(found) {
            guard let raw = CFArrayGetValueAtIndex(found, index) else { continue }
            let device = Device(mutating: raw)
            var width: Int32 = 0, height: Int32 = 0
            _ = size?(device, &width, &height)
            // A Magic Mouse and a Touch Bar are multitouch devices too. A trackpad is wide and at least 5 cm tall.
            guard width >= 8000, height >= 5000, width > height else { continue }
            Self.lock.withLock { Self.sizes[Int(bitPattern: device)] = (Int(width), Int(height)) }
            register?(device, Self.callback)
            _ = start?(device, 0)
            devices.append(device)
            var id: UInt64 = 0
            if identify?(device, &id) == 0, id != 0 { hapticIDs.append(id) }
        }
        onDevicesChange?()
    }

    private func disconnect() {
        for device in devices {
            unregister?(device, Self.callback)
            _ = stop?(device)
            let handler = Self.lock.withLock {
                Self.sizes[Int(bitPattern: device)] = nil
                return Self.handler
            }
            handler?(Int(bitPattern: device), [], (0, 0))   // no finger may stay down on a device that's gone
        }
        devices = []
        hapticIDs = []
        list = nil
    }

    private static let callback: Callback = { device, touches, count, _, _ in
        let key = Int(bitPattern: device)
        lock.lock()
        let handler = handler, size = sizes[key]
        #if DEBUG
        frameCount += 1
        #endif
        lock.unlock()
        guard let handler, let size else { return 0 }
        var fingers: [PadMachine.Touch] = []
        if let touches, count > 0 {
            for index in 0..<min(Int(count), 16) {
                let touch = touches + index * Layout.stride
                // 3 and 4: touching the glass. The others are hovering or on their way out.
                let state = touch.load(fromByteOffset: Layout.state, as: Int32.self)
                guard state == 3 || state == 4 else { continue }
                let x = Double(touch.load(fromByteOffset: Layout.x, as: Float.self))
                let y = Double(touch.load(fromByteOffset: Layout.y, as: Float.self))
                guard x.isFinite, y.isFinite else { continue }
                let id = Int(touch.load(fromByteOffset: Layout.id, as: Int32.self))
                fingers.append(.init(id: id, x: min(1, max(0, x)), y: min(1, max(0, y))))
            }
        }
        handler(key, fingers, size)
        return 0
    }

    /// Where things sit in a touch record.
    private enum Layout {
        static let stride = 96
        static let id = 16
        static let state = 20
        static let x = 32
        static let y = 36
    }

    // MARK: Magic Trackpads that come and go

    private func watchForDevices() {
        guard notifyPort == nil, let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        notifyPort = port
        IONotificationPortSetDispatchQueue(port, .main)
        let context = Unmanaged.passUnretained(self).toOpaque()
        let changed: IOServiceMatchingCallback = { context, iterator in
            Multitouch.drain(iterator)
            guard let context else { return }
            Unmanaged<Multitouch>.fromOpaque(context).takeUnretainedValue().scheduleRescan()
        }
        for kind in [kIOMatchedNotification, kIOTerminatedNotification] {
            var iterator: io_iterator_t = 0
            guard IOServiceAddMatchingNotification(port, kind, IOServiceMatching("AppleMultitouchDevice"), changed, context, &iterator) == KERN_SUCCESS else { continue }
            Self.drain(iterator)   // arms the notification
            iterators.append(iterator)
        }
    }

    private static func drain(_ iterator: io_iterator_t) {
        while case let service = IOIteratorNext(iterator), service != 0 { IOObjectRelease(service) }
    }

    private func scheduleRescan() {
        rescan?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.connect() }
        rescan = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }
}
