import XCTest

final class PadMachineTests: XCTestCase {
    private typealias Touch = PadMachine.Touch
    private var machine = PadMachine()
    private var now = 0.0

    override func setUp() { machine = PadMachine(); now = 0 }

    @discardableResult
    private func step(_ touches: [Touch] = [], held: Bool = true, typed: Bool = false, after: Double = 0.01) -> [PadMachine.Event] {
        now += after
        return machine.step(touches: touches, held: held, typed: typed, now: now)
    }

    private func at(_ x: Double, _ y: Double, id: Int = 1) -> Touch { Touch(id: id, x: x, y: y) }

    func testNothingHappensWithoutTheKey() {
        XCTAssertEqual(step([at(0.97, 0.5)], held: false), [])
        XCTAssertEqual(step([at(0.97, 0.7)], held: false), [])
        XCTAssertFalse(machine.isClaiming)
    }

    func testSlideCountsTheWholeWay() {
        XCTAssertEqual(step(), [.keyDown])
        XCTAssertEqual(step([at(0.97, 0.1)]), [.began(.right)])
        var total = 0.0
        for y in stride(from: 0.12, through: 0.80, by: 0.02) {
            for case .moved(.right, let delta) in step([at(0.97, y)]) { total += delta }
        }
        XCTAssertEqual(total, 0.68 / PadMachine.fullTravel, accuracy: 0.03)
        XCTAssertEqual(step([]), [.ended(.right)])
        XCTAssertEqual(step([], held: false), [.keyUp])
    }

    func testRestingFingerDoesNotMoveAnything() {
        step(); step([at(0.03, 0.5)])
        for wobble in [0.505, 0.495, 0.51, 0.49, 0.5] { XCTAssertEqual(step([at(0.03, wobble)]), []) }
    }

    func testFirstMoveDoesNotJump() {
        step(); step([at(0.97, 0.3)])
        XCTAssertEqual(step([at(0.97, 0.4)]), [])
        guard case .moved(_, let delta)? = step([at(0.97, 0.41)]).first else { return XCTFail("should move") }
        XCTAssertEqual(delta, 0.01 / PadMachine.fullTravel, accuracy: 0.0001)
    }

    func testTouchFromTheMiddleStaysANormalTouch() {
        step(); step([at(0.5, 0.5)])
        XCTAssertEqual(step([at(0.97, 0.5)]), [], "wandering onto an edge must not grab it")
        XCTAssertFalse(machine.isClaiming)
    }

    func testSlideMayWanderOffTheEdge() {
        step(); step([at(0.97, 0.3)]); step([at(0.97, 0.35)])
        guard case .moved(.right, _)? = step([at(0.6, 0.95)]).first else { return XCTFail("should keep following") }
    }

    func testFingerAlreadyThereCounts() {
        step([at(0.97, 0.3)], held: false)
        XCTAssertEqual(step([at(0.97, 0.3)]), [.keyDown, .began(.right)])
    }

    func testPalmDoesNotInterrupt() {
        step(); step([at(0.97, 0.3)]); step([at(0.97, 0.35)])
        let events = step([at(0.5, 0.1, id: 2), at(0.97, 0.4)])
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(step([at(0.5, 0.1, id: 2)]), [.ended(.right)])
        XCTAssertFalse(machine.isClaiming)
    }

    func testLettingGoOfTheKeyEndsTheSlide() {
        step(); step([at(0.97, 0.3)])
        XCTAssertEqual(step([at(0.97, 0.3)], held: false), [.ended(.right), .keyUp])
        XCTAssertEqual(step([at(0.97, 0.6)], held: false), [])
    }

    func testAShortcutSwitchesItOffUntilTheKeyIsUp() {
        step()
        XCTAssertEqual(step(typed: true), [.keyUp])
        XCTAssertEqual(step([at(0.97, 0.3)]), [])
        XCTAssertEqual(step([], held: false), [])
        XCTAssertEqual(step(), [.keyDown])
        XCTAssertEqual(step([at(0.97, 0.3)]), [.began(.right)])
    }

    func testTypingDuringASlideEndsItOnce() {
        step(); step([at(0.97, 0.3)])
        XCTAssertEqual(step([at(0.97, 0.3)], typed: true), [.ended(.right), .keyUp])
        XCTAssertEqual(step([at(0.97, 0.5)], held: false), [])
    }

    func testTapsOnTheTopRow() {
        step()
        for (index, x) in [0.02, 0.3, 0.6, 0.99].enumerated() {
            XCTAssertEqual(step([at(x, 0.95, id: index + 10)]), [.pressed(index)])
            XCTAssertEqual(step([], after: 0.1), [.tapped(index)])
        }
    }

    func testLongPressAndDriftAreNotTaps() {
        step(); step([at(0.3, 0.95)])
        XCTAssertEqual(step([], after: 1), [.released(1)])
        step([at(0.3, 0.95, id: 2)]); step([at(0.5, 0.95, id: 2)]); step([at(0.3, 0.95, id: 2)])
        XCTAssertEqual(step([]), [.released(1)])
        step([at(0.3, 0.95, id: 3)])
        XCTAssertEqual(step([at(0.3, 0.95, id: 3)], held: false), [.released(1), .keyUp])
    }

    func testEdgesGetTheFullHeightWithoutButtons() {
        machine.layout.topIsOn = false
        step()
        XCTAssertEqual(step([at(0.99, 0.98)]), [.began(.right)])
    }

    func testZonesAreFingerSizedOnEveryTrackpad() {
        for (width, height) in [(12480, 7680), (16000, 11490), (10500, 7600)] {
            let layout = PadMachine.Layout.fitting(width: width, height: height, topIsOn: true)
            XCTAssertEqual(layout.edge * Double(width) / 100, 15, accuracy: 2)
            XCTAssertEqual(layout.top * Double(height) / 100, 14.5, accuracy: 2)
        }
    }

    /// A hundred thousand random frames: every start has one end, and nothing stays claimed without the key.
    func testRandomInputAlwaysBalances() {
        var random = SystemRandomNumberGenerator()
        var open = 0, holding = false
        for _ in 0..<100_000 {
            let touches = (0..<Int.random(in: 0...3, using: &random)).map { Touch(id: $0, x: .random(in: 0...1), y: .random(in: 0...1)) }
            for event in step(touches, held: .random(in: 0...9, using: &random) > 1, typed: .random(in: 0...99, using: &random) == 0) {
                switch event {
                case .keyDown: XCTAssertFalse(holding); holding = true
                case .keyUp: XCTAssertTrue(holding); XCTAssertEqual(open, 0); holding = false
                case .began, .pressed: XCTAssertTrue(holding); open += 1
                case .ended, .tapped, .released: open -= 1
                case .moved: XCTAssertEqual(open, 1)
                }
                XCTAssertTrue((0...1).contains(open))
            }
            if !machine.isHeld { XCTAssertFalse(machine.isClaiming) }
        }
    }
}
