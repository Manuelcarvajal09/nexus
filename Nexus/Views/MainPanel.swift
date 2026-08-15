import SwiftUI
import AppKit

/// Main panel (⇧⌘V): pinboard sidebar, live search, card grid with
/// infinite scroll. Enter pastes the selection into the active app and
/// ⌘1–9 paste directly by position.
struct MainPanelView: View {
    weak var panel: FloatingPanel?

    @EnvironmentObject private var themeManager: ThemeManager

    @State private var pinboards: [Pinboard] = []
    @State private var items: [ClipItem] = []
    @State private var searchText = ""
    @State private var selectedPinboard: Pinboard?
    @State private var selectedIndex = 0
    @State private var hasMore = true
    @State private var keyMonitor: Any?

    init(panel: FloatingPanel?) {
        self.panel = panel
    }

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        let spec = themeManager.spec
        VStack(spacing: 0) {
            TrafficLightButtons(panel: panel) { panel?.orderOut(nil) }
                .padding(.leading, 12)
                .padding(.top, 12)
                .padding(.bottom, 2)
                .frame(maxWidth: .infinity, alignment: .leading)
                // An overlay does not contribute to the VStack's height.
                // Keep it trailing so the traffic-light buttons win hit tests.
                .overlay(alignment: .trailing) {
                    WindowDragHandle()
                        .frame(width: 180, height: 18)
                }
            HStack(spacing: 0) {
                PinboardSidebar(selection: $selectedPinboard, pinboards: pinboards, onChanged: reload)
                Divider().overlay(spec.cardBorder.opacity(0.5))
                VStack(spacing: 12) {
                    header(spec: spec)
                    SearchBar(text: $searchText)
                    grid(spec: spec)
                }
                .padding(14)
            }
        }
        .frame(minWidth: 520, idealWidth: 600, maxWidth: .infinity,
               minHeight: 480, idealHeight: 800, maxHeight: .infinity)
        .background(panelBackground(spec: spec))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(spec.cardBorder, lineWidth: spec.cardBorderWidth)
        )
        .modifier(ThemeSchemeModifier(scheme: spec.forcedScheme))
        .onAppear {
            reload()
            installKeyMonitor()
        }
        .onDisappear(perform: removeKeyMonitor)
        .onChange(of: searchText) { reload() }
        .onChange(of: selectedPinboard) { reload() }
        .onReceive(NotificationCenter.default.publisher(for: .nexusClipboardChanged)) { _ in
            reload()
        }
        .onReceive(NotificationCenter.default.publisher(for: .nexusHistoryCleared)) { _ in
            reload()
        }
        .onReceive(NotificationCenter.default.publisher(
            for: NSWindow.didBecomeKeyNotification)) { note in
            if (note.object as? NSPanel) === panel { reload() }
        }
    }

    @ViewBuilder
    private func panelBackground(spec: ThemeSpec) -> some View {
        if spec.backgroundBlur {
            ZStack {
                VisualEffectBlur()
                spec.background
            }
        } else {
            spec.background
        }
    }

    @ViewBuilder
    private func header(spec: ThemeSpec) -> some View {
        HStack(spacing: 10) {
            Text(selectedPinboard?.displayName ?? "Historial")
                .font(spec.titleFont(20))
                .foregroundStyle(spec.textPrimary)
            Spacer()
            Text("↩ pegar · ⌘1–9 rápido · ⎋ cerrar")
                .font(spec.bodyFont(10))
                .foregroundStyle(spec.textSecondary)
        }
    }

    @ViewBuilder
    private func grid(spec: ThemeSpec) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(Array(items.enumerated()), id: \.element.contentHash) { index, item in
                        ClipItemCard(
                            item: item,
                            index: index,
                            isSelected: index == selectedIndex,
                            pinboards: pinboards,
                            onPaste: { paste(item) },
                            onTogglePin: { board in
                                item.togglePinboard(board)
                                StorageService.shared.save()
                                if selectedPinboard != nil { reload() }
                            },
                            onUnpinAll: {
                                item.pinboardIDs = nil
                                StorageService.shared.save()
                                if selectedPinboard != nil { reload() }
                            },
                            onDelete: {
                                StorageService.shared.delete(item)
                                reload()
                            })
                        .id(index)
                        .onAppear {
                            if index == items.count - 1 { loadMore() }
                        }
                    }
                }
                .padding(.bottom, 8)
            }
            .onChange(of: selectedIndex) {
                withAnimation { proxy.scrollTo(selectedIndex, anchor: .center) }
            }

            if items.isEmpty {
                emptyState(spec: spec)
            }
        }
    }

    @ViewBuilder
    private func emptyState(spec: ThemeSpec) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "square.on.square.dashed")
                .font(.system(size: 36))
                .foregroundStyle(spec.textSecondary)
            Text(searchText.isEmpty
                 ? "Copia algo para empezar"
                 : "Sin resultados para “\(searchText)”")
                .font(spec.bodyFont(13))
                .foregroundStyle(spec.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Data

    private func reload() {
        selectedIndex = 0
        pinboards = StorageService.shared.pinboards()
        items = StorageService.shared.items(
            search: searchText, pinboard: selectedPinboard,
            offset: 0, limit: Constants.pageSize)
        hasMore = items.count == Constants.pageSize
    }

    private func loadMore() {
        guard hasMore else { return }
        let next = StorageService.shared.items(
            search: searchText, pinboard: selectedPinboard,
            offset: items.count, limit: Constants.pageSize)
        hasMore = next.count == Constants.pageSize
        // Dedup defensively in case an item moved pages between fetches.
        let known = Set(items.map(\.contentHash))
        items.append(contentsOf: next.filter { !known.contains($0.contentHash) })
    }

    // MARK: - Actions

    private func paste(_ item: ClipItem) {
        panel?.orderOut(nil)
        PasteService.paste(item)
    }

    // MARK: - Keyboard

    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let panel, panel.isVisible, panel.isKeyWindow else { return event }
            return handleKey(event) ? nil : event
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }

    /// Returns true when the event was consumed.
    private func handleKey(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case 53: // Escape
            panel?.orderOut(nil)
            return true
        case 36, 76: // Return / Enter
            if selectedIndex < items.count {
                paste(items[selectedIndex])
            }
            return true
        case 126: // Up
            moveSelection(by: -2)
            return true
        case 125: // Down
            moveSelection(by: 2)
            return true
        case 123: // Left
            moveSelection(by: -1)
            return true
        case 124: // Right
            moveSelection(by: 1)
            return true
        default:
            break
        }

        // ⌘1–9 quick paste.
        if event.modifierFlags.contains(.command),
           let chars = event.charactersIgnoringModifiers,
           let digit = Int(chars), (1...9).contains(digit) {
            if digit - 1 < items.count {
                paste(items[digit - 1])
            }
            return true
        }
        return false
    }

    private func moveSelection(by delta: Int) {
        guard !items.isEmpty else { return }
        selectedIndex = min(max(selectedIndex + delta, 0), items.count - 1)
    }
}

/// NSVisualEffectView wrapper for the Liquid Glass blurred background.
struct VisualEffectBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.state = .active
        view.blendingMode = .behindWindow
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
