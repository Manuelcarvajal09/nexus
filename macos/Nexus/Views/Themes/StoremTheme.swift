import SwiftUI

/// TEMA 4 — Storem: Obsidian #080807 con acentos Champagne y Antique Gold.
/// Serif para títulos; el oro se limita a líneas finas y botones (≤10%).
enum StoremTheme {
    static let spec = ThemeSpec(
        background: Color(hex: "#080807"),
        backgroundBlur: false,
        cardBackground: Color(hex: "#121210"),
        cardMaterial: false,
        cardBorder: Color(hex: "#B8943C").opacity(0.45),
        cardBorderWidth: 0.75,
        accent: Color(hex: "#D8B273"),
        accentSecondary: Color(hex: "#B8943C"),
        textPrimary: Color(hex: "#EDE6D6"),
        textSecondary: Color(hex: "#9A917C"),
        titleFontDesign: .serif,
        bodyFontDesign: .default,
        cornerRadius: 10,
        cardRadii: [10],
        glow: false,
        expressiveShadows: false,
        pulseAnimations: false,
        forcedScheme: .dark
    )
}
