"""Entry point: tray icon (mirrors AppDelegate.setUpStatusItem), clipboard
monitor wiring, global shortcut, and retention cleanup timer (Nexus's
Constants.retentionDays = 30)."""

import logging
import sys
from pathlib import Path

from PySide6.QtCore import QTimer
from PySide6.QtGui import QIcon
from PySide6.QtWidgets import QApplication, QMenu, QSystemTrayIcon

from . import paths
from .clipboard_monitor import ClipboardMonitor
from .global_shortcuts import GlobalShortcuts
from .main_window import MainWindow
from .paste_service import PasteService
from .storage import StorageService

RETENTION_DAYS = 30
RESOURCES_DIR = Path(__file__).resolve().parent.parent.parent / "resources"


def _setup_logging() -> None:
    paths.ensure_dirs()
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s %(levelname)s %(name)s: %(message)s",
        handlers=[logging.FileHandler(paths.LOG_PATH), logging.StreamHandler(sys.stderr)],
    )


def main() -> int:
    _setup_logging()
    log = logging.getLogger("nexus")

    app = QApplication(sys.argv)
    app.setApplicationName("Nexus")
    app.setQuitOnLastWindowClosed(False)

    storage = StorageService()
    log.info("Storage abierto en %s", paths.DB_PATH)

    monitor = ClipboardMonitor(storage)
    paste_service = PasteService(on_write=monitor.suppress_next_change)
    window = MainWindow(storage, paste_service)

    tray_icon_path = RESOURCES_DIR / "nexus-tray.png"
    tray = QSystemTrayIcon(QIcon(str(tray_icon_path)))
    tray.setToolTip("Nexus")

    menu = QMenu()
    open_action = menu.addAction("Abrir Nexus")
    open_action.triggered.connect(window.show_and_focus)
    menu.addSeparator()
    quit_action = menu.addAction("Salir")
    quit_action.triggered.connect(app.quit)
    tray.setContextMenu(menu)
    tray.activated.connect(
        lambda reason: window.show_and_focus()
        if reason == QSystemTrayIcon.ActivationReason.Trigger
        else None
    )
    tray.show()

    def on_captured(item):
        log.info("Capturado clip #%s tipo=%s", item.id, item.kind)
        if window.isVisible():
            window.refresh()

    monitor.captured.connect(on_captured)

    shortcuts = GlobalShortcuts()
    if shortcuts.register("toggle-main-panel", "Abrir panel principal de Nexus", "Meta+Shift+V"):
        log.info("Atajo global registrado vía kglobalaccel: Meta+Shift+V")
        shortcuts.triggered.connect(
            lambda action_id: window.show_and_focus() if action_id == "toggle-main-panel" else None
        )
    else:
        log.warning(
            "kglobalaccel no disponible; el atajo global no quedó activo. "
            "Abre Nexus desde la bandeja del sistema mientras se resuelve (ver MIGRATION_LINUX.md)."
        )

    retention_timer = QTimer()
    retention_timer.timeout.connect(lambda: log.info(
        "Purga de retención: %s elementos eliminados", storage.purge_older_than(RETENTION_DAYS)
    ))
    retention_timer.start(6 * 60 * 60 * 1000)  # every 6h, same order of magnitude as a daily sweep

    log.info("Nexus Linux iniciado")
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
