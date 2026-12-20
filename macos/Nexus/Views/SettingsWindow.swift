import SwiftUI
import ServiceManagement

struct SettingsView: View {
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.colorScheme) private var colorScheme

    @AppStorage(Constants.DefaultsKeys.ignorePasswordManagers)
    private var ignorePasswordManagers = true
    @AppStorage(Constants.DefaultsKeys.launchAtLogin)
    private var launchAtLogin = false

    @State private var mainHotkey = HotkeyManager.shared.mainPanelHotkey
    @State private var stackHotkey = HotkeyManager.shared.pasteStackHotkey
    @State private var confirmingClear = false
    @State private var loginError: String?

    var body: some View {
        Form {
            Image(colorScheme == .dark ? "NexusWordmark-Light" : "NexusWordmark-Dark")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(height: 22)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.bottom, 4)
                .listRowInsets(EdgeInsets())

            Section("Apariencia") {
                Picker("Tema", selection: $themeManager.current) {
                    ForEach(NexusTheme.allCases) { theme in
                        Text(theme.displayName).tag(theme)
                    }
                }
                Picker("Modo", selection: $themeManager.appearanceMode) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                Text("Material 3, Storem y Tech Neon son siempre oscuros; el resto sigue el modo elegido.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ThemePreviewStrip()
            }

            Section("Atajos de teclado") {
                HotkeyRecorder(title: "Panel principal", hotkey: $mainHotkey) {
                    HotkeyManager.shared.mainPanelHotkey = $0
                }
                HotkeyRecorder(title: "Paste Stack", hotkey: $stackHotkey) {
                    HotkeyManager.shared.pasteStackHotkey = $0
                }
            }

            Section("Comportamiento") {
                Toggle("Abrir Nexus al iniciar sesión", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        updateLoginItem(enabled: enabled)
                    }
                if let loginError {
                    Text(loginError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                Toggle("Ignorar gestores de contraseñas", isOn: $ignorePasswordManagers)
                Text("No se guardará lo que copies desde 1Password, Bitwarden, LastPass, Dashlane, KeePassXC y similares.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Historial") {
                LabeledContent("Retención") {
                    Text("\(Constants.retentionDays) días (los pinboards son permanentes)")
                }
                Button("Vaciar historial…", role: .destructive) {
                    confirmingClear = true
                }
            }

            Section("Permisos") {
                LabeledContent("Accesibilidad") {
                    if PasteService.isAccessibilityTrusted {
                        Label("Concedido", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button("Solicitar permiso") {
                            PasteService.requestAccessibilityPermission()
                        }
                    }
                }
                Text("Necesario para pegar automáticamente en la app activa. Sin él, Nexus solo copia al portapapeles.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 440, idealWidth: 480, maxWidth: .infinity,
               minHeight: 480, idealHeight: 560, maxHeight: .infinity)
        .confirmationDialog(
            "¿Vaciar todo el historial?",
            isPresented: $confirmingClear) {
            Button("Vaciar (conservar pinboards)", role: .destructive) {
                StorageService.shared.clearHistory(includePinned: false)
            }
            Button("Vaciar todo, incluidos pinboards", role: .destructive) {
                StorageService.shared.clearHistory(includePinned: true)
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Esta acción no se puede deshacer.")
        }
    }

    private func updateLoginItem(enabled: Bool) {
        loginError = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            loginError = "No se pudo actualizar el arranque al login: \(error.localizedDescription)"
            launchAtLogin = !enabled
        }
    }
}

/// Small live preview of the selected theme.
private struct ThemePreviewStrip: View {
    @EnvironmentObject private var themeManager: ThemeManager

    var body: some View {
        let spec = themeManager.spec
        HStack(spacing: 8) {
            ForEach(0..<3, id: \.self) { index in
                RoundedRectangle(cornerRadius: spec.radius(for: index) / 2, style: .continuous)
                    .fill(spec.cardBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: spec.radius(for: index) / 2, style: .continuous)
                            .stroke(spec.cardBorder, lineWidth: spec.cardBorderWidth))
                    .overlay(
                        Text("Aa")
                            .font(spec.titleFont(13))
                            .foregroundStyle(spec.textPrimary))
                    .frame(height: 44)
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(spec.background))
    }
}

/// Click-to-record shortcut field.
struct HotkeyRecorder: View {
    let title: String
    @Binding var hotkey: Hotkey
    var onChange: (Hotkey) -> Void

    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        LabeledContent(title) {
            Button {
                recording ? stopRecording() : startRecording()
            } label: {
                Text(recording ? "Pulsa el atajo…" : hotkey.displayString)
                    .font(.system(.body, design: .monospaced))
                    .frame(minWidth: 110)
            }
        }
    }

    private func startRecording() {
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            defer { stopRecording() }
            if event.keyCode == 53 { return nil } // Escape cancels
            let modifiers: NSEvent.ModifierFlags = event.modifierFlags
                .intersection([.command, .shift, .option, .control])
            guard !modifiers.isEmpty else { return nil } // require a modifier
            let newHotkey = Hotkey.fromEvent(event)
            hotkey = newHotkey
            onChange(newHotkey)
            return nil
        }
    }

    private func stopRecording() {
        recording = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
