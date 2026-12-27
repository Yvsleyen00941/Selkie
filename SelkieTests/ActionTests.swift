import XCTest

final class ActionTests: XCTestCase {
    func testNothingSavedGivesTheStandardFour() {
        XCTAssertEqual(Preferences.parse(nil), PadAction.standard)
        XCTAssertEqual(Preferences.parse(""), PadAction.standard)
    }

    func testAlwaysFourWhateverWasSaved() {
        XCTAssertEqual(Preferences.parse("copy,paste,undo,play"), [.copy, .paste, .undo, .play])
        XCTAssertEqual(Preferences.parse("copy,nonsense"), [.copy, .next, .windows, .screenshot])
        XCTAssertEqual(Preferences.parse("copy,paste,undo,play,next,mute").count, 4)
    }

    func testTheStandardButtonsAskForNothing() {
        XCTAssertTrue(PadAction.standard.allSatisfy { $0.menuLetter == nil })
        XCTAssertTrue(PadAction.free.allSatisfy { $0.menuLetter == nil })
        XCTAssertTrue(PadAction.asking.allSatisfy { $0.menuLetter != nil })
        XCTAssertEqual(Set(PadAction.free + PadAction.asking), Set(PadAction.allCases))
    }
}
