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

    /// Mole-inspired pastel-jewel accent per tab.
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

enum MacHealthPalette {
    static let coral = Color(red: 0.96, green: 0.52, blue: 0.47)
    static let honey = Color(red: 0.96, green: 0.72, blue: 0.22)
    static let mint = AppTab.overview.accent
    static let lavender = AppTab.spaceMap.accent
    static let sky = AppTab.smartClean.accent
    static let rose = AppTab.vault.accent

    static func windowBackground(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.09, green: 0.10, blue: 0.14)   // #171923 Deep slate-indigo
            : Color(red: 0.97, green: 0.965, blue: 0.953) // #F7F6F3 Warm alabaster
    }

    static func cardFill(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.135, green: 0.145, blue: 0.21).opacity(0.72) // #222536
            : Color.white.opacity(0.92)
    }

    static func elevatedSubsurface(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.055)
            : Color.black.opacity(0.035)
    }

    static func cardBorder(for scheme: ColorScheme, accent: Color? = nil) -> Color {
        if let accent {
            return accent.opacity(scheme == .dark ? 0.24 : 0.18)
        }
        return scheme == .dark
            ? Color.white.opacity(0.09)
            : Color.black.opacity(0.06)
    }

    static func topSpecularStroke(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.14)
            : Color.white.opacity(0.85)
    }

    static func cardShadow(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.black.opacity(0.30)
            : Color.black.opacity(0.06)
    }

    static func pillBarFill(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.14, green: 0.16, blue: 0.23).opacity(0.88)
            : Color.white.opacity(0.94)
    }

    /// Returns a WCAG-AA darkened jewel ink in Light Mode, or the luminous pastel in Dark Mode.
    static func readableAccent(_ accent: Color, for scheme: ColorScheme) -> Color {
        guard scheme == .light else { return accent }
        switch accent {
        case mint:
            return Color(red: 0.05, green: 0.42, blue: 0.29) // #0D6B4A
        case lavender:
            return Color(red: 0.31, green: 0.20, blue: 0.70) // #4F33B3
        case sky:
            return Color(red: 0.03, green: 0.37, blue: 0.54) // #085E8A
        case rose:
            return Color(red: 0.62, green: 0.12, blue: 0.35) // #9E1F59
        case coral:
            return Color(red: 0.65, green: 0.20, blue: 0.16) // #A63329
        case honey:
            return Color(red: 0.54, green: 0.33, blue: 0.00) // #8A5400
        default:
            return TreemapPalette.darkInk
        }
    }
}

enum SunburstPalette {
    private static let baseColors: [Color] = [
        Color(red: 0.68, green: 0.57, blue: 0.98), // Lavender
        Color(red: 0.34, green: 0.75, blue: 0.97), // Sky
        Color(red: 0.98, green: 0.76, blue: 0.24), // Honey
        Color(red: 0.30, green: 0.85, blue: 0.64), // Mint
        Color(red: 0.96, green: 0.50, blue: 0.68), // Coral-Rose
        Color(red: 0.98, green: 0.61, blue: 0.42), // Peach
        Color(red: 0.54, green: 0.83, blue: 0.99), // Ice
        Color(red: 0.78, green: 0.71, blue: 0.99), // Lilac
    ]

    static func color(at index: Int, depth: Int) -> Color {
        let base = baseColors[abs(index) % baseColors.count]
        switch depth {
        case 0: return base
        case 1: return base.opacity(0.80)
        default: return base.opacity(0.60)
        }
    }

    static var otherSlice: Color {
        Color.secondary.opacity(0.30)
    }
}

enum TreemapPalette {
    static let darkInk = Color(red: 0.08, green: 0.086, blue: 0.133) // #141622

    private static let pastelColors: [Color] = [
        Color(red: 0.72, green: 0.64, blue: 0.98), // #B8A4FA Lavender
        Color(red: 0.47, green: 0.78, blue: 0.98), // #78C7FA Sky
        Color(red: 0.97, green: 0.79, blue: 0.42), // #F8C96B Honey-Amber
        Color(red: 0.45, green: 0.87, blue: 0.70), // #72DFB2 Mint
        Color(red: 0.98, green: 0.66, blue: 0.52), // #FBA884 Peach
        Color(red: 0.96, green: 0.56, blue: 0.71), // #F68FB4 Rose
        Color(red: 0.66, green: 0.74, blue: 0.80), // #A8BCCB Slate-Blue
        Color(red: 0.79, green: 0.71, blue: 0.98), // #C9B6FB Lilac
    ]

    static func color(at index: Int) -> Color {
        pastelColors[abs(index) % pastelColors.count]
    }

    static func otherColor(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.60, green: 0.64, blue: 0.71)
            : Color(red: 0.78, green: 0.81, blue: 0.85)
    }
}

struct FrostedCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    var accent: Color?
    var padding: CGFloat = 18
    var cornerRadius: CGFloat = 18

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(MacHealthPalette.cardFill(for: scheme))
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill((accent ?? .clear).opacity(scheme == .dark ? 0.05 : 0.035))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                MacHealthPalette.topSpecularStroke(for: scheme),
                                MacHealthPalette.cardBorder(for: scheme, accent: accent),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(
                color: MacHealthPalette.cardShadow(for: scheme),
                radius: scheme == .dark ? 14 : 10,
                x: 0,
                y: 4
            )
    }
}

struct SoftPastelButtonStyle: ButtonStyle {
    let accent: Color
    var fullWidth: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        SoftPastelButtonBody(
            configuration: configuration,
            accent: accent,
            fullWidth: fullWidth
        )
    }
}

private struct SoftPastelButtonBody: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    let configuration: ButtonStyle.Configuration
    let accent: Color
    let fullWidth: Bool

    var body: some View {
        configuration.label
            .font(.callout.weight(.semibold))
            .foregroundStyle(textColor)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(
                Capsule()
                    .fill(accent.opacity(fillOpacity))
                    .overlay(
                        Capsule()
                            .strokeBorder(accent.opacity(borderOpacity), lineWidth: 1)
                    )
            )
            .contentShape(Capsule())
            .shadow(
                color: isHovered && isEnabled
                    ? accent.opacity(scheme == .dark ? 0.32 : 0.22)
                    : .clear,
                radius: 8,
                y: 2
            )
            .scaleEffect(configuration.isPressed ? 0.97 : (isHovered && isEnabled ? 1.025 : 1.0))
            .opacity(isEnabled ? 1.0 : 0.45)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.15), value: isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
    }

    private var textColor: Color {
        scheme == .dark
            ? .white.opacity(0.95)
            : MacHealthPalette.readableAccent(accent, for: scheme)
    }

    private var fillOpacity: Double {
        let base = scheme == .dark ? 0.26 : 0.16
        if configuration.isPressed { return base + 0.14 }
        if isHovered && isEnabled { return base + 0.10 }
        return base
    }

    private var borderOpacity: Double {
        let base = scheme == .dark ? 0.36 : 0.25
        if isHovered && isEnabled { return min(0.85, base + 0.25) }
        return base
    }
}

struct HoverScaleModifier: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false
    var scale: CGFloat = 1.03

    func body(content: Content) -> some View {
        content
            .scaleEffect(isHovered && isEnabled ? scale : 1.0)
            .brightness(isHovered && isEnabled ? 0.04 : 0)
            .animation(.easeOut(duration: 0.14), value: isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
    }
}

extension View {
    func frostedCard(accent: Color? = nil, padding: CGFloat = 18, cornerRadius: CGFloat = 18) -> some View {
        modifier(FrostedCardModifier(accent: accent, padding: padding, cornerRadius: cornerRadius))
    }

    func hoverScale(_ scale: CGFloat = 1.03) -> some View {
        modifier(HoverScaleModifier(scale: scale))
    }
}
