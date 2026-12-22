import SwiftUI
import AppKit

@main
enum Main {
    static func main() {
        let args = CommandLine.arguments
        if args.contains("--check") { Check.run(); return }
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count { Check.snapshot(args[i + 1]); return }
        SipmeterApp.main()
    }
}

struct SipmeterApp: App {
    @StateObject private var store = Store()

    init() { NSApplication.shared.setActivationPolicy(.accessory) }

    var body: some Scene {
        MenuBarExtra {
            PopoverView(store: store)
        } label: {
            Image(systemName: "gauge.with.dots.needle.33percent")
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class Store: ObservableObject {
    @Published var accounts: [Account] = ProviderKind.allCases.map { Account(kind: $0, state: .loading) }
    @Published var updatedAt: Date?
    @Published var busy = false
    private var timer: Timer?

    /// Only tools that are actually set up on this Mac.
    var visible: [Account] { accounts.filter { $0.state != .notSetUp } }

    init(demo: Bool = false) {
        if demo {
            let h = 3600.0
            accounts = [
                Account(kind: .claude, state: .ok(plan: nil, windows: [LimitWindow(label: "Week", remaining: 0.27, resetsAt: Date().addingTimeInterval(112 * h))])),
                Account(kind: .codex, state: .ok(plan: "Plus", windows: [LimitWindow(label: "5 h", remaining: 1, resetsAt: Date().addingTimeInterval(5 * h)), LimitWindow(label: "Week", remaining: 0.93, resetsAt: Date().addingTimeInterval(24 * h))])),
                Account(kind: .cursor, state: .ok(plan: "Pro", windows: [LimitWindow(label: "Month", remaining: 0.48, resetsAt: Date().addingTimeInterval(390 * h))])),
                Account(kind: .antigravity, state: .ok(plan: "Gemini", windows: [LimitWindow(label: "5 h", remaining: 0.12, resetsAt: Date().addingTimeInterval(4.5 * h)), LimitWindow(label: "Week", remaining: 0.93, resetsAt: Date().addingTimeInterval(160 * h))])),
                Account(kind: .opencodego, state: .ok(plan: nil, windows: [LimitWindow(label: "5 h", remaining: 0.99, resetsAt: Date().addingTimeInterval(2 * h)), LimitWindow(label: "Week", remaining: 0.91, resetsAt: Date().addingTimeInterval(120 * h)), LimitWindow(label: "Month", remaining: 0.6, resetsAt: Date().addingTimeInterval(170 * h))])),
                Account(kind: .kie, state: .balance(amount: 1968.55, unit: "Credits", usd: 9.84, low: false)),
            ]
            updatedAt = Date()
            return
        }
        Task { await refresh() }
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            Task { await self?.refresh() }
        }
    }

    func refreshIfStale() {
        if let updatedAt, Date().timeIntervalSince(updatedAt) < 60 { return }
        Task { await refresh() }
    }

    func refresh() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        await withTaskGroup(of: (ProviderKind, AccountState).self) { group in
            for kind in ProviderKind.allCases {
                group.addTask { (kind, await Providers.fetch(kind)) }
            }
            for await (kind, state) in group {
                if let i = accounts.firstIndex(where: { $0.kind == kind }) {
                    // Keep the last good numbers when a later fetch only fails briefly.
                    if case .problem = state {
                        switch accounts[i].state {
                        case .ok, .balance: continue
                        default: break
                        }
                    }
                    accounts[i].state = state
                }
            }
        }
        updatedAt = Date()
    }
}
