import SwiftUI
import AppKit

/// Global appearance preference: follow macOS or force light/dark.
enum AppearanceMode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return "Sistema"
        case .light: return "Claro"
        case .dark: return "Oscuro"
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

enum NexusTheme: String, CaseIterable, Identifiable {
    case liquidGlass
    case minimalist
    case material3
    case storem
    case techNeon

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .liquidGlass: return "Liquid Glass"
        case .minimalist: return "Minimalista"
        case .material3: return "Material 3 Expressive"
        case .storem: return "Storem"
        case .techNeon: return "Tech Neon"
        }
    }

    var spec: ThemeSpec {
        switch self {
        case .liquidGlass: return LiquidGlassTheme.spec
        case .minimalist: return MinimalistTheme.spec
        case .material3: return Material3Theme.spec
        case .storem: return StoremTheme.spec
        case .techNeon: return TechNeonTheme.spec
        }
    }
}

/// Visual specification consumed by every view. Each theme file
/// (Views/Themes/*) provides one of these.
struct ThemeSpec {
    var background: Color
    var backgroundBlur: Bool

    var cardBackground: Color
    /// Cards get an .ultraThinMaterial base under the tint (real glass).
    var cardMaterial: Bool
    var cardBorder: Color
    var cardBorderWidth: CGFloat

    var accent: Color
    var accentSecondary: Color

    var textPrimary: Color
    var textSecondary: Color

    var titleFontDesign: Font.Design
    var bodyFontDesign: Font.Design

    var cornerRadius: CGFloat
    /// Material 3 uses varying "organic" radii per card; other themes
    /// repeat a single value.
    var cardRadii: [CGFloat]

    var glow: Bool
    var expressiveShadows: Bool
    var pulseAnimations: Bool
    /// nil = the theme adapts to the system/user appearance; a value forces
    /// that scheme (identity themes like Storem or Tech Neon).
    var forcedScheme: ColorScheme?

    func titleFont(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: titleFontDesign)
    }

    func bodyFont(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: bodyFontDesign)
    }

    func radius(for index: Int) -> CGFloat {
        guard !cardRadii.isEmpty else { return cornerRadius }
        return cardRadii[index % cardRadii.count]
    }
}

/// Applies a forced color scheme only when the theme demands one;
/// otherwise the view follows the window's (system) appearance.
struct ThemeSchemeModifier: ViewModifier {
    let scheme: ColorScheme?

    func body(content: Content) -> some View {
        if let scheme {
            content.environment(\.colorScheme, scheme)
        } else {
            content
        }
    }
}

extension Color {
    /// A color that resolves differently under light and dark appearance.
    static func dynamic(light: Color, dark: Color) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(isDark ? dark : light)
        })
    }

    /// Creates a color from "#RGB", "#RRGGBB" or "#RRGGBBAA".
    init(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        if value.count == 3 {
            value = value.map { "\($0)\($0)" }.joined()
        }
        var rgb: UInt64 = 0
        Scanner(string: value).scanHexInt64(&rgb)
        let r, g, b, a: Double
        if value.count == 8 {
            r = Double((rgb & 0xFF00_0000) >> 24) / 255
            g = Double((rgb & 0x00FF_0000) >> 16) / 255
            b = Double((rgb & 0x0000_FF00) >> 8) / 255
            a = Double(rgb & 0x0000_00FF) / 255
        } else {
            r = Double((rgb & 0xFF0000) >> 16) / 255
            g = Double((rgb & 0x00FF00) >> 8) / 255
            b = Double(rgb & 0x0000FF) / 255
            a = 1
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    /// "#RRGGBB" representation, used to persist colors picked with `ColorPicker`.
    var hexString: String {
        let resolved = NSColor(self).usingColorSpace(.sRGB) ?? NSColor(self)
        let r = Int(round(resolved.redComponent * 255))
        let g = Int(round(resolved.greenComponent * 255))
        let b = Int(round(resolved.blueComponent * 255))
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    /// Black or white, whichever reads better on top of this color.
    var contrastingTextColor: Color {
        let resolved = NSColor(self).usingColorSpace(.sRGB) ?? NSColor(self)
        let luminance = 0.299 * resolved.redComponent
            + 0.587 * resolved.greenComponent
            + 0.114 * resolved.blueComponent
        return luminance > 0.6 ? .black : .white
    }
}
