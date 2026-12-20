import SwiftUI
import AppKit
import Combine

final class ThemeManager: ObservableObject {
    static let shared = ThemeManager()

    @Published var current: NexusTheme {
        didSet {
            UserDefaults.standard.set(current.rawValue, forKey: Constants.DefaultsKeys.theme)
        }
    }

    /// Sistema / Claro / Oscuro. Applied app-wide so blurs, materials and
    /// dynamic colors all follow the same appearance.
    @Published var appearanceMode: AppearanceMode {
        didSet {
            UserDefaults.standard.set(
                appearanceMode.rawValue, forKey: Constants.DefaultsKeys.appearance)
            applyAppearance()
        }
    }

    var spec: ThemeSpec { current.spec }

    func applyAppearance() {
        NSApp.appearance = appearanceMode.nsAppearance
    }

    private init() {
        let defaults = UserDefaults.standard
        let storedTheme = defaults.string(forKey: Constants.DefaultsKeys.theme)
        current = storedTheme.flatMap(NexusTheme.init(rawValue:)) ?? .liquidGlass
        let storedMode = defaults.string(forKey: Constants.DefaultsKeys.appearance)
        appearanceMode = storedMode.flatMap(AppearanceMode.init(rawValue:)) ?? .system
    }
}
