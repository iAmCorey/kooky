import XCTest
@testable import KookyKit

final class CodexTitleActivityTests: XCTestCase {
    func testSpinnerFrameIsWorkingAndLeavesTheName() {
        XCTAssertEqual(CodexTitleActivity.parse("⠋ rebase upstream | kooky").state, .running)
        XCTAssertEqual(CodexTitleActivity.parse("⠋ rebase upstream | kooky").title, "rebase upstream | kooky")
        // The realtime mic rides in front of the frame and is part of the marker.
        XCTAssertEqual(CodexTitleActivity.parse("● ⠏ thinking | kooky").state, .running)
        XCTAssertEqual(CodexTitleActivity.parse("● ⠏ thinking | kooky").title, "thinking | kooky")
    }

    func testSpinnerAloneCarriesNoName() {
        XCTAssertEqual(CodexTitleActivity.parse("⠼").state, .running)
        XCTAssertEqual(CodexTitleActivity.parse("⠼").title, "")
    }

    func testActionRequiredIsAttentionAndBlinks() {
        XCTAssertEqual(CodexTitleActivity.parse("[ ! ] Action Required | kooky").state, .attention)
        XCTAssertEqual(CodexTitleActivity.parse("[ ! ] Action Required | kooky").title, "kooky")
        // The dim phase is the same question, one second later.
        XCTAssertEqual(CodexTitleActivity.parse("[ . ] Action Required | kooky").state, .attention)
        XCTAssertEqual(CodexTitleActivity.parse("● [ . ] Action Required | kooky").title, "kooky")
    }

    func testNoMarkerIsIdleAndKeepsTheTitle() {
        // Idle omits the activity item, so a bare name is a quiet turn.
        XCTAssertEqual(CodexTitleActivity.parse("rebase upstream | kooky").state, .idle)
        XCTAssertEqual(CodexTitleActivity.parse("rebase upstream | kooky").title, "rebase upstream | kooky")
    }

    func testAFrameInsideTheNameIsNotAMarker() {
        // The marker is only the first item. A frame anywhere else belongs to
        // the thread name, and reading it would light a turn that is not running.
        XCTAssertEqual(CodexTitleActivity.parse("thread ⠋ name").state, .idle)
        XCTAssertEqual(CodexTitleActivity.parse("thread ⠋ name").title, "thread ⠋ name")
    }
}
