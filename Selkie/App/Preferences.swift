import Foundation

enum Preferences {
    static let holdKey = "holdKey"
    static let isSwapped = "swapsEdges"
    static let haptics = "haptics"
    static let showsMap = "showsMap"
    static let topButtons = "topButtons"
    /// The four actions, as "play,next,windows,screenshot".
    static let actions = "topActions"
    static let welcomed = "welcomed"

    static func register() {
        UserDefaults.standard.register(defaults: [haptics: true, showsMap: true, topButtons: true])
    }

    static var key: HoldKey {
        UserDefaults.standard.string(forKey: holdKey).flatMap(HoldKey.init) ?? .rightCommand
    }

    static var topActions: [PadAction] {
        get { parse(UserDefaults.standard.string(forKey: actions)) }
        set { UserDefaults.standard.set(newValue.map(\.rawValue).joined(separator: ","), forKey: actions) }
    }

    /// Always four, whatever was saved.
    static func parse(_ text: String?) -> [PadAction] {
        let saved = (text ?? "").split(separator: ",").map { PadAction(rawValue: String($0)) }
        return PadAction.standard.enumerated().map { index, standard in (index < saved.count ? saved[index] : nil) ?? standard }
    }

    static func isOn(_ name: String) -> Bool { UserDefaults.standard.bool(forKey: name) }
}
