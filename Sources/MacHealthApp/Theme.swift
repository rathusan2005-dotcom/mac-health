import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case overview
    case spaceMap
    case smartClean
    case vault

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "Overview"
        case .spaceMap: return "Space Map"
        case .smartClean: return "Smart Clean"
        case .vault: return "Vault"
        }
    }

    var icon: String {
        switch self {
        case .overview: return "heart.text.square.fill"
        case .spaceMap: return "chart.pie.fill"
        case .smartClean: return "sparkles"
        case .vault: return "lock.shield.fill"
        }
    }

    /// Subtle Mole-inspired pastel-jewel accent per tab.
    var accent: Color {
        switch self {
        case .overview: return Color(red: 0.20, green: 0.83, blue: 0.60)   // Mint
        case .spaceMap: return Color(red: 0.65, green: 0.55, blue: 0.98)   // Lavender
        case .smartClean: return Color(red: 0.22, green: 0.74, blue: 0.97) // Sky
        case .vault: return Color(red: 0.96, green: 0.45, blue: 0.71)      // Rose
        }
    }

    var ambientTint: Color {
        accent.opacity(0.08)
    }
}

enum SunburstPalette {
    private static let baseColors: [Color] = [
        Color(red: 0.65, green: 0.55, blue: 0.98), // Lavender
        Color(red: 0.22, green: 0.74, blue: 0.97), // Sky
        Color(red: 0.98, green: 0.75, blue: 0.15), // Honey
        Color(red: 0.20, green: 0.83, blue: 0.60), // Mint
        Color(red: 0.96, green: 0.45, blue: 0.71), // Rose
        Color(red: 0.98, green: 0.57, blue: 0.36), // Peach
        Color(red: 0.49, green: 0.83, blue: 0.99), // Ice
        Color(red: 0.77, green: 0.71, blue: 0.99), // Lilac
    ]

    static func color(at index: Int, depth: Int) -> Color {
        let base = baseColors[abs(index) % baseColors.count]
        switch depth {
        case 0: return base
        case 1: return base.opacity(0.78)
        default: return base.opacity(0.58)
        }
    }

    static var otherSlice: Color {
        Color.secondary.opacity(0.28)
    }
}

struct FrostedCardModifier: ViewModifier {
    var accent: Color?
    var padding: CGFloat = 18

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill((accent ?? .clear).opacity(0.035))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        (accent ?? Color.primary).opacity(accent == nil ? 0.08 : 0.16),
                        lineWidth: 1
                    )
            )
    }
}

extension View {
    func frostedCard(accent: Color? = nil, padding: CGFloat = 18) -> some View {
        modifier(FrostedCardModifier(accent: accent, padding: padding))
    }
}
