import SwiftUI
import UniformTypeIdentifiers

struct PinboardSidebar: View {
    @Binding var selection: Pinboard?
    var pinboards: [Pinboard]
    var onChanged: () -> Void

    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.colorScheme) private var systemColorScheme

    @State private var editingBoard: Pinboard?

    init(selection: Binding<Pinboard?>, pinboards: [Pinboard], onChanged: @escaping () -> Void) {
        _selection = selection
        self.pinboards = pinboards
        self.onChanged = onChanged
    }

    var body: some View {
        let spec = themeManager.spec
        VStack(alignment: .leading, spacing: 4) {
            Image(wordmarkName(spec: spec))
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(height: 14)
                .padding(.bottom, 8)

            sidebarRow(spec: spec, title: "Historial", color: nil, emoji: nil,
                       isSelected: selection == nil) {
                selection = nil
            }
            .padding(.bottom, 6)

            HStack {
                Text("PINBOARDS")
                    .font(spec.bodyFont(10, weight: .semibold))
                    .foregroundStyle(spec.textSecondary)
                Spacer()
                Button {
                    createPinboard()
                } label: {
                    Image(systemName: "plus.circle")
                        .foregroundStyle(spec.accent)
                }
                .buttonStyle(.plain)
                .help("Nuevo pinboard")
            }
            .padding(.top, 4)

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(pinboards) { board in
                        boardRow(board, spec: spec)
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(width: 160)
    }

    @ViewBuilder
    private func boardRow(_ board: Pinboard, spec: ThemeSpec) -> some View {
        sidebarRow(spec: spec, title: board.name,
                   color: Color(hex: board.colorHex), emoji: board.emoji,
                   isSelected: selection === board) {
            selection = board
        }
        .onDrag {
            NSItemProvider(object: Self.reorderPrefix + board.objectID.uriRepresentation().absoluteString as NSString)
        }
        .onDrop(of: [NexusDragPayload.clipHashType, .plainText], isTargeted: nil) { providers in
            drop(providers: providers, on: board)
        }
        .contextMenu {
            Button("Editar…") { editingBoard = board }
            Divider()
            Button("Eliminar", role: .destructive) {
                if selection === board { selection = nil }
                StorageService.shared.deletePinboard(board)
                onChanged()
            }
        }
        // A popover (anchored to this row) behaves more reliably than a
        // .sheet inside Nexus's borderless, non-activating panels.
        .popover(isPresented: Binding(
            get: { editingBoard === board },
            set: { if !$0 { editingBoard = nil } }
        ), arrowEdge: .trailing) {
            PinboardEditorView(board: board, onSave: onChanged)
        }
    }

    private func sidebarRow(spec: ThemeSpec, title: String, color: Color?, emoji: String?,
                            isSelected: Bool, action: @escaping () -> Void) -> some View {
        SidebarRow(spec: spec, title: title, color: color, emoji: emoji,
                   isSelected: isSelected, action: action)
    }

    /// Themes like Storem/Tech Neon/Material 3 force a scheme regardless of
    /// the system; the wordmark needs to match whatever background is
    /// actually showing, not just the system's light/dark setting.
    private func wordmarkName(spec: ThemeSpec) -> String {
        let effective = spec.forcedScheme ?? systemColorScheme
        return effective == .dark ? "NexusWordmark-Light" : "NexusWordmark-Dark"
    }

    private func createPinboard() {
        let count = pinboards.count
        let color = Pinboard.availableColors[count % Pinboard.availableColors.count]
        let board = StorageService.shared.createPinboard(
            name: "Pinboard \(count + 1)", colorHex: color)
        onChanged()
        editingBoard = board
    }

    /// Prefix marking a dragged payload as "reorder this pinboard" rather
    /// than "pin this clip item here" — both are dropped as plain strings
    /// onto the same row, so the drop handler needs to tell them apart.
    private static let reorderPrefix = "nexus-pinboard-reorder:"

    private func drop(providers: [NSItemProvider], on board: Pinboard) -> Bool {
        guard let provider = providers.first else { return false }
        if provider.hasItemConformingToTypeIdentifier(NexusDragPayload.clipHashType.identifier) {
            provider.loadDataRepresentation(forTypeIdentifier: NexusDragPayload.clipHashType.identifier) { data, _ in
                guard let data, let hash = String(data: data, encoding: .utf8) else { return }
                Task { @MainActor in
                    guard let item = StorageService.shared.item(withHash: hash) else { return }
                    item.addPinboard(board)
                    StorageService.shared.save()
                    onChanged()
                }
            }
            return true
        }
        _ = provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let payload = object as? String else { return }
            Task { @MainActor in
                if payload.hasPrefix(Self.reorderPrefix) {
                    reorder(draggedURIString: String(payload.dropFirst(Self.reorderPrefix.count)), onto: board)
                }
            }
        }
        return true
    }

    private func reorder(draggedURIString: String, onto board: Pinboard) {
        let context = StorageService.shared.context
        guard let uri = URL(string: draggedURIString),
              let coordinator = context.persistentStoreCoordinator,
              let objectID = coordinator.managedObjectID(forURIRepresentation: uri),
              let dragged = try? context.existingObject(with: objectID) as? Pinboard,
              dragged !== board,
              let from = pinboards.firstIndex(where: { $0.objectID == dragged.objectID }),
              let to = pinboards.firstIndex(where: { $0.objectID == board.objectID })
        else { return }
        var reordered = pinboards
        reordered.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
        StorageService.shared.reorderPinboards(reordered)
        onChanged()
    }
}

/// A single sidebar entry ("Historial" or a pinboard) with a hover highlight.
private struct SidebarRow: View {
    let spec: ThemeSpec
    let title: String
    let color: Color?
    let emoji: String?
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let emoji, !emoji.isEmpty {
                    Text(emoji).font(.system(size: 11))
                } else if let color {
                    Circle().fill(color).frame(width: 8, height: 8)
                } else {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 10))
                        .foregroundStyle(spec.accent)
                }
                Text(title)
                    .font(spec.bodyFont(12, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? spec.textPrimary : spec.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isSelected ? spec.accent.opacity(0.15)
                          : (isHovering ? spec.accent.opacity(0.07) : .clear))
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.1)) { isHovering = hovering }
        }
    }
}

/// Popover used to rename a pinboard, give it an emoji, and pick its color.
/// Color selection is a fully custom swatch grid rather than SwiftUI's
/// `ColorPicker`: that control opens the system `NSColorPanel`, a separate
/// window that — inside a `.popover` anchored to one of Nexus's own
/// floating panels — dismissed the popover the instant it tried to appear.
private struct PinboardEditorView: View {
    private enum IconMode: String, CaseIterable, Identifiable {
        case emoji, color
        var id: String { rawValue }
        var label: String { self == .emoji ? "Emoji" : "Color" }
    }

    let board: Pinboard
    var onSave: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var emoji: String
    @State private var color: Color
    @State private var iconMode: IconMode

    init(board: Pinboard, onSave: @escaping () -> Void) {
        self.board = board
        self.onSave = onSave
        _name = State(initialValue: board.name)
        _emoji = State(initialValue: board.emoji ?? "")
        _color = State(initialValue: Color(hex: board.colorHex))
        _iconMode = State(initialValue: board.emoji?.isEmpty == false ? .emoji : .color)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Editar pinboard")
                .font(.headline)

            TextField("Nombre", text: $name)
                .textFieldStyle(.roundedBorder)

            VStack(alignment: .leading, spacing: 8) {
                Text("Ícono en la lista").font(.caption).foregroundStyle(.secondary)
                Picker("", selection: $iconMode) {
                    ForEach(IconMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                if iconMode == .emoji {
                    HStack(spacing: 8) {
                        TextField("🙂", text: $emoji)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 50)
                            .onChange(of: emoji) { _, newValue in
                                emoji = String(newValue.prefix(2))
                            }
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(Pinboard.suggestedEmoji, id: \.self) { candidate in
                                    Button(candidate) { emoji = candidate }
                                        .buttonStyle(.plain)
                                        .font(.system(size: 16))
                                        .padding(4)
                                        .background(
                                            Circle().fill(emoji == candidate
                                                          ? Color.accentColor.opacity(0.2) : .clear))
                                }
                            }
                        }
                    }
                } else {
                    ColorSwatchGrid(selection: $color)
                }
            }

            HStack {
                Spacer()
                Button("Cancelar") { dismiss() }
                Button("Guardar") {
                    if !name.isEmpty { board.name = name }
                    board.emoji = iconMode == .emoji && !emoji.isEmpty ? emoji : nil
                    board.colorHex = color.hexString
                    StorageService.shared.save()
                    onSave()
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 320)
    }
}

/// Self-contained color grid — no `NSColorPanel` involved, so it can't be
/// dismissed by the popover-vs-secondary-window conflict `ColorPicker` hit.
private struct ColorSwatchGrid: View {
    @Binding var selection: Color

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 6)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(Pinboard.availableColors, id: \.self) { hex in
                let swatch = Color(hex: hex)
                let isSelected = selection.hexString == hex
                Circle()
                    .fill(swatch)
                    .frame(width: 26, height: 26)
                    .overlay(Circle().stroke(.primary.opacity(0.15), lineWidth: 1))
                    .overlay(
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(swatch.contrastingTextColor)
                            .opacity(isSelected ? 1 : 0)
                    )
                    .contentShape(Circle())
                    .onTapGesture { selection = swatch }
            }
        }
    }
}
