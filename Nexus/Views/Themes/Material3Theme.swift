import SwiftUI

/// TEMA 3 — Material 3 Expressive: "midnight teal" glass. Fondo Midnight
/// Navy casi negro, capas de vidrio translúcido teñidas de Ocean Teal,
/// acentos Cyan Glow con brillo ambiental, formas orgánicas de radios
/// generosos y variables. Siempre oscuro (es la identidad del estilo).
/// Paleta: #0A0F1A · #0D5B63 · #00E6F0 · #7EF7E6 · #E6F1F3 · #070B12
enum Material3Theme {
    static let spec = ThemeSpec(
        background: Color(hex: "#0A0F1A").opacity(0.92),
        backgroundBlur: true,
        cardBackground: Color(hex: "#0D5B63").opacity(0.22),
        cardMaterial: true,
        cardBorder: Color(hex: "#7EF7E6").opacity(0.22),
        cardBorderWidth: 1,
        accent: Color(hex: "#00E6F0"),
        accentSecondary: Color(hex: "#7EF7E6"),
        textPrimary: Color(hex: "#E6F1F3"),
        textSecondary: Color(hex: "#E6F1F3").opacity(0.55),
        titleFontDesign: .default,
        bodyFontDesign: .default,
        cornerRadius: 24,
        cardRadii: [28, 20, 24, 32, 16],
        glow: true,
        expressiveShadows: false,
        pulseAnimations: false,
        forcedScheme: .dark
    )
}
