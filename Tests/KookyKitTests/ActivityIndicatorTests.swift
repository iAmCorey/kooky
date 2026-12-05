import XCTest
@testable import KookyKit

@MainActor
final class ActivityIndicatorTests: XCTestCase {
    func testFramesAdvanceOncePerIntervalAndWrap() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        XCTAssertEqual(ActivityIndicator.frame(at: start), ActivityIndicator.frames[0])
        XCTAssertEqual(ActivityIndicator.frame(at: start), ActivityIndicator.frame(at: start.addingTimeInterval(0.1)))
        let next = start.addingTimeInterval(ActivityIndicator.frameInterval)
        XCTAssertEqual(ActivityIndicator.frame(at: next), ActivityIndicator.frames[1])
        // Ten frames per cycle: one interval past the last frame is the first
        // again, so the spinner never jumps.
        let full = start.addingTimeInterval(ActivityIndicator.frameInterval * Double(ActivityIndicator.frames.count))
        XCTAssertEqual(ActivityIndicator.frame(at: full), ActivityIndicator.frames[0])
        XCTAssertEqual(Set(ActivityIndicator.frames).count, ActivityIndicator.frames.count)
    }

    func testOmpKeepsTheQuestionButNotTheSpinner() {
        // omp paints its own run state into the title, so a second spinner
        // doubles it. The `!` it paints while it waits is easy to miss, so the
        // pill still shows `?`. Every other agent gets both marks.
        XCTAssertFalse(ActivityIndicator.showsMark(state: .running, agentPaintsOwnActivity: true))
        XCTAssertTrue(ActivityIndicator.showsMark(state: .attention, agentPaintsOwnActivity: true))
        XCTAssertFalse(ActivityIndicator.showsMark(state: .idle, agentPaintsOwnActivity: true))
        XCTAssertTrue(ActivityIndicator.showsMark(state: .running, agentPaintsOwnActivity: false))
        XCTAssertTrue(ActivityIndicator.showsMark(state: .attention, agentPaintsOwnActivity: false))
    }

    func testOnlyOmpPaintsItsOwnActivity() {
        // omp's TUI writes its run state into the OSC title itself, and the
        // glyph set is a user setting. Every other agent leaves the title
        // alone and gets the pill's spinner.
        XCTAssertTrue(AgentTemplate.ohMyPi.paintsOwnActivity)
        let others = AgentTemplate.all.filter { $0.id != AgentTemplate.ohMyPi.id }
        XCTAssertFalse(others.isEmpty)
        XCTAssertTrue(others.allSatisfy { !$0.paintsOwnActivity })
    }

}