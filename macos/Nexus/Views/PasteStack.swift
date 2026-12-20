import SwiftUI
import AppKit
import Combine

/// Nexus Stack (⇧⌘C): collection session. It opens EMPTY; everything the
/// user copies with ⌘C while it is open gets added to the stack. Each real
/// paste (⌘V in any app) consumes the next item, and once every collected
/// item has been pasted the panel closes itself. The window floats above
/// everything while active. The ↑↓ button flips FIFO/LIFO.
struct PasteStackView: View {
    weak var panel: FloatingPanel?

    @EnvironmentObject private var themeManager: ThemeManager
    @State private var stack: [ClipItem] = []
    @State private var selectedHash: String?
    @State private var reversed = false
    @State private var hasCollected = false
    @State private var localMonitor: Any?
    @State private var globalMonitor: Any?
    /// Global key monitors only deliver events when Accessibility is
    /// granted; without it we cannot see the user's ⌘V.
    @State private var axTrusted = true

    private let trustRecheck = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    init(panel: FloatingPanel?) {
        self.panel = panel
    }

    var body: some View {
        let spec = themeManager.spec
        VStack(spacing: 10) {
            TrafficLightButtons(panel: panel) { close() }
                .frame(maxWidth: .infinity, alignment: .leading)
                // Overlay the existing top chrome instead of adding a layout
                // row. Stack rows remain independent clip drag sources.
                .overlay(alignment: .trailing) {
                    WindowDragHandle()
                        .frame(width: 180, height: 18)
                }
            header(spec: spec)

            if !axTrusted {
                permissionBanner(spec: spec)
            }

            if stack.isEmpty {
                emptyState(spec: spec)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(Array(orderedStack.enumerated()), id: \.element.contentHash) { index, item in
                            row(item, position: index + 1, spec: spec)
                        }
                    }
                }
            }

            Label("⌘C añade · ⌘V pega y consume · al vaciarse se cierra",
                  systemImage: "info.circle")
                .font(spec.bodyFont(10))
                .foregroundStyle(spec.textSecondary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .frame(minWidth: 260, idealWidth: 300, maxWidth: .infinity,
               minHeight: 300, idealHeight: 400, maxHeight: .infinity)
        .background(spec.backgroundBlur
                    ? AnyView(ZStack { VisualEffectBlur(); spec.background })
                    : AnyView(spec.background))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(spec.cardBorder, lineWidth: spec.cardBorderWidth)
        )
        .modifier(ThemeSchemeModifier(scheme: spec.forcedScheme))
        .onAppear {
            resetSession()
            installMonitors()
        }
        .onDisappear(perform: removeMonitors)
        .onReceive(NotificationCenter.default.publisher(for: .nexusStackOpened)) { _ in
            resetSession()
        }
        .onReceive(NotificationCenter.default.publisher(for: .nexusClipboardChanged)) { _ in
            collectLatestCopy()
        }
        .onReceive(trustRecheck) { _ in
            // The user may grant Accessibility while the stack is open;
            // monitors added while untrusted are dead, so reinstall.
            let trusted = PasteService.isAccessibilityTrusted
            if trusted != axTrusted {
                axTrusted = trusted
                if trusted { installMonitors() }
            }
        }
    }

    /// FIFO (default): items paste in the order they were copied.
    /// LIFO when reversed.
    private var orderedStack: [ClipItem] {
        reversed ? stack.reversed() : stack
    }

    @ViewBuilder
    private func header(spec: ThemeSpec) -> some View {
        HStack(spacing: 8) {
            Text("Nexus stack")
                .font(spec.titleFont(15))
                .foregroundStyle(spec.textPrimary)
            Spacer()
            Text("\(stack.count)")
                .font(spec.bodyFont(11, weight: .semibold))
                .foregroundStyle(spec.textSecondary)
            Button {
                reversed.toggle()
                armNextItem()
            } label: {
                // Points the way items get consumed: ↓ = se pega en el
                // orden en que copiaste (el más viejo primero); ↑ = lo
                // último que copiaste se pega primero. El número de cada
                // fila ya muestra el orden real, esta flecha solo lo invierte.
                Image(systemName: reversed ? "arrow.up" : "arrow.down")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(spec.accent)
                    .padding(6)
                    .background(Circle().fill(spec.accent.opacity(0.12)))
            }
            .buttonStyle(.plain)
            .help(reversed
                  ? "Se pega primero lo último que copiaste (toca para invertir)"
                  : "Se pega primero lo primero que copiaste (toca para invertir)")
        }
    }

    @ViewBuilder
    private func permissionBanner(spec: ThemeSpec) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Falta permiso de Accesibilidad", systemImage: "exclamationmark.triangle.fill")
                .font(spec.bodyFont(11, weight: .semibold))
                .foregroundStyle(.orange)
            Text("Sin él, macOS no deja que Nexus detecte tus ⌘V y el stack no puede avanzar al siguiente item.")
                .font(spec.bodyFont(10))
                .foregroundStyle(spec.textSecondary)
            Button("Abrir Privacidad y seguridad → Accesibilidad") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                    NSWorkspace.shared.open(url)
                }
            }
            .font(spec.bodyFont(10, weight: .semibold))
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.orange.opacity(0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color.orange.opacity(0.5), lineWidth: 1))
        )
    }

    @ViewBuilder
    private func emptyState(spec: ThemeSpec) -> some View {
        Spacer()
        VStack(spacing: 8) {
            Image(systemName: "square.stack.3d.up")
                .font(.system(size: 28))
                .foregroundStyle(spec.textSecondary)
            Text("Stack vacío")
                .font(spec.titleFont(13))
                .foregroundStyle(spec.textPrimary)
            Text("Copia lo que quieras con ⌘C\ny se irá añadiendo aquí")
                .font(spec.bodyFont(11))
                .foregroundStyle(spec.textSecondary)
                .multilineTextAlignment(.center)
        }
        Spacer()
    }

    @ViewBuilder
    private func row(_ item: ClipItem, position: Int, spec: ThemeSpec) -> some View {
        HStack(spacing: 8) {
            Text("\(position)")
                .font(spec.bodyFont(10, weight: .bold))
                .foregroundStyle(spec.accentSecondary)
                .frame(width: 16)
            Image(systemName: item.type.symbolName)
                .font(.system(size: 11))
                .foregroundStyle(spec.accent)
            Text(item.previewLine)
                .font(spec.bodyFont(12))
                .foregroundStyle(spec.textPrimary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(spec.cardBackground)
        )
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(spec.cardMaterial ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(.clear))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .stroke(selectedHash == item.contentHash || position == 1 ? spec.accent : spec.cardBorder.opacity(0.6),
                        lineWidth: spec.cardBorderWidth)
        )
        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .onTapGesture { selectedHash = item.contentHash }
        .onDrag { NexusDragPayload.provider(for: item) }
        .contextMenu {
            Button("Eliminar", role: .destructive) { delete(item) }
        }
    }

    // MARK: - Collection session

    /// Every ⇧⌘C starts a fresh, empty session.
    private func resetSession() {
        stack = []
        selectedHash = nil
        reversed = false
        hasCollected = false
        axTrusted = PasteService.isAccessibilityTrusted
        if !axTrusted {
            PasteService.requestAccessibilityPermission()
        }
    }

    /// A new clipboard capture happened; if the stack is open, add it.
    private func collectLatestCopy() {
        guard let panel, panel.isVisible else { return }
        guard let latest = StorageService.shared.recentItems(limit: 1).first else { return }
        guard !stack.contains(where: { $0.contentHash == latest.contentHash }) else { return }
        stack.append(latest)
        if selectedHash == nil { selectedHash = latest.contentHash }
        hasCollected = true
        // In FIFO mode the pasteboard must hold the OLDEST pending item,
        // not the one just copied.
        armNextItem()
    }

    /// Puts the next pending item on the pasteboard, ready for ⌘V.
    private func armNextItem() {
        guard let next = orderedStack.first else { return }
        PasteService.copyToPasteboard(next)
    }

    /// The user pasted (⌘V anywhere): drop the consumed item, arm the next
    /// one, and close the panel once everything collected was pasted.
    private func consumeAfterPaste() {
        guard hasCollected, !stack.isEmpty else { return }
        if reversed {
            stack.removeLast()
        } else {
            stack.removeFirst()
        }
        if stack.isEmpty {
            selectedHash = nil
            close()
        } else {
            // Small delay so the paste in flight reads the old contents
            // before we replace the pasteboard with the next item.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                selectedHash = orderedStack.first?.contentHash
                armNextItem()
            }
        }
    }

    private func delete(_ item: ClipItem) {
        let wasNext = orderedStack.first?.contentHash == item.contentHash
        StorageService.shared.delete(item)
        stack.removeAll { $0.contentHash == item.contentHash }
        selectedHash = orderedStack.first?.contentHash
        if wasNext { armNextItem() }
    }

    private func close() {
        panel?.orderOut(nil)
    }

    // MARK: - Event monitors

    private func installMonitors() {
        removeMonitors()
        // Pastes happen in other apps → global monitor (needs the same
        // Accessibility permission Nexus already uses to paste).
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { event in
            guard let panel, panel.isVisible else { return }
            guard !PasteService.recentlySynthesizedPaste else { return }
            if isPasteEvent(event) { consumeAfterPaste() }
        }
        // Escape / ⌘V inside Nexus itself.
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let panel, panel.isVisible else { return event }
            if event.keyCode == 53 { // Escape
                close()
                return nil
            }
            if event.keyCode == 51 || event.keyCode == 117 { // Delete / Forward Delete
                if let selectedHash,
                   let item = stack.first(where: { $0.contentHash == selectedHash }) {
                    delete(item)
                    return nil
                }
            }
            if isPasteEvent(event), !PasteService.recentlySynthesizedPaste {
                consumeAfterPaste()
                return event
            }
            return event
        }
    }

    private func isPasteEvent(_ event: NSEvent) -> Bool {
        event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command
            && event.charactersIgnoringModifiers?.lowercased() == "v"
    }

    private func removeMonitors() {
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        localMonitor = nil
        globalMonitor = nil
    }
}
