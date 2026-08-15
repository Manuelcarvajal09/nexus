import SwiftUI
import UniformTypeIdentifiers

struct ClipItemCard: View {
    let item: ClipItem
    let index: Int
    let isSelected: Bool
    var pinboards: [Pinboard]
    var onPaste: () -> Void
    var onTogglePin: (Pinboard) -> Void
    var onUnpinAll: () -> Void
    var onDelete: () -> Void

    @EnvironmentObject private var themeManager: ThemeManager
    @State private var pulsing = false
    @State private var isHovering = false
    @State private var showingTitleEditor = false
    @State private var titleDraft = ""
    @State private var showingContentEditor = false
    @State private var contentDraft = ""

    /// When the copied text is a hex color code, the actual `Color` it
    /// represents — the card tints itself with it instead of the theme fill.
    private var swatchColor: Color? {
        item.normalizedHex.map { Color(hex: $0) }
    }

    var body: some View {
        let spec = themeManager.spec
        let radius = spec.radius(for: index)
        let swatch = swatchColor

        VStack(alignment: .leading, spacing: 8) {
            header(spec: spec, swatch: swatch)
            preview(spec: spec)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                // Scoped to just the preview area (not the whole card) so it
                // doesn't sit on top of the header's pin menu: a drag
                // recognizer covering a Menu/NSPopUpButton wins the mouse-down
                // over the menu's own click handling, making it unpressable.
                .onDrag { NSItemProvider(object: item.contentHash as NSString) }
            footer(spec: spec, swatch: swatch)
        }
        .padding(12)
        .frame(height: 170)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(swatch ?? spec.cardBackground)
        )
        .background(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(swatch == nil && spec.cardMaterial ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(.clear))
        )
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .stroke(
                    isSelected ? spec.accent : (isHovering ? spec.accent.opacity(0.5) : spec.cardBorder),
                    lineWidth: isSelected ? spec.cardBorderWidth + 1 : spec.cardBorderWidth)
        )
        .shadow(
            color: shadowColor(spec: spec),
            radius: spec.glow ? (pulsing ? 10 : 5) : (spec.expressiveShadows ? 8 : (isHovering ? 6 : 0)),
            y: spec.expressiveShadows ? 4 : 0)
        .scaleEffect(isHovering ? 1.012 : 1)
        .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) { isHovering = hovering }
        }
        .onTapGesture(count: 2) { onPaste() }
        .contextMenu { contextMenuContent }
        .popover(isPresented: $showingTitleEditor) {
            TitleEditorPopover(text: $titleDraft) {
                item.customTitle = titleDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? nil : titleDraft
                StorageService.shared.save()
                showingTitleEditor = false
            }
        }
        .popover(isPresented: $showingContentEditor) {
            ContentEditorPopover(text: $contentDraft) {
                StorageService.shared.updateText(item, newText: contentDraft)
                showingContentEditor = false
            }
        }
        .onAppear {
            if spec.pulseAnimations {
                withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                    pulsing = true
                }
            }
        }
        .animation(spec.expressiveShadows ? .spring(duration: 0.35) : .default, value: isSelected)
    }

    private func shadowColor(spec: ThemeSpec) -> Color {
        if spec.glow { return spec.accent.opacity(isSelected ? 0.7 : 0.35) }
        if spec.expressiveShadows { return spec.accent.opacity(0.25) }
        return .clear
    }

    @ViewBuilder
    private func header(spec: ThemeSpec, swatch: Color?) -> some View {
        let labelColor = swatch?.contrastingTextColor.opacity(0.75) ?? spec.textSecondary
        HStack(spacing: 6) {
            Image(systemName: item.type.symbolName)
                .font(.system(size: 11))
                .foregroundStyle(swatch?.contrastingTextColor ?? spec.accent)
            Text(item.customTitle?.isEmpty == false ? item.customTitle! : item.type.displayName)
                .font(spec.bodyFont(11, weight: .medium))
                .foregroundStyle(labelColor)
                .lineLimit(1)
            Spacer()
            if index < 9 {
                Text("⌘\(index + 1)")
                    .font(spec.bodyFont(10, weight: .semibold))
                    .foregroundStyle(swatch?.contrastingTextColor ?? spec.accentSecondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(
                        Capsule().stroke((swatch?.contrastingTextColor ?? spec.accentSecondary).opacity(0.6), lineWidth: 0.75))
            }
            pinMenu(spec: spec, swatch: swatch)
        }
    }

    @ViewBuilder
    private func pinMenu(spec: ThemeSpec, swatch: Color?) -> some View {
        Menu {
            pinboardToggleButtons
        } label: {
            Image(systemName: item.isPinned ? "pin.fill" : "pin")
                .font(.system(size: 11))
                .foregroundStyle(item.isPinned ? (swatch?.contrastingTextColor ?? spec.accent) : (swatch?.contrastingTextColor.opacity(0.75) ?? spec.textSecondary))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(pinHelpText)
    }

    private var pinHelpText: String {
        guard item.isPinned else { return "Añadir a pinboard" }
        let names = pinboards.filter { item.isPinned(to: $0) }.map(\.displayName)
        return "En pinboard: \(names.joined(separator: ", "))"
    }

    /// Shared list of "toggle membership in this board" buttons, used by
    /// both the header pin menu and the right-click "Guardar en pinboard"
    /// submenu — checking several adds the item to all of them.
    @ViewBuilder
    private var pinboardToggleButtons: some View {
        if pinboards.isEmpty {
            Text("Crea un pinboard en la barra lateral")
        } else {
            ForEach(pinboards) { board in
                Button {
                    onTogglePin(board)
                } label: {
                    if item.isPinned(to: board) {
                        Label(board.displayName, systemImage: "checkmark")
                    } else {
                        Text(board.displayName)
                    }
                }
            }
            if item.isPinned {
                Divider()
                Button("Quitar de todos los pinboards") { onUnpinAll() }
            }
        }
    }

    @ViewBuilder
    private func preview(spec: ThemeSpec) -> some View {
        if let hex = item.normalizedHex, let swatch = swatchColor {
            VStack {
                Spacer(minLength: 0)
                Text(hex)
                    .font(.system(size: 17, weight: .bold, design: .monospaced))
                    .foregroundStyle(swatch.contrastingTextColor)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            switch item.type {
            case .image:
                if let nsImage = NSImage(clipItem: item) {
                    Image(nsImage: nsImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else {
                    Image(systemName: "photo")
                        .font(.system(size: 32))
                        .foregroundStyle(spec.textSecondary)
                }
            case .url:
                if item.linkTitle != nil || item.linkImageData != nil {
                    linkPreview(spec: spec)
                } else {
                    Text(item.textContent ?? "")
                        .font(spec.bodyFont(13))
                        .foregroundStyle(spec.accent)
                        .underline()
                        .lineLimit(4)
                }
            case .file:
                VStack(alignment: .leading, spacing: 3) {
                    ForEach((item.textContent ?? "").components(separatedBy: .newlines).prefix(4),
                            id: \.self) { path in
                        Label((path as NSString).lastPathComponent, systemImage: "doc")
                            .font(spec.bodyFont(12))
                            .foregroundStyle(spec.textPrimary)
                            .lineLimit(1)
                    }
                }
            case .text:
                Text(item.textContent ?? "")
                    .font(spec.bodyFont(13))
                    .foregroundStyle(spec.textPrimary)
                    .lineLimit(6)
            }
        }
    }

    /// WhatsApp-style link card: thumbnail, title, description and domain.
    @ViewBuilder
    private func linkPreview(spec: ThemeSpec) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let data = item.linkImageData, let nsImage = NSImage(data: data) {
                Image(nsImage: nsImage)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(maxWidth: .infinity, maxHeight: 64)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            Text(item.linkTitle ?? item.textContent ?? "")
                .font(spec.bodyFont(12, weight: .semibold))
                .foregroundStyle(spec.textPrimary)
                .lineLimit(2)
            if let description = item.linkDescription, !description.isEmpty {
                Text(description)
                    .font(spec.bodyFont(10))
                    .foregroundStyle(spec.textSecondary)
                    .lineLimit(2)
            }
            Text(URL(string: item.textContent ?? "")?.host ?? item.textContent ?? "")
                .font(spec.bodyFont(9, weight: .medium))
                .foregroundStyle(spec.accentSecondary)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private func footer(spec: ThemeSpec, swatch: Color?) -> some View {
        let color = swatch?.contrastingTextColor.opacity(0.75) ?? spec.textSecondary
        HStack {
            if let app = item.sourceAppName {
                Text(app)
                    .font(spec.bodyFont(10))
                    .foregroundStyle(color)
                    .lineLimit(1)
            }
            Spacer()
            Text(item.createdAt.relativeDescription)
                .font(spec.bodyFont(10))
                .foregroundStyle(color)
        }
    }

    @ViewBuilder
    private var contextMenuContent: some View {
        Button("Pegar") { onPaste() }
        Button("Copiar al portapapeles") { PasteService.copyToPasteboard(item) }
        Divider()
        Button("Título…") {
            titleDraft = item.customTitle ?? ""
            showingTitleEditor = true
        }
        if item.type == .text || item.type == .url {
            Button("Editar contenido…") {
                contentDraft = item.textContent ?? ""
                showingContentEditor = true
            }
        }
        Divider()
        Menu("Guardar en pinboard") {
            pinboardToggleButtons
        }
        Divider()
        Button("Eliminar", role: .destructive) { onDelete() }
    }
}

/// Small popover to set or clear the custom label shown in the card header.
private struct TitleEditorPopover: View {
    @Binding var text: String
    var onSave: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Título").font(.headline)
            TextField("Título del item", text: $text)
                .textFieldStyle(.roundedBorder)
                .frame(width: 220)
            HStack {
                Spacer()
                Button("Guardar", action: onSave)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
    }
}

/// Popover to edit the raw copied text/URL; saving rehashes the item so
/// dedup keeps matching future copies of the new content.
private struct ContentEditorPopover: View {
    @Binding var text: String
    var onSave: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Editar contenido").font(.headline)
            TextEditor(text: $text)
                .font(.system(.body, design: .monospaced))
                .frame(width: 320, height: 180)
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(Color.secondary.opacity(0.3)))
            HStack {
                Spacer()
                Button("Guardar", action: onSave)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
    }
}
