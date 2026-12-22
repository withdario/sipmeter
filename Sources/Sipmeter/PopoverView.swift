import SwiftUI
import AppKit

struct PopoverView: View {
    @ObservedObject var store: Store
    var forceShown = false
    @State private var shown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            VStack(spacing: Theme.space) {
                ForEach(Array(store.visible.enumerated()), id: \.element.id) { index, account in
                    AccountCard(account: account, shown: shown || forceShown, delay: Double(index) * Theme.stagger)
                }
                if store.visible.isEmpty {
                    Text("No AI tool found on this Mac yet. Sign in to Claude Code, Codex, Cursor, Antigravity or OpenCode, then refresh.")
                        .font(Theme.label)
                        .foregroundStyle(Theme.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(4)
                }
            }
            footer
        }
        .padding(Theme.pad)
        .frame(width: Theme.popoverWidth)
        .foregroundStyle(Theme.text)
        .onAppear {
            store.refreshIfStale()
            shown = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { shown = true }
        }
        .onDisappear { shown = false }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Sipmeter").font(Theme.title)
            Spacer()
            Button {
                Task { await store.refresh() }
            } label: {
                HStack(spacing: 5) {
                    if store.busy {
                        ProgressView().controlSize(.mini)
                    }
                    Text(updatedText).font(Theme.small)
                }
                .foregroundStyle(Theme.textDim)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .pointerStyle(.link)
            .help("Refresh now")
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 12)
    }

    private var updatedText: String {
        guard let at = store.updatedAt else { return "Loading …" }
        let min = Int(Date().timeIntervalSince(at) / 60)
        return min < 1 ? "updated just now" : "updated \(min) min ago"
    }

    private var footer: some View {
        HStack {
            Text("Shows how much is left")
            Spacer()
            Button("Quit") { NSApplication.shared.terminate(nil) }
                .buttonStyle(.plain)
                .pointerStyle(.link)
        }
        .font(Theme.small)
        .foregroundStyle(Theme.textDim)
        .padding(.horizontal, 4)
        .padding(.top, 6)
    }
}

struct AccountCard: View {
    let account: Account
    let shown: Bool
    let delay: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                LogoTile(kind: account.kind)
                Text(account.kind.title).font(Theme.name)
                Spacer()
                if case .ok(let plan?, _) = account.state {
                    Text(plan)
                        .font(Theme.small)
                        .foregroundStyle(Theme.textDim)
                        .padding(.horizontal, 7).padding(.vertical, 1)
                        .overlay(Capsule().stroke(Theme.line))
                }
            }
            .padding(.bottom, 9)

            switch account.state {
            case .loading:
                Text("Loading …").font(Theme.label).foregroundStyle(Theme.textDim)
            case .balance(let amount, let unit, let usd, let low):
                HStack(alignment: .firstTextBaseline) {
                    Text("Balance").font(Theme.label).foregroundStyle(Theme.textDim)
                    Spacer()
                    Text("\(amount.formatted(.number.precision(.fractionLength(0)).locale(Locale(identifier: "en_US")))) \(unit)")
                        .font(Theme.amount)
                        .foregroundStyle(low ? Theme.warning : Theme.text)
                        .contentTransition(.numericText(value: amount))
                }
                if let usd {
                    Text("about \(usd.formatted(.currency(code: "USD").locale(Locale(identifier: "en_US"))))")
                        .font(Theme.small)
                        .foregroundStyle(Theme.textDim)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.top, 2)
                }
            case .notSetUp:
                EmptyView()
            case .problem(let text), .signedOut(let text):
                Text(text).font(Theme.label).foregroundStyle(Theme.textDim)
                    .fixedSize(horizontal: false, vertical: true)
            case .ok(_, let windows):
                if windows.isEmpty {
                    Text("No limit reported.").font(Theme.label).foregroundStyle(Theme.textDim)
                }
                ForEach(Array(windows.enumerated()), id: \.element.id) { i, w in
                    LimitRow(window: w, color: account.kind.color, shown: shown, delay: delay + Double(i) * 0.05)
                        .padding(.top, i == 0 ? 0 : 9)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 11)
        .padding(.bottom, 12)
        .background(Theme.cardFill, in: RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous).stroke(Theme.line))
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 6)
        .animation(Theme.barSpring.delay(delay), value: shown)
    }

    /// Short form for the forecast: "in 3 h", "tomorrow 2:00 PM", "Fri 6:00 PM".
    nonisolated static func short(_ date: Date) -> String {
        if date.timeIntervalSinceNow < 8 * 3600 { return relative(date) }
        let cal = Calendar.current
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US")
        f.dateFormat = cal.isDateInToday(date) ? "'today' h:mm a" : cal.isDateInTomorrow(date) ? "'tomorrow' h:mm a" : "EEE h:mm a"
        return f.string(from: date)
    }

    nonisolated static func relative(_ date: Date) -> String {
        // Under 8 hours a countdown reads better than a clock time.
        let left = date.timeIntervalSinceNow
        if left < 8 * 3600 {
            let h = Int(max(0, left) / 3600), m = Int(max(0, left).truncatingRemainder(dividingBy: 3600) / 60)
            if h == 0 { return "in \(max(1, m)) min" }
            return m == 0 ? "in \(h) h" : "in \(h) h \(m) min"
        }
        let cal = Calendar.current
        let time = DateFormatter()
        time.locale = Locale(identifier: "en_US")
        time.dateFormat = "h:mm a"
        let t = time.string(from: date)
        if cal.isDateInToday(date) { return "today \(t)" }
        if cal.isDateInTomorrow(date) { return "tomorrow \(t)" }
        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US")
        day.dateFormat = "EEE, MMM d"
        return "\(day.string(from: date)), \(t)"
    }
}

struct LimitRow: View {
    let window: LimitWindow
    let color: Color
    let shown: Bool
    let delay: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            bar
            if let at = window.resetsAt {
                let pace = window.pace()
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("Resets \(AccountCard.relative(at))")
                        Spacer(minLength: 4)
                        if pace == .enough { Text("will last") }
                    }
                    .foregroundStyle(Theme.textDim)
                    if case .emptyAt(let d)? = pace {
                        Text("At this pace, empty \(AccountCard.short(d))")
                            .foregroundStyle(Theme.warning)
                            .fontWeight(.semibold)
                    }
                }
                .font(Theme.small)
                .lineLimit(1)
                .padding(.leading, 64)
            }
        }
    }

    private var bar: some View {
        HStack(spacing: 10) {
            Text(window.label)
                .font(Theme.label)
                .foregroundStyle(Theme.textDim)
                .lineLimit(1)
                .frame(minWidth: 54, alignment: .leading)
                .fixedSize()
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.track)
                    Capsule()
                        .fill(color)
                        .frame(width: shown ? max(Theme.barHeight, geo.size.width * window.remaining) : 0)
                        .animation(Theme.barSpring.delay(delay + 0.08), value: shown)
                        .animation(Theme.barSpring, value: window.remaining)
                }
            }
            .frame(height: Theme.barHeight)
            Text("\(Int((window.remaining * 100).rounded())) %")
                .font(Theme.percent)
                .foregroundStyle(window.remaining < 0.15 ? Theme.warning : Theme.text)
                .lineLimit(1)
                .frame(width: 48, alignment: .trailing)
                .contentTransition(.numericText(value: window.remaining))
        }
    }
}

struct LogoTile: View {
    let kind: ProviderKind
    var body: some View {
        Group {
            if let img = kind.logo {
                Image(nsImage: img).resizable().interpolation(.high).scaledToFit()
            }
        }
        .frame(width: 14, height: 14)
        .frame(width: 22, height: 22)
        .background(Theme.logoTile, in: RoundedRectangle(cornerRadius: Theme.radiusLogo, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusLogo, style: .continuous).stroke(Theme.line))
    }
}
