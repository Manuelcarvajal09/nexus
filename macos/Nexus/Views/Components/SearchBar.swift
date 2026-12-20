import SwiftUI

struct SearchBar: View {
    @Binding var text: String
    @EnvironmentObject private var themeManager: ThemeManager
    @FocusState private var focused: Bool

    var body: some View {
        let spec = themeManager.spec
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(spec.textSecondary)
            TextField("Buscar en el historial…", text: $text)
                .textFieldStyle(.plain)
                .font(spec.bodyFont(14))
                .foregroundStyle(spec.textPrimary)
                .focused($focused)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(spec.textSecondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: spec.cornerRadius, style: .continuous)
                .fill(spec.cardBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: spec.cornerRadius, style: .continuous)
                        .stroke(focused ? spec.accent.opacity(0.7) : spec.cardBorder,
                                lineWidth: focused ? 1.5 : spec.cardBorderWidth)
                )
        )
        .background(
            RoundedRectangle(cornerRadius: spec.cornerRadius, style: .continuous)
                .fill(spec.cardMaterial ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(.clear))
        )
        .animation(.easeOut(duration: 0.12), value: focused)
        .onAppear { focused = true }
    }
}
