import Foundation

enum Constants {
    static let appName = "Nexus"
    static let bundleID = "mx.com.storem.nexus"
    static let retentionDays = 30
    static let pollInterval: TimeInterval = 0.5
    static let maxStackItems = 10
    static let pageSize = 40

    static var baseDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Documents/Nexus", isDirectory: true)
    }

    static var dataDirectory: URL {
        baseDirectory.appendingPathComponent("data", isDirectory: true)
    }

    enum DefaultsKeys {
        static let theme = "nexus.theme"
        static let appearance = "nexus.appearance"
        static let ignorePasswordManagers = "nexus.ignorePasswordManagers"
        static let launchAtLogin = "nexus.launchAtLogin"
        static let hotkeyMainPanel = "nexus.hotkey.mainPanel"
        static let hotkeyPasteStack = "nexus.hotkey.pasteStack"
    }

    /// Bundle IDs of well-known password managers whose copies are ignored
    /// when the corresponding setting is enabled.
    static let passwordManagerBundleIDs: Set<String> = [
        "com.1password.1password",
        "com.agilebits.onepassword7",
        "com.bitwarden.desktop",
        "com.lastpass.LastPass",
        "com.dashlane.Dashlane",
        "org.keepassxc.keepassxc",
        "com.mseates.Strongbox",
        "in.sinew.Enpass-Desktop",
        "com.apple.Passwords"
    ]
}

extension Notification.Name {
    static let nexusClipboardChanged = Notification.Name("nexusClipboardChanged")
    static let nexusHistoryCleared = Notification.Name("nexusHistoryCleared")
    /// Posted every time the Nexus Stack is shown: the view starts a fresh
    /// (empty) collection session.
    static let nexusStackOpened = Notification.Name("nexusStackOpened")
}
