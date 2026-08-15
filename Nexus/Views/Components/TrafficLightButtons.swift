import SwiftUI
import AppKit

/// Hand-drawn red/yellow/green window buttons, styled after macOS's own.
/// Nexus's panels are borderless (no real title bar — see `FloatingPanel`),
/// so there are no native traffic lights; these live in the SwiftUI content
/// instead, sharing the same blurred background with no visual seam.
struct TrafficLightButtons: View {
    weak var panel: FloatingPanel?
    var onClose: () -> Void

    @State private var isHovering = false

    private static let red = Color(red: 1, green: 0.373, blue: 0.333)
    private static let yellow = Color(red: 1, green: 0.737, blue: 0.188)
    private static let green = Color(red: 0.157, green: 0.788, blue: 0.249)

    var body: some View {
        HStack(spacing: 8) {
            dot(color: Self.red, symbol: "xmark", help: "Cerrar (⎋)", action: onClose)
            dot(color: Self.yellow, symbol: "minus", help: "Minimizar") {
                panel?.miniaturize(nil)
            }
            dot(color: Self.green, symbol: "arrow.up.left.and.arrow.down.right", help: "Zoom") {
                panel?.zoom(nil)
            }
        }
        .onHover { isHovering = $0 }
    }

    @ViewBuilder
    private func dot(color: Color, symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Circle().fill(color).frame(width: 12, height: 12)
                Circle().stroke(.black.opacity(0.12), lineWidth: 0.5).frame(width: 12, height: 12)
                if isHovering {
                    Image(systemName: symbol)
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(.black.opacity(0.55))
                }
            }
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
