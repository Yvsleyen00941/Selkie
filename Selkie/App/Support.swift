import Foundation

/// Runs `body` on the main actor, after `delay` seconds if given.
func onMain(after delay: TimeInterval = 0, _ body: @escaping @MainActor () -> Void) {
    DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
        MainActor.assumeIsolated { body() }
    }
}
