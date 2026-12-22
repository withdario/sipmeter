import SwiftUI
import AppKit

/// Agent checks without clicking: `--check` prints every account, `--snapshot <png>` renders the popover with sample numbers.
enum Check {
    static func run() {
        let done = DispatchSemaphore(value: 0)
        Task {
            for kind in ProviderKind.allCases {
                let state = await Providers.fetch(kind)
                switch state {
                case .ok(let plan, let windows):
                    let w = windows.map { "\($0.label) \(Int($0.remaining * 100))% \(AccountCard.relative($0.resetsAt ?? Date()))" }
                    print("\(kind.title) [\(plan ?? "-")]: \(w.joined(separator: " | "))")
                case .balance(let a, let u, let usd, _): print("\(kind.title): \(Int(a)) \(u) ≈ $\(String(format: "%.2f", usd ?? 0))")
                case .problem(let t), .signedOut(let t): print("\(kind.title): PROBLEM \(t)")
                case .notSetUp: print("\(kind.title): not set up on this Mac")
                case .loading: print("\(kind.title): loading")
                }
            }
            done.signal()
        }
        done.wait()
    }

    @MainActor static func snapshot(_ path: String) {
        snapshot(path, dark: true)
        snapshot(path.replacingOccurrences(of: "-dark", with: "").replacingOccurrences(of: ".png", with: "-light.png"), dark: false)
    }

    @MainActor static func snapshot(_ path: String, dark: Bool) {
        NSApplication.shared.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let store = Store(demo: true)
        let view = PopoverView(store: store, forceShown: true)
            .padding(1)
            .background(dark ? Color(red: 0.15, green: 0.15, blue: 0.17) : Color(red: 0.93, green: 0.92, blue: 0.90))
            .environment(\.colorScheme, dark ? .dark : .light)
        let r = ImageRenderer(content: view)
        r.scale = 2
        guard let img = r.nsImage, let tiff = img.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: URL(fileURLWithPath: path))
    }
}
