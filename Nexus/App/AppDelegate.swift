import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var mainPanel: FloatingPanel?
    private var stackPanel: FloatingPanel?
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        ThemeManager.shared.applyAppearance()

        StorageService.shared.cleanupExpired()
        ClipboardMonitor.shared.start()

        HotkeyManager.shared.onMainPanel = { [weak self] in self?.toggleMainPanel() }
        HotkeyManager.shared.onPasteStack = { [weak self] in self?.togglePasteStack() }
        HotkeyManager.shared.registerAll()

        setUpStatusItem()
    }

    // MARK: - Status item

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        // A plain white glyph on transparency marked as a template image:
        // AppKit recolors it automatically for light/dark menu bars and for
        // the highlighted (menu-open) state, so no manual appearance
        // swapping is needed — the standard macOS way to do this.
        if let image = NSImage(named: "NexusIcon-Menubar") {
            image.size = NSSize(width: 18, height: 18)
            image.isTemplate = true
            image.accessibilityDescription = "Nexus"
            item.button?.image = image
        }
        statusItem = item

        let menu = NSMenu()
        menu.addItem(withTitle: "Abrir Nexus", action: #selector(openMainPanel), keyEquivalent: "")
        menu.addItem(withTitle: "Nexus stack", action: #selector(openPasteStack), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Ajustes…", action: #selector(openSettings), keyEquivalent: ",")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Salir de Nexus", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        for menuItem in menu.items { menuItem.target = self }
        menu.items.last?.target = nil
        item.menu = menu
    }

    @objc private func openMainPanel() { toggleMainPanel() }
    @objc private func openPasteStack() { togglePasteStack() }

    // MARK: - Panels

    func toggleMainPanel() {
        if let panel = mainPanel, panel.isVisible {
            panel.orderOut(nil)
            return
        }
        if mainPanel == nil {
            let panel = FloatingPanel(
                size: NSSize(width: 600, height: 800),
                minimumSize: NSSize(width: 520, height: 480),
                autosaveName: "NexusMainPanel")
            let view = MainPanelView(panel: panel)
                .environmentObject(ThemeManager.shared)
            panel.contentView = NSHostingView(rootView: view)
            mainPanel = panel
        }
        mainPanel?.showCentered()
    }

    func togglePasteStack() {
        if let panel = stackPanel, panel.isVisible {
            panel.orderOut(nil)
            return
        }
        if stackPanel == nil {
            let panel = FloatingPanel(
                size: NSSize(width: 300, height: 400),
                minimumSize: NSSize(width: 260, height: 300),
                autosaveName: "NexusStackPanel")
            // The stack shelf stays above every other window while active.
            panel.level = .statusBar
            let view = PasteStackView(panel: panel)
                .environmentObject(ThemeManager.shared)
            panel.contentView = NSHostingView(rootView: view)
            stackPanel = panel
        }
        // Each open starts a fresh, empty collection session.
        NotificationCenter.default.post(name: .nexusStackOpened, object: nil)
        stackPanel?.showAtTrailingEdge()
    }

    @objc func openSettings() {
        if settingsWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 480, height: 560),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false)
            window.title = "Ajustes de Nexus"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(
                rootView: SettingsView().environmentObject(ThemeManager.shared))
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        ClipboardMonitor.shared.stop()
        StorageService.shared.save()
    }
}
