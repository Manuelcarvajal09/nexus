"""Mirrors Nexus's ClipboardMonitor: observes clipboard changes, captures
files, images, URLs, or text in that priority order, skips its own writes.

Qt6's QClipboard on the Wayland/KDE platform plugin is backed by the
wlr-data-control / KDE clipboard protocols, so dataChanged() fires natively
here -- no polling loop is needed the way NSPasteboard.changeCount required
one on macOS. We still keep a low-frequency safety-net timer in case a signal
is ever missed (matches the spirit of Nexus's 0.5s poll without paying its cost)."""

from PySide6.QtCore import QObject, QTimer, Signal
from PySide6.QtGui import QClipboard
from PySide6.QtWidgets import QApplication

from .storage import StorageService

SAFETY_POLL_MS = 2000


class ClipboardMonitor(QObject):
    captured = Signal(object)  # emits ClipItem

    def __init__(self, storage: StorageService, parent=None):
        super().__init__(parent)
        self._storage = storage
        self._clipboard: QClipboard = QApplication.clipboard()
        self._suppress_next = False
        self._last_hash = None

        self._clipboard.dataChanged.connect(self._on_clipboard_changed)

        self._safety_timer = QTimer(self)
        self._safety_timer.timeout.connect(self._on_clipboard_changed)
        self._safety_timer.start(SAFETY_POLL_MS)

    def suppress_next_change(self) -> None:
        """Call before Nexus itself writes to the clipboard (e.g. re-arming a
        Stack item), so that write isn't captured as a new history entry."""
        self._suppress_next = True

    def _on_clipboard_changed(self) -> None:
        if self._suppress_next:
            self._suppress_next = False
            return

        mime = self._clipboard.mimeData()
        if mime is None:
            return

        item = None
        if mime.hasUrls():
            urls = mime.urls()
            local_files = [u.toLocalFile() for u in urls if u.isLocalFile()]
            if local_files:
                item = self._storage.capture(kind="file", file_path=local_files[0])
            elif urls:
                item = self._storage.capture(kind="url", text_content=urls[0].toString())
        elif mime.hasImage():
            image = self._clipboard.image()
            if not image.isNull():
                from PySide6.QtCore import QBuffer, QIODevice

                buf = QBuffer()
                buf.open(QIODevice.OpenModeFlag.WriteOnly)
                image.save(buf, "PNG")
                item = self._storage.capture(kind="image", image_data=bytes(buf.data()))
        elif mime.hasText():
            text = mime.text()
            if text.strip():
                item = self._storage.capture(kind="text", text_content=text)

        if item is not None and item.content_hash != self._last_hash:
            self._last_hash = item.content_hash
            self.captured.emit(item)
