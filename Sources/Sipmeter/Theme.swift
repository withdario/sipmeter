import SwiftUI
import AppKit

/// All design values of the app. Views never hard-code colours or sizes.
enum Theme {
    // Colours: light and dark follow the Mac's appearance (see DESIGN.md)
    static let text = adaptive(light: (0.11, 0.10, 0.09, 1), dark: (0.96, 0.96, 0.97, 1))
    static let textDim = adaptive(light: (0.42, 0.40, 0.37, 1), dark: (0.60, 0.60, 0.64, 1))
    static let track = adaptive(light: (0.35, 0.30, 0.25, 0.12), dark: (1, 1, 1, 0.08))
    static let cardFill = adaptive(light: (1.0, 0.99, 0.97, 0.72), dark: (1, 1, 1, 0.035))
    static let line = adaptive(light: (0.35, 0.30, 0.25, 0.10), dark: (1, 1, 1, 0.07))
    static let warning = adaptive(light: (0.86, 0.12, 0.22, 1), dark: (1.0, 0.27, 0.35, 1))

    private static func adaptive(light: (Double, Double, Double, Double), dark: (Double, Double, Double, Double)) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let c = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: c.3)
        })
    }

    static let claude = Color(red: 1.00, green: 0.48, blue: 0.30)
    static let codex = Color(red: 0.30, green: 0.55, blue: 1.00)
    static let cursor = Color(red: 0.78, green: 0.42, blue: 1.00)
    static let antigravity = Color(red: 1.00, green: 0.76, blue: 0.20)
    static let opencode = Color(red: 1.00, green: 0.36, blue: 0.62)
    static let kie = Color(red: 0.13, green: 0.62, blue: 1.00)
    static let logoTile = Color.white

    // Sizes
    static let popoverWidth: CGFloat = 340
    static let radiusCard: CGFloat = 12
    static let radiusLogo: CGFloat = 6
    static let barHeight: CGFloat = 7
    static let space: CGFloat = 8
    static let pad: CGFloat = 14

    // Type
    static let title = Font.system(size: 15, weight: .semibold)
    static let name = Font.system(size: 13.5, weight: .semibold)
    static let label = Font.system(size: 11.5)
    static let small = Font.system(size: 11)
    static let percent = Font.system(size: 13, weight: .semibold).monospacedDigit()
    static let amount = Font.system(size: 15, weight: .semibold).monospacedDigit()

    // Motion
    static let barSpring = Animation.spring(response: 0.7, dampingFraction: 0.82)
    static let stagger: Double = 0.06
}
