import AppKit
import Observation
import SwiftUI

/// Walks through the welcome. Each step waits for the real thing: the key held, an edge slid.
@MainActor
@Observable
final class WelcomeGuide {
    enum Step: Int, CaseIterable { case hello, hold, volume, brightness, buttons, ready }

    private(set) var step = Step.hello
    // The opening, piece by piece.
    private(set) var hasLanded = false
    private(set) var introLevel = 0.0
    private(set) var sweep = -1.0
    private(set) var showsName = false
    private(set) var showsTagline = false
    private(set) var showsStart = false

    private(set) var isHeld = false
    private(set) var isDone = false
    private(set) var hasTouched = false
    private(set) var fingers: [PadMachine.Touch] = []

    @ObservationIgnored var onFinish: (() -> Void)?
    @ObservationIgnored private let model: SelkieModel
    @ObservationIgnored private var travelled = 0.0
    @ObservationIgnored private var opening: Task<Void, Never>?
    @ObservationIgnored private var following: Task<Void, Never>?

    init(model: SelkieModel) { self.model = model }

    // MARK: The opening

    func play() {
        opening = Task {
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                withAnimation(.easeOut(duration: 0.3)) {
                    hasLanded = true; introLevel = 0.66; showsName = true; showsTagline = true; showsStart = true
                }
                return
            }
            await pause(0.25)
            withAnimation(Motion.drop) { hasLanded = true }
            await pause(0.4)
            withAnimation(.spring(response: 1.15, dampingFraction: 0.78)) { introLevel = 0.66 }
            await pause(0.55)
            withAnimation(.smooth(duration: 0.6)) { showsName = true }
            withAnimation(.easeInOut(duration: 1)) { sweep = 1 }
            await pause(0.2)
            withAnimation(.smooth(duration: 0.6)) { showsTagline = true }
            await pause(0.5)
            withAnimation(Motion.settle) { showsStart = true }
        }
    }

    func stop() {
        opening?.cancel()
        following?.cancel()
    }

    // MARK: Steps

    func advance() {
        guard let next = Step(rawValue: step.rawValue + 1) else { onFinish?(); return }
        go(to: next)
    }

    func go(to next: Step) {
        opening?.cancel()
        following?.cancel()
        following = nil
        travelled = 0
        if step == .hello { model.readLevels() }
        withAnimation(Motion.smooth) {
            hasLanded = true
            step = next
            isDone = false
            hasTouched = false
        }
    }

    /// Lets the moment land, then moves on.
    private func finishStep(after delay: Double) {
        guard following == nil else { return }
        withAnimation(Motion.settle) { isDone = true }
        following = Task {
            await pause(delay)
            guard !Task.isCancelled else { return }
            following = nil
            advance()
        }
    }

    // MARK: What the trackpad says

    func hear(_ event: PadMachine.Event) {
        switch event {
        case .keyDown:
            withAnimation(Motion.press) { isHeld = true }
            if step == .hold { finishStep(after: 0.9) }
        case .keyUp:
            withAnimation(Motion.press) { isHeld = false }
        case .began:
            withAnimation(Motion.settle) { hasTouched = true }
        case .moved(_, let delta):
            guard let wanted, model.active == wanted else { return }
            travelled += abs(delta)
        case .ended:
            if wanted != nil, travelled > 0.12 { finishStep(after: 0.75) }
        case .tapped:
            if step == .buttons { withAnimation(Motion.settle) { isDone = true } }
        case .pressed, .released:
            break
        }
    }

    func feel(_ touches: [PadMachine.Touch]) {
        guard step != .hello, step != .ready else {
            if !fingers.isEmpty { fingers = [] }
            return
        }
        withAnimation(Motion.follow) { fingers = touches }
    }

    private var wanted: Control? {
        switch step {
        case .volume: .volume
        case .brightness: .brightness
        default: nil
        }
    }

    private func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
}
