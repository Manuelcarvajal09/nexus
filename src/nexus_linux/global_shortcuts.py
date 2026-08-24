"""Registers global shortcuts via KDE's kglobalaccel over D-Bus.

This is the correct mechanism on Plasma/Wayland: raw X11 key grabs (what most
non-KDE-aware libraries fall back to) never see key events on a Wayland
session. kglobalaccel is a system service every KDE session runs; apps
register named actions with it and it dispatches back over D-Bus when the
shortcut fires -- identical under X11 and Wayland.

The exact call sequence below was reverse-verified against the live service
on Erwin with `busctl --user introspect org.kde.kglobalaccel /kglobalaccel`
and `/component/<id>` (2026-08-23) -- see MIGRATION_LINUX.md. Three things a
naive implementation gets wrong:
  1. Component ids become D-Bus object path segments, which reject '-'; we
     use '_' only.
  2. setShortcut lives on /kglobalaccel itself (signature `as ai u -> ai`,
     taking Qt key ints from QKeySequence), not a "setShortcut" method on
     the per-component object -- that object only exposes
     globalShortcutPressed/Released/Repeated and introspection helpers.
  3. QDBusInterface.call() auto-marshals a Python int list as `av`
     (QVariant array) and a plain int as `i`, not the `ai`/`u` this method
     requires -- PySide6 gives no clean way to force those types on a
     generic .call(), so we shell out to `busctl` (already proven against
     the live service) for the two typed calls instead of fighting the
     marshaller.
"""

import logging
import subprocess

from PySide6.QtCore import QObject, Signal, Slot, SLOT
from PySide6.QtDBus import QDBusConnection, QDBusInterface
from PySide6.QtGui import QKeySequence

COMPONENT = "nexus_linux"
COMPONENT_FRIENDLY = "Nexus Linux"

log = logging.getLogger("nexus.shortcuts")


def _busctl_call(*args: str) -> subprocess.CompletedProcess:
    return subprocess.run(
        ["busctl", "--user", "call", "org.kde.kglobalaccel", "/kglobalaccel",
         "org.kde.KGlobalAccel", *args],
        capture_output=True, text=True, timeout=5,
    )


class GlobalShortcuts(QObject):
    triggered = Signal(str)  # action_id

    def __init__(self, parent=None):
        super().__init__(parent)
        self._bus = QDBusConnection.sessionBus()
        self._available = self._bus.isConnected()
        if self._available:
            probe = QDBusInterface(
                "org.kde.kglobalaccel", "/kglobalaccel", "org.kde.KGlobalAccel", self._bus
            )
            self._available = probe.isValid()

    def register(self, action_id: str, display_name: str, key_sequence: str) -> bool:
        """key_sequence e.g. 'Meta+Shift+V'. Returns True if the shortcut is
        now live (registered AND bound to a key)."""
        if not self._available:
            return False

        seq = QKeySequence(key_sequence)
        if seq.isEmpty():
            log.warning("Secuencia de teclas inválida: %s", key_sequence)
            return False
        key_ints = [str(seq[i].toCombined()) for i in range(seq.count())]

        reply = _busctl_call("doRegister", "as", "4", COMPONENT, action_id,
                              COMPONENT_FRIENDLY, display_name)
        if reply.returncode != 0:
            log.warning("doRegister falló: %s", reply.stderr.strip())
            return False

        set_reply = _busctl_call(
            "setShortcut", "asaiu", "4", COMPONENT, action_id, COMPONENT_FRIENDLY, display_name,
            str(len(key_ints)), *key_ints, "0",
        )
        if set_reply.returncode != 0:
            log.warning("setShortcut falló: %s", set_reply.stderr.strip())
            return False

        component_path = f"/component/{COMPONENT}"
        connected = self._bus.connect(
            "org.kde.kglobalaccel",
            component_path,
            "org.kde.kglobalaccel.Component",
            "globalShortcutPressed",
            self,
            SLOT("on_shortcut_pressed(QString,QString,qlonglong)"),
        )
        if not connected:
            log.warning("No se pudo conectar a globalShortcutPressed en %s", component_path)
            return False

        return True

    @Slot(str, str, "qlonglong")
    def on_shortcut_pressed(self, component: str, action_id: str, timestamp) -> None:
        self.triggered.emit(action_id)

    def is_available(self) -> bool:
        return self._available
