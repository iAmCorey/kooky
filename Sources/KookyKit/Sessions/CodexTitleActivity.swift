import Foundation

/// Codex reports its turn state through the OSC terminal title rather than a
/// hook: it has no turn-start event kooky can subscribe to. The activity item
/// is the first entry of the default title (`activity, thread-name,
/// project-name`), so the state is a prefix and the rest is the visible name.
///
/// Working paints one frame of `TERMINAL_TITLE_SPINNER_FRAMES`; waiting on the
/// user paints `[ ! ] Action Required`, blinking to `[ . ]`. Both are joined to
/// the following item by codex's own separator — a single space after the
/// spinner, ` | ` after the action-required text. Idle omits the item, so a
/// title with no such prefix is idle. A leading `●` is the realtime-mic mark
/// and rides in front of either.
///
/// Only the prefix is read. A user who reorders or drops the activity item
/// (`/title`) puts the marker somewhere this does not look, and the tab then
/// shows no turn state — the same as a codex that draws nothing.
enum CodexTitleActivity {
    private static let spinnerFrames: Set<Character> = ["⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏"]
    private static let actionRequired = "[ ! ] Action Required"
    private static let actionRequiredDim = "[ . ] Action Required"
    private static let mic = "● "

    /// The turn state the title carries, and the title with that marker taken
    /// off so the tab name does not repeat the dot kooky draws itself.
    static func parse(_ raw: String) -> (state: SessionActivityState, title: String) {
        let body = raw.hasPrefix(mic) ? String(raw.dropFirst(mic.count)) : raw
        if let rest = droppingActionRequired(body) {
            return (.attention, rest)
        }
        if let rest = droppingSpinner(body) {
            return (.running, rest)
        }
        return (.idle, raw)
    }

    private static func droppingActionRequired(_ body: String) -> String? {
        let prefix = body.hasPrefix(actionRequired) ? actionRequired
            : body.hasPrefix(actionRequiredDim) ? actionRequiredDim
            : nil
        guard let prefix else { return nil }
        return stripSeparator(String(body.dropFirst(prefix.count)))
    }

    private static func droppingSpinner(_ body: String) -> String? {
        guard let first = body.first, spinnerFrames.contains(first) else { return nil }
        return stripSeparator(String(body.dropFirst()))
    }

    /// Codex puts one space before the item after a spinner and ` | ` before
    /// the item after the action-required text. Either way exactly one
    /// separator stands between the marker and the name, and it goes.
    private static func stripSeparator(_ rest: String) -> String {
        if rest.hasPrefix(" | ") { return String(rest.dropFirst(3)) }
        if rest.hasPrefix(" ") { return String(rest.dropFirst()) }
        return rest
    }
}
