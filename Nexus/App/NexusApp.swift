import AppKit

/// Entry point. Nexus is a menu bar utility (no Dock icon), so the whole
/// lifecycle is AppKit-driven; every window hosts SwiftUI content.
@main
struct NexusApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
