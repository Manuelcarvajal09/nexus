import SwiftUI

/// TEMA 2 — Minimalista: bordes sutiles, sin adornos. Se adapta a
/// claro (#F5F5F5) y oscuro (#1A1A1A).
enum MinimalistTheme {
    static let spec = ThemeSpec(
        background: Color.dynamic(
            light: Color(hex: "#F5F5F5"),
            dark: Color(hex: "#1A1A1A")),
        backgroundBlur: false,
        cardBackground: Color.dynamic(
            light: .white,
            dark: Color(hex: "#242424")),
        cardMaterial: false,
        cardBorder: Color.dynamic(
            light: Color(hex: "#D9D9D9"),
            dark: Color(hex: "#3A3A3A")),
        cardBorderWidth: 1,
        accent: Color.dynamic(
            light: Color(hex: "#333333"),
            dark: Color(hex: "#DDDDDD")),
        accentSecondary: Color.dynamic(
            light: Color(hex: "#666666"),
            dark: Color(hex: "#AAAAAA")),
        textPrimary: Color.dynamic(
            light: Color(hex: "#2B2B2B"),
            dark: Color(hex: "#EAEAEA")),
        textSecondary: Color.dynamic(
            light: Color(hex: "#8A8A8A"),
            dark: Color(hex: "#9A9A9A")),
        titleFontDesign: .default,
        bodyFontDesign: .default,
        cornerRadius: 8,
        cardRadii: [8],
        glow: false,
        expressiveShadows: false,
        pulseAnimations: false,
        forcedScheme: nil
    )
}
