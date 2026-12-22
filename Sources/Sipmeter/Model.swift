import SwiftUI
import AppKit

/// One limit window, e.g. "5 h" or "Week".
struct LimitWindow: Identifiable, Equatable {
    var id: String { label }
    let label: String
    /// Remaining share, 0...1.
    let remaining: Double
    let resetsAt: Date?
    /// Window length in seconds; nil = derived from the label.
    var length: TimeInterval? = nil

    var windowLength: TimeInterval {
        if let length { return length }
        if label.contains("5 h") { return 5 * 3600 }
        if label.contains("Week") { return 7 * 86400 }
        return 30 * 86400
    }

    enum Pace: Equatable { case enough, emptyAt(Date) }

    /// Straight-line forecast: at the speed used so far in this window, does it last until the reset?
    /// nil when too early in the window to say (less than 5 % of it gone).
    func pace(now: Date = Date()) -> Pace? {
        guard let resetsAt else { return nil }
        let used = 1 - remaining
        if used < 0.005 { return .enough }
        let left = resetsAt.timeIntervalSince(now)
        let elapsed = windowLength - left
        guard left > 0, elapsed > windowLength * 0.05 else { return nil }
        let secondsToEmpty = remaining / (used / elapsed)
        return secondsToEmpty >= left ? .enough : .emptyAt(now.addingTimeInterval(secondsToEmpty))
    }
}

enum ProviderKind: String, CaseIterable, Identifiable {
    case claude, codex, cursor, antigravity, opencodego, kie
    var id: String { rawValue }

    var title: String {
        switch self {
        case .claude: "Claude"
        case .codex: "Codex"
        case .cursor: "Cursor"
        case .antigravity: "Antigravity"
        case .opencodego: "OpenCode Go"
        case .kie: "Kie.ai"
        }
    }

    var color: Color {
        switch self {
        case .claude: Theme.claude
        case .codex: Theme.codex
        case .cursor: Theme.cursor
        case .antigravity: Theme.antigravity
        case .opencodego: Theme.opencode
        case .kie: Theme.kie
        }
    }

    var logo: NSImage? {
        switch self {
        case .claude: Logos.image(Logos.claude)
        case .codex: Logos.image(Logos.codex)
        case .cursor: Logos.image(Logos.cursor)
        case .antigravity: Logos.image(Logos.antigravity)
        case .opencodego: Logos.image(Logos.opencodego)
        case .kie: Logos.image(base64: Logos.kiePNG)
        }
    }
}

enum AccountState: Equatable {
    case loading
    case ok(plan: String?, windows: [LimitWindow])
    /// Prepaid balance without a limit window, e.g. Kie.ai credits.
    case balance(amount: Double, unit: String, usd: Double?, low: Bool)
    /// A plain hint about what to do.
    case problem(String)
    /// The login is missing or expired; replaces older numbers at once.
    case signedOut(String)
    /// The tool is not on this Mac; its card stays hidden.
    case notSetUp
}

struct Account: Identifiable, Equatable {
    let kind: ProviderKind
    var state: AccountState
    var id: String { kind.id }
}
