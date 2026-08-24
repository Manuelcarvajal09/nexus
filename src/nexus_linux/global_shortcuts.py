"""Registers global shortcuts via KDE's kglobalaccel over D-Bus.

This is the correct mechanism on Plasma/Wayland: raw X11 key grabs
(what most non-KDE-aware libraries fall back to) don't see key events on a
Wayland session at all. kglobalaccel is a system service every KDE session
runs; apps register named actions and default key sequences with it, and it
dispatches back over D-Bus when the shortcut fires -- works identically under
X11 and Wayland.

Falls back to logging (shortcut inactive, documented in MIGRATION_LINUX.md)
if kglobalaccel isn't reachable, e.g. running outside a Plasma session.
"""

from PySide6.QtCore import QObject, Signal, Slot
from PySide6.QtDBus import QDBusConnection, QDBusInterface, QDBusReply

COMPONENT = "nexus-linux"


class GlobalShortcuts(QObject):
    triggered = Signal(str)  # action_id

    def __init__(self, parent=None):
        super().__init__(parent)
        self._bus = QDBusConnection.sessionBus()
        self._available = self._bus.isConnected()
        self._registered: dict[str, str] = {}

    def register(self, action_id: str, display_name: str, key_sequence: str) -> bool:
        """key_sequence e.g. 'Ctrl+Shift+C'."""
        if not self._available:
            return False

        kglobalaccel = QDBusInterface(
            "org.kde.kglobalaccel", "/kglobalaccel", "org.kde.KGlobalAccel", self._bus
        )
        if not kglobalaccel.isValid():
            self._available = False
            return False

        action_path_components = [COMPONENT, action_id, "Nexus Linux", display_name]
        reply = kglobalaccel.call("doRegister", action_path_components)
        QDBusReply(reply)  # kglobalaccel auto-registers on first setShortcut call in practice

        object_path = f"/component/{COMPONENT}"
        component_iface = QDBusInterface(
            "org.kde.kglobalaccel", object_path, "org.kde.kglobalaccel.Component", self._bus
        )
        if component_iface.isValid():
            component_iface.call(
                "setShortcut", action_path_components, [key_sequence], 1  # SetPresentational
            )

        signal_path = f"/component/{COMPONENT}"
        self._bus.connect(
            "org.kde.kglobalaccel",
            signal_path,
            "org.kde.kglobalaccel.Component",
            "globalShortcutPressed",
            self,
            "_on_shortcut_pressed(QString,QString,qlonglong)",
        )
        self._registered[action_id] = key_sequence
        return True

    @Slot(str, str, "qlonglong")
    def _on_shortcut_pressed(self, component: str, action_id: str, timestamp) -> None:
        self.triggered.emit(action_id)

    def is_available(self) -> bool:
        return self._available
