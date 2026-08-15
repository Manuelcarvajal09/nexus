import AppKit
import Carbon.HIToolbox

/// A user-configurable global shortcut, stored in UserDefaults as
/// keyCode + Carbon modifier flags.
struct Hotkey: Codable, Equatable {
    var keyCode: UInt32
    var carbonModifiers: UInt32

    static let defaultMainPanel = Hotkey(
        keyCode: UInt32(kVK_ANSI_V), carbonModifiers: UInt32(cmdKey | shiftKey))
    static let defaultPasteStack = Hotkey(
        keyCode: UInt32(kVK_ANSI_C), carbonModifiers: UInt32(cmdKey | shiftKey))

    static func fromEvent(_ event: NSEvent) -> Hotkey {
        var carbon: UInt32 = 0
        let flags = event.modifierFlags
        if flags.contains(.command) { carbon |= UInt32(cmdKey) }
        if flags.contains(.shift) { carbon |= UInt32(shiftKey) }
        if flags.contains(.option) { carbon |= UInt32(optionKey) }
        if flags.contains(.control) { carbon |= UInt32(controlKey) }
        return Hotkey(keyCode: UInt32(event.keyCode), carbonModifiers: carbon)
    }

    var displayString: String {
        var parts = ""
        if carbonModifiers & UInt32(controlKey) != 0 { parts += "⌃" }
        if carbonModifiers & UInt32(optionKey) != 0 { parts += "⌥" }
        if carbonModifiers & UInt32(shiftKey) != 0 { parts += "⇧" }
        if carbonModifiers & UInt32(cmdKey) != 0 { parts += "⌘" }
        return parts + Self.keyName(for: keyCode)
    }

    static func keyName(for keyCode: UInt32) -> String {
        let special: [UInt32: String] = [
            UInt32(kVK_Return): "↩", UInt32(kVK_Space): "Space",
            UInt32(kVK_Escape): "⎋", UInt32(kVK_Delete): "⌫",
            UInt32(kVK_Tab): "⇥", UInt32(kVK_UpArrow): "↑",
            UInt32(kVK_DownArrow): "↓", UInt32(kVK_LeftArrow): "←",
            UInt32(kVK_RightArrow): "→"
        ]
        if let name = special[keyCode] { return name }

        guard let layout = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let layoutData = TISGetInputSourceProperty(layout, kTISPropertyUnicodeKeyLayoutData)
        else { return "key\(keyCode)" }
        let data = unsafeBitCast(layoutData, to: CFData.self) as Data
        return data.withUnsafeBytes { rawBuffer -> String in
            guard let keyboardLayout = rawBuffer.bindMemory(to: UCKeyboardLayout.self).baseAddress
            else { return "key\(keyCode)" }
            var deadKeyState: UInt32 = 0
            var chars = [UniChar](repeating: 0, count: 4)
            var length = 0
            let error = UCKeyTranslate(
                keyboardLayout, UInt16(keyCode), UInt16(kUCKeyActionDisplay), 0,
                UInt32(LMGetKbdType()), UInt32(kUCKeyTranslateNoDeadKeysBit),
                &deadKeyState, chars.count, &length, &chars)
            guard error == noErr, length > 0 else { return "key\(keyCode)" }
            return String(utf16CodeUnits: chars, count: length).uppercased()
        }
    }
}

/// Registers global hotkeys with Carbon (no external dependencies) and
/// dispatches them to closures.
@MainActor
final class HotkeyManager {
    static let shared = HotkeyManager()

    enum Action: UInt32 {
        case mainPanel = 1
        case pasteStack = 2
    }

    var onMainPanel: (() -> Void)?
    var onPasteStack: (() -> Void)?

    private var hotKeyRefs: [EventHotKeyRef?] = []
    private var eventHandlerRef: EventHandlerRef?

    private init() {}

    var mainPanelHotkey: Hotkey {
        get { load(key: Constants.DefaultsKeys.hotkeyMainPanel) ?? .defaultMainPanel }
        set { store(newValue, key: Constants.DefaultsKeys.hotkeyMainPanel); registerAll() }
    }

    var pasteStackHotkey: Hotkey {
        get { load(key: Constants.DefaultsKeys.hotkeyPasteStack) ?? .defaultPasteStack }
        set { store(newValue, key: Constants.DefaultsKeys.hotkeyPasteStack); registerAll() }
    }

    private func load(key: String) -> Hotkey? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(Hotkey.self, from: data)
    }

    private func store(_ hotkey: Hotkey, key: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(hotkey), forKey: key)
    }

    func registerAll() {
        unregisterAll()
        installHandlerIfNeeded()
        register(hotkey: mainPanelHotkey, action: .mainPanel)
        register(hotkey: pasteStackHotkey, action: .pasteStack)
    }

    private func register(hotkey: Hotkey, action: Action) {
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(
            signature: OSType(0x4E585553), // "NXUS"
            id: action.rawValue)
        RegisterEventHotKey(
            hotkey.keyCode, hotkey.carbonModifiers, hotKeyID,
            GetApplicationEventTarget(), 0, &ref)
        hotKeyRefs.append(ref)
    }

    private func unregisterAll() {
        for ref in hotKeyRefs {
            if let ref { UnregisterEventHotKey(ref) }
        }
        hotKeyRefs.removeAll()
    }

    private func installHandlerIfNeeded() {
        guard eventHandlerRef == nil else { return }
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, _ -> OSStatus in
                var hotKeyID = EventHotKeyID()
                GetEventParameter(
                    event, EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID), nil,
                    MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
                Task { @MainActor in
                    HotkeyManager.shared.dispatch(id: hotKeyID.id)
                }
                return noErr
            },
            1, &eventType, nil, &eventHandlerRef)
    }

    private func dispatch(id: UInt32) {
        switch Action(rawValue: id) {
        case .mainPanel: onMainPanel?()
        case .pasteStack: onPasteStack?()
        case nil: break
        }
    }
}
