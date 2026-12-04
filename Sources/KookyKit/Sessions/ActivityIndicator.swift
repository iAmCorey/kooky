import SwiftUI

/// The tab pill's activity mark: a braille spinner while the agent runs, `?`
/// while it waits on the user, nothing when idle.
///
/// Every agent already drives `SessionActivityState` through its own lifecycle
/// hooks (`running` / `attention` / `idle` / `ended`), so the indicator needs
/// no per-agent wiring. An agent that paints its own run state into the OSC
/// title (omp does, and the glyph set is a user setting) would show the
/// spinner twice, so the pill skips `.running` for it. The `!` it paints while
/// it waits is easy to miss, so `.attention` still shows `?`.
struct ActivityIndicator: View {
    let state: SessionActivityState

    /// Whether the pill draws a mark for this state. `.attention` always does:
    /// it is the signal that pulls the user to a tab. `.running` does not when
    /// the agent already paints that into its own title.
    static func showsMark(state: SessionActivityState, agentPaintsOwnActivity: Bool) -> Bool {
        switch state {
        case .attention: return true
        case .running: return !agentPaintsOwnActivity
        case .idle: return false
        }
    }

    /// One step per 160 ms — half omp's own 80 ms rate, which reads as a beat
    /// rather than a flicker at this size.
    static let frameInterval: TimeInterval = 0.16
    static let frames: [String] = ["⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏"]

    var body: some View {
        // The mark keeps one width in every state, so switching it on or off
        // never moves the title. The glyphs come from the system font rather
        // than the chrome's display face, which has no braille coverage and
        // would draw an empty box (or nothing) here.
        Group {
            switch state {
            case .running:
                TimelineView(.periodic(from: .now, by: Self.frameInterval)) { context in
                    Text(Self.frame(at: context.date))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.activityRunning)
                }
            case .attention:
                Text("?")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.activityAttention)
            case .idle:
                // Nothing at all, not a transparent placeholder: the pill's
                // spacing is applied around every child, so an empty view
                // still adds a gap next to the title of an idle tab.
                EmptyView()
            }
        }
        .frame(width: Self.width, alignment: .center)
        .help(state == .attention
              ? String(localized: "Waiting on you", bundle: .kookyResources)
              : state == .running
              ? String(localized: "Working", bundle: .kookyResources)
              : "")
    }

    /// Wide enough for the braille glyphs, so the title does not shift by a
    /// pixel as frames change.
    static let width: CGFloat = 9

    static func frame(at date: Date) -> String {
        let tick = Int(date.timeIntervalSinceReferenceDate / frameInterval)
        return frames[tick % frames.count]
    }
}