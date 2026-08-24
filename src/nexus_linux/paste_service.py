"""Mirrors Nexus's PasteService: writes the chosen clip back to the system
clipboard, then optionally synthesizes Ctrl+V into the previously focused
window.

Two Wayland-specific findings from live testing on Erwin (2026-08-23), both
documented in MIGRATION_LINUX.md:

1. Writing: QClipboard.setMimeData()/setText() on this Qt6.11/PySide6
   wayland platform plugin does not propagate to the compositor at all --
   verified with an isolated QApplication, and again with a real visible,
   activated QWidget, neither took effect (wl-paste kept returning the prior
   clipboard owner's data). This looks like a genuine gap in Qt's Wayland
   QPA clipboard-write path, not a serial/focus issue in our code. Fix:
   shell out to wl-copy (wl-clipboard), the same tool that already proved
   reliable for reading in ClipboardMonitor.

2. Pasting: apps cannot synthesize input into other windows directly on
   Wayland (a deliberate compositor security boundary) -- the sanctioned way
   is a uinput-backed daemon. We use ydotool, talking to /dev/uinput via the
   ydotoold user service (already enabled, no sudo required)."""

import shutil
import subprocess
from typing import Optional

from .storage import ClipItem

YDOTOOL_BIN = shutil.which("ydotool")
WL_COPY_BIN = shutil.which("wl-copy")


class PasteService:
    def __init__(self, on_write=None):
        """on_write: optional callback invoked right before writing to the
        clipboard, so callers can suppress the monitor from re-capturing it."""
        self._on_write = on_write

    def write_to_clipboard(self, item: ClipItem) -> bool:
        if WL_COPY_BIN is None:
            return False
        if self._on_write:
            self._on_write()

        args = [WL_COPY_BIN]
        data: bytes
        if item.kind in ("text", "url"):
            data = (item.text_content or "").encode("utf-8")
        elif item.kind == "image" and item.image_data:
            args += ["-t", "image/png"]
            data = item.image_data
        elif item.kind == "file" and item.file_path:
            args += ["-t", "text/uri-list"]
            data = f"file://{item.file_path}".encode("utf-8")
        else:
            return False

        try:
            subprocess.run(
                args, input=data, timeout=2,
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            )
            return True
        except (subprocess.TimeoutExpired, FileNotFoundError):
            return False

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
