import SwiftUI

/// TEMA 1 — Liquid Glass: el vidrio real de macOS (estilo Control Center).
/// Fondo desenfocado del escritorio, tarjetas de material translúcido con
/// borde blanco luminoso y acento azul del sistema. Se adapta a claro/oscuro.
enum LiquidGlassTheme {
    static let spec = ThemeSpec(
        background: Color.dynamic(
            light: Color.white.opacity(0.14),
            dark: Color.white.opacity(0.03)),
        backgroundBlur: true,
        cardBackground: Color.dynamic(
            light: Color.white.opacity(0.32),
            dark: Color.white.opacity(0.07)),
        cardMaterial: true,
        cardBorder: Color.dynamic(
            light: Color.white.opacity(0.75),
            dark: Color.white.opacity(0.18)),
        cardBorderWidth: 1,
        accent: Color(nsColor: .controlAccentColor),
        accentSecondary: Color.dynamic(
            light: Color(hex: "#0A66D0"),
            dark: Color(hex: "#66B2FF")),
        textPrimary: .primary,
        textSecondary: .secondary,
        titleFontDesign: .default,
        bodyFontDesign: .default,
        cornerRadius: 22,
        cardRadii: [22],
        glow: false,
        expressiveShadows: false,
        pulseAnimations: false,
        forcedScheme: nil
    )
}
