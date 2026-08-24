"""Mirrors Nexus's PasteService: writes the chosen clip back to the system
clipboard, then optionally synthesizes Ctrl+V into the previously focused
window.

macOS used CGEvent to post a synthetic Cmd-V. On Wayland, apps cannot
synthesize input into other windows directly (that's a deliberate security
boundary of the compositor) -- the sanctioned way is a uinput-backed daemon.
We use ydotool, which talks to /dev/uinput via the ydotoold user service
(already enabled, no sudo required, see MIGRATION_LINUX.md)."""

import shutil
import subprocess
from typing import Optional

from PySide6.QtCore import QBuffer, QByteArray, QIODevice, QMimeData, QUrl
from PySide6.QtGui import QClipboard, QImage
from PySide6.QtWidgets import QApplication

from .storage import ClipItem

YDOTOOL_BIN = shutil.which("ydotool")


class PasteService:
    def __init__(self, on_write=None):
        """on_write: optional callback invoked right before writing to the
        clipboard, so callers can suppress the monitor from re-capturing it."""
        self._on_write = on_write

    def write_to_clipboard(self, item: ClipItem) -> None:
        clipboard: QClipboard = QApplication.clipboard()
        if self._on_write:
            self._on_write()

        mime = QMimeData()
        if item.kind == "text":
            mime.setText(item.text_content or "")
        elif item.kind == "url":
            mime.setText(item.text_content or "")
            mime.setUrls([QUrl(item.text_content or "")])
        elif item.kind == "image" and item.image_data:
            image = QImage()
            image.loadFromData(QByteArray(item.image_data), "PNG")
            mime.setImageData(image)
        elif item.kind == "file" and item.file_path:
            mime.setUrls([QUrl.fromLocalFile(item.file_path)])

        clipboard.setMimeData(mime)

    def synthetic_paste(self) -> bool:
        """Sends Ctrl+V via ydotool. Returns False if ydotool/ydotoold is
        unavailable so callers can fall back to 'paste it yourself'."""
        if not YDOTOOL_BIN:
            return False
        try:
            subprocess.run(
                [YDOTOOL_BIN, "key", "29:1", "47:1", "47:0", "29:0"],
                check=True,
                timeout=2,
                capture_output=True,
            )
            return True
        except (subprocess.CalledProcessError, subprocess.TimeoutExpired, FileNotFoundError):
            return False

    def paste(self, item: ClipItem, synthesize: bool = True) -> bool:
        self.write_to_clipboard(item)
        if synthesize:
            return self.synthetic_paste()
        return True
