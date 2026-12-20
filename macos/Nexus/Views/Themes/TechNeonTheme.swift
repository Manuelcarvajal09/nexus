import SwiftUI

/// TEMA 5 — Tech Neon: dark navy con cian/verde/púrpura neón,
/// monospace para datos y bordes con glow pulsante.
enum TechNeonTheme {
    static let spec = ThemeSpec(
        background: Color(hex: "#0A0E27"),
        backgroundBlur: false,
        cardBackground: Color(hex: "#101540"),
        cardMaterial: false,
        cardBorder: Color(hex: "#00FFFF").opacity(0.6),
        cardBorderWidth: 1,
        accent: Color(hex: "#00FFFF"),
        accentSecondary: Color(hex: "#FF00FF"),
        textPrimary: Color(hex: "#D9FDFF"),
        textSecondary: Color(hex: "#00FF00").opacity(0.75),
        titleFontDesign: .monospaced,
        bodyFontDesign: .monospaced,
        cornerRadius: 6,
        cardRadii: [6],
        glow: true,
        expressiveShadows: false,
        pulseAnimations: true,
        forcedScheme: .dark
    )
}
