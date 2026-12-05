import Foundation

/// One program's report of what it is doing, from the Program Status
/// Protocol (OSC 7501). A program sends `ESC ] 7501 ; key=value : … ST` and
/// may first ask whether the terminal speaks it with `ESC ] 7501 ; ? ST`.
///
/// libghostty parses the sequence but drops it: the vendored build predates
/// the action, and even current ghostty leaves the reports unread and
/// unanswered. So kooky reads them off the raw PTY byte stream itself.
/// Answering the probe is what makes a program stop painting its own status
/// glyph into the window title — the `?` a finished turn leaves on the tab.
struct ProgramStatusReport: Equatable {
    enum State: String {
        case idle, working, done, blocked, error, clear
    }

    let state: State
    /// The record this report replaces. Nil is the root record, the one a
    /// program reports when it has nothing else running.
    let id: String?

    /// The tab mark this report asks for. `working` is a turn in progress,
    /// `blocked` / `done` / `error` all want the user to look, and `idle` /
    /// `clear` want nothing shown. Only the root record moves the tab: a
    /// nested record describes one task inside a program that is still
    /// running, and letting it idle the tab would hide that.
    var activityState: SessionActivityState? {
        guard id == nil else { return nil }
        switch state {
        case .working: return .running
        case .blocked, .done, .error: return .attention
        case .idle, .clear: return .idle
        }
    }
}

/// Pulls OSC 7501 out of a PTY byte stream and remembers the records.
///
/// The stream arrives in whatever chunks the kernel hands back, so a report
/// can start in one chunk and end in the next. Bytes that are not the
/// sequence pass straight through, unread. One record is kept per id and a
/// report replaces it whole; `clear` drops the record it names and every
/// record beneath it, or every record when it names none.
struct ProgramStatusScanner {
    /// The answer to `ESC ] 7501 ; ? ST`. Lists the states and kinds kooky
    /// accepts, so a program that wants one from a later revision can see it
    /// is missing and fall back. `clear` is not a state and is left out.
    static let queryReply = "\u{1b}]7501;?:states=idle,working,done,blocked,error:kinds=permission,question,auth\u{1b}\\"

    private static let introducer: [UInt8] = Array("\u{1b}]7501;".utf8)
    private static let maxBodyBytes = 4096

    private var pending: [UInt8] = []
    private var records: [String: ProgramStatusReport.State] = [:]

    /// The state of the root record, the one the tab mark follows.
    var rootState: ProgramStatusReport.State? { records[""] }

    struct Feed {
        var reports: [ProgramStatusReport] = []
        var queries: Int = 0
    }

    mutating func feed(_ bytes: UnsafeRawBufferPointer) -> Feed {
        var result = Feed()
        var i = 0
        while i < bytes.count {
            if pending.isEmpty {
                guard let start = indexOfESC(in: bytes, from: i) else { break }
                i = start
            }
            let take = min(bytes.count - i, Self.maxBodyBytes - pending.count)
            pending.append(contentsOf: UnsafeRawBufferPointer(rebasing: bytes[i..<(i + take)]))
            i += take
            consume(&result)
        }
        return result
    }

    private mutating func consume(_ result: inout Feed) {
        while true {
            guard let esc = pending.firstIndex(of: 0x1b) else {
                pending.removeAll(keepingCapacity: true)
                return
            }
            if esc > 0 { pending.removeFirst(esc) }
            guard pending.count >= 2 else { return }
            guard pending.starts(with: Self.introducer) else {
                pending.removeFirst()
                continue
            }
            let body = pending.dropFirst(Self.introducer.count)
            guard let end = terminatorIndex(in: body) else {
                if pending.count >= Self.maxBodyBytes { pending.removeFirst() }
                return
            }
            let raw = Data(body.prefix(end.offset))
            pending.removeFirst(Self.introducer.count + end.consumed)
            if raw == Data("?".utf8) {
                result.queries += 1
            } else if let report = Self.parse(raw) {
                apply(report)
                result.reports.append(report)
            }
        }
    }

    private struct Terminator {
        /// Bytes of body before the terminator.
        let offset: Int
        /// Bytes the terminator itself occupies.
        let consumed: Int
    }

    /// BEL, or `ESC \` (ST). The offset counts only the body.
    private func terminatorIndex(in body: some Collection<UInt8>) -> Terminator? {
        var previous: UInt8 = 0
        for (offset, byte) in body.enumerated() {
            if byte == 0x07 { return Terminator(offset: offset, consumed: 1) }
            if previous == 0x1b && byte == 0x5c { return Terminator(offset: offset - 1, consumed: 2) }
            previous = byte
        }
        return nil
    }

    private func indexOfESC(in bytes: UnsafeRawBufferPointer, from start: Int) -> Int? {
        for i in start..<bytes.count where bytes[i] == 0x1b { return i }
        return nil
    }

    private mutating func apply(_ report: ProgramStatusReport) {
        let key = report.id ?? ""
        if report.state == .clear {
            if report.id == nil {
                records.removeAll(keepingCapacity: true)
            } else {
                records = records.filter { $0.key != key && !$0.key.hasPrefix(key + "/") }
            }
            return
        }
        records[key] = report.state
    }

    /// `state` is required; a report without one, or with a state kooky does
    /// not know, is ignored whole so a later revision never reads as idle.
    static func parse(_ body: Data) -> ProgramStatusReport? {
        guard let text = String(data: body, encoding: .utf8), !text.isEmpty else { return nil }
        var state: ProgramStatusReport.State?
        var id: String?
        for pair in text.split(separator: ":", omittingEmptySubsequences: false) {
            guard let eq = pair.firstIndex(of: "=") else { return nil }
            let key = pair[..<eq]
            let value = pair[pair.index(after: eq)...]
            switch key {
            case "state":
                guard let parsed = ProgramStatusReport.State(rawValue: String(value)) else { return nil }
                state = parsed
            case "id":
                guard isValidID(value) else { return nil }
                id = String(value)
            default:
                break
            }
        }
        guard let state else { return nil }
        return ProgramStatusReport(state: state, id: id)
    }

    /// Up to eight segments of up to 32 characters, separated by `/`.
    private static func isValidID<S: StringProtocol>(_ id: S) -> Bool {
        let segments = id.split(separator: "/", omittingEmptySubsequences: false)
        guard (1...8).contains(segments.count) else { return false }
        return segments.allSatisfy { segment in
            (1...32).contains(segment.count) && segment.allSatisfy { character in
                character.isLetter || character.isNumber || character == "_" || character == "-"
            }
        }
    }
}
