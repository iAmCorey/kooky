import XCTest
@testable import KookyKit

final class ProgramStatusTests: XCTestCase {
    private func bytes(_ text: String) -> [UInt8] { Array(text.utf8) }

    private func feed(_ scanner: inout ProgramStatusScanner, _ text: String) -> ProgramStatusScanner.Feed {
        bytes(text).withUnsafeBytes { scanner.feed($0) }
    }

    func testWorkingReportMapsToRunning() {
        var scanner = ProgramStatusScanner()
        let feed = feed(&scanner, "\u{1b}]7501;state=working\u{1b}\\")
        XCTAssertEqual(feed.reports, [ProgramStatusReport(state: .working, id: nil)])
        XCTAssertEqual(feed.reports.first?.activityState, .running)
        XCTAssertEqual(scanner.rootState, .working)
    }

    func testBlockedDoneAndErrorAskForAttention() {
        for state in ["blocked", "done", "error"] {
            let report = ProgramStatusScanner.parse(Data("state=\(state)".utf8))
            XCTAssertEqual(report?.activityState, .attention, state)
        }
    }

    func testIdleAndClearShowNothing() {
        XCTAssertEqual(ProgramStatusScanner.parse(Data("state=idle".utf8))?.activityState, .idle)
        XCTAssertEqual(ProgramStatusScanner.parse(Data("state=clear".utf8))?.activityState, .idle)
    }

    /// A nested record describes one task inside a program that is still
    /// running. Letting it move the tab would hide that.
    func testNestedRecordDoesNotMoveTheTab() {
        let report = ProgramStatusScanner.parse(Data("state=idle:id=sync".utf8))
        XCTAssertNil(report?.activityState)
        XCTAssertEqual(report?.id, "sync")
    }

    func testQueryIsCountedApartFromReports() {
        var scanner = ProgramStatusScanner()
        let feed = feed(&scanner, "\u{1b}]7501;?\u{1b}\\")
        XCTAssertEqual(feed.queries, 1)
        XCTAssertTrue(feed.reports.isEmpty)
        XCTAssertTrue(ProgramStatusScanner.queryReply.hasPrefix("\u{1b}]7501;?:states="))
    }

    /// A report split across two reads is one report, not two halves.
    func testReportSplitAcrossChunks() {
        var scanner = ProgramStatusScanner()
        XCTAssertTrue(feed(&scanner, "\u{1b}]7501;sta").reports.isEmpty)
        let feed = feed(&scanner, "te=done\u{07}")
        XCTAssertEqual(feed.reports, [ProgramStatusReport(state: .done, id: nil)])
    }

    /// Bytes that are not the sequence are skipped, including an ESC that
    /// starts something else.
    func testPlainTextAndOtherEscapesAreIgnored() {
        var scanner = ProgramStatusScanner()
        let feed = feed(&scanner, "hello \u{1b}[32mworld\u{1b}]7501;state=idle\u{07} tail")
        XCTAssertEqual(feed.reports, [ProgramStatusReport(state: .idle, id: nil)])
    }

    /// A report without `state`, or with a state from a later revision, is
    /// dropped whole so it can never read as idle.
    func testUnknownOrMissingStateIsDropped() {
        XCTAssertNil(ProgramStatusScanner.parse(Data("id=sync".utf8)))
        XCTAssertNil(ProgramStatusScanner.parse(Data("state=paused:id=sync".utf8)))
    }

    func testClearDropsTheNamedRecordAndItsChildren() {
        var scanner = ProgramStatusScanner()
        _ = feed(&scanner, "\u{1b}]7501;state=working:id=build\u{07}\u{1b}]7501;state=working:id=build/link\u{07}")
        _ = feed(&scanner, "\u{1b}]7501;state=clear:id=build\u{07}")
        XCTAssertNil(scanner.rootState)
        let root = feed(&scanner, "\u{1b}]7501;state=working\u{07}\u{1b}]7501;state=clear\u{07}")
        XCTAssertEqual(root.reports.last?.activityState, .idle)
        XCTAssertNil(scanner.rootState)
    }

    func testLaterReportReplacesTheRecord() {
        var scanner = ProgramStatusScanner()
        _ = feed(&scanner, "\u{1b}]7501;state=working\u{07}")
        _ = feed(&scanner, "\u{1b}]7501;state=blocked:kind=question\u{07}")
        XCTAssertEqual(scanner.rootState, .blocked)
    }
}
