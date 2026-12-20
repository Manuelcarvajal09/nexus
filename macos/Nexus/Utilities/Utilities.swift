import AppKit
import SwiftUI
import CryptoKit
import UniformTypeIdentifiers

// MARK: - Content hashing

/// SHA256 hashing shared by capture (dedup) and content edits (rehashing
/// after the user changes an item's text).
enum ContentHasher {
    static func sha256(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func sha256(of string: String) -> String {
        sha256(of: Data(string.utf8))
    }
}

// MARK: - Drag and drop

enum NexusDragPayload {
    /// Internal representation used only when a card is dropped onto a Nexus
    /// pinboard. External targets receive one of the native representations
    /// registered by `provider(for:)`, never this database hash.
    static let clipHashType = UTType(exportedAs: "mx.com.storem.nexus.clip-hash")

    static func provider(for item: ClipItem) -> NSItemProvider {
        let provider: NSItemProvider

        switch item.type {
        case .text:
            provider = NSItemProvider(object: (item.textContent ?? "") as NSString)
        case .url:
            let url = URL(string: item.textContent ?? "")
            provider = url.map { NSItemProvider(object: $0 as NSURL) }
                ?? NSItemProvider(object: (item.textContent ?? "") as NSString)
            // URL-aware destinations receive a URL; text-only destinations can
            // still request the original URL string.
            provider.registerObject((item.textContent ?? "") as NSString, visibility: .all)
        case .image:
            provider = NSItemProvider()
            if let data = item.imageData {
                provider.registerDataRepresentation(
                    forTypeIdentifier: UTType.png.identifier, visibility: .all
                ) { completion in
                    completion(data, nil)
                    return nil
                }
            }
        case .file:
            let paths = (item.textContent ?? "")
                .components(separatedBy: .newlines)
                .filter { !$0.isEmpty }
            if let path = paths.first {
                provider = NSItemProvider(object: NSURL(fileURLWithPath: path))
            } else {
                provider = NSItemProvider()
            }
        }

        provider.registerDataRepresentation(
            forTypeIdentifier: clipHashType.identifier, visibility: .ownProcess
        ) { completion in
            completion(Data(item.contentHash.utf8), nil)
            return nil
        }
        return provider
    }
}

// MARK: - Floating panel

/// Borderless non-activating panel: it takes keyboard input without
/// activating Nexus, so the previously active app stays frontmost and
/// receives the synthetic ⌘V when pasting. Traffic-light buttons are drawn
/// in SwiftUI (see `TrafficLightButtons`) rather than using a real title
/// bar — a transparent native title bar left a visible seam where its own
/// (unblurred) backing showed through above Nexus's blurred card.
final class FloatingPanel: NSPanel {
    var onClose: (() -> Void)?
    private var hasPlacedFrame = false

    init(size: NSSize, minimumSize: NSSize, autosaveName: String) {
        super.init(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel, .resizable],
            backing: .buffered,
            defer: false)
        isFloatingPanel = true
        level = .floating
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isMovable = true
        isMovableByWindowBackground = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        animationBehavior = .utilityWindow
        minSize = minimumSize
        // Restore the user's last size/position; otherwise the caller's
        // default placement applies on first show.
        hasPlacedFrame = setFrameUsingName(autosaveName)
        setFrameAutosaveName(autosaveName)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        orderOut(nil)
        onClose?()
    }

    // Fallback for Escape when no local monitor consumed it.
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            orderOut(nil)
            onClose?()
            return
        }
        super.keyDown(with: event)
    }

    func showCentered() {
        show { visible in
            NSPoint(x: visible.midX - frame.width / 2,
                    y: visible.midY - frame.height / 2)
        }
    }

    /// Shelf position near the right edge of the screen (Nexus Stack).
    func showAtTrailingEdge() {
        show { visible in
            NSPoint(x: visible.maxX - frame.width - 24,
                    y: visible.midY - frame.height / 2)
        }
    }

    private func show(defaultOrigin: (NSRect) -> NSPoint) {
        if !hasPlacedFrame, let screen = NSScreen.main {
            setFrameOrigin(defaultOrigin(screen.visibleFrame))
            hasPlacedFrame = true
        }
        makeKeyAndOrderFront(nil)
    }
}

/// Transparent AppKit title-bar substitute for borderless SwiftUI panels.
/// It is intentionally used only in each panel's top chrome, leaving cards
/// free to handle click, context menu, deletion, and outgoing clip drags.
struct WindowDragHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> WindowDragHandleView {
        WindowDragHandleView()
    }

    func updateNSView(_ nsView: WindowDragHandleView, context: Context) {}
}

final class WindowDragHandleView: NSView {
    override var mouseDownCanMoveWindow: Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }
}

// MARK: - Paste service

@MainActor
enum PasteService {
    /// Timestamp of the last ⌘V Nexus synthesized itself. The Nexus Stack
    /// ignores paste events near this instant so pastes triggered from the
    /// main panel don't consume stack items.
    private(set) static var lastSyntheticPasteAt = Date.distantPast

    static var recentlySynthesizedPaste: Bool {
        Date().timeIntervalSince(lastSyntheticPasteAt) < 0.5
    }

    /// Writes the item to the pasteboard and synthesizes ⌘V in the
    /// frontmost app. Falls back to copy-only when Accessibility permission
    /// has not been granted.
    static func paste(_ item: ClipItem) {
        copyToPasteboard(item)
        sendPasteKeystroke()
    }

    static func copyToPasteboard(_ item: ClipItem) {
        ClipboardMonitor.shared.suppressNextChange()
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        switch item.type {
        case .image:
            if let data = item.imageData {
                pasteboard.setData(data, forType: .png)
            }
        case .file:
            let urls = (item.textContent ?? "")
                .components(separatedBy: .newlines)
                .filter { !$0.isEmpty }
                .map { NSURL(fileURLWithPath: $0) }
            if !urls.isEmpty {
                pasteboard.writeObjects(urls)
            }
        case .text, .url:
            pasteboard.setString(item.textContent ?? "", forType: .string)
        }
        ClipboardMonitor.shared.suppressNextChange()
    }

    static var isAccessibilityTrusted: Bool {
        AXIsProcessTrusted()
    }

    static func requestAccessibilityPermission() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }

    private static func sendPasteKeystroke() {
        guard isAccessibilityTrusted else {
            requestAccessibilityPermission()
            return
        }
        // Small delay so the panel has fully resigned key and the target
        // app is receiving events again.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            lastSyntheticPasteAt = Date()
            let source = CGEventSource(stateID: .combinedSessionState)
            let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: true) // V
            let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: false)
            keyDown?.flags = .maskCommand
            keyUp?.flags = .maskCommand
            keyDown?.post(tap: .cghidEventTap)
            keyUp?.post(tap: .cghidEventTap)
        }
    }
}

// MARK: - Helpers

extension Date {
    var relativeDescription: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter.localizedString(for: self, relativeTo: .now)
    }
}

extension NSImage {
    convenience init?(clipItem: ClipItem) {
        guard let data = clipItem.imageData else { return nil }
        self.init(data: data)
    }
}
