"""Main panel: searchable clip history, mirrors Nexus's MainPanel.
Borderless-panel-with-drag-handle from the Swift version is replaced with a
plain frameless-on-demand QWidget -- KDE Wayland doesn't support the
non-activating floating panel trick AppKit used, so we keep it simple and
stable per the migration priority order (stability over visual parity)."""

from PySide6.QtCore import Qt
from PySide6.QtGui import QImage, QPixmap
from PySide6.QtWidgets import (
    QHBoxLayout,
    QLabel,
    QLineEdit,
    QListWidget,
    QListWidgetItem,
    QMenu,
    QPushButton,
    QVBoxLayout,
    QWidget,
)

from .paste_service import PasteService
from .storage import ClipItem, StorageService


class MainWindow(QWidget):
    def __init__(self, storage: StorageService, paste_service: PasteService, parent=None):
        super().__init__(parent)
        self._storage = storage
        self._paste = paste_service

        self.setWindowTitle("Nexus")
        self.resize(420, 560)
        self.setWindowFlag(Qt.WindowType.WindowStaysOnTopHint, True)

        layout = QVBoxLayout(self)

        self._search = QLineEdit()
        self._search.setPlaceholderText("Buscar…")
        self._search.textChanged.connect(self.refresh)
        layout.addWidget(self._search)

        self._list = QListWidget()
        self._list.itemActivated.connect(self._on_item_activated)
        self._list.setContextMenuPolicy(Qt.ContextMenuPolicy.CustomContextMenu)
        self._list.customContextMenuRequested.connect(self._on_context_menu)
        layout.addWidget(self._list)

        footer = QHBoxLayout()
        self._count_label = QLabel()
        footer.addWidget(self._count_label)
        footer.addStretch()
        clear_search_btn = QPushButton("Limpiar búsqueda")
        clear_search_btn.clicked.connect(lambda: self._search.setText(""))
        footer.addWidget(clear_search_btn)
        layout.addLayout(footer)

        self.refresh()

    def refresh(self) -> None:
        query = self._search.text().strip()
        items = self._storage.recent(limit=200, query=query)
        self._list.clear()
        for item in items:
            label = ("📌 " if item.pinned else "") + item.preview()
            list_item = QListWidgetItem(label)
            list_item.setData(Qt.ItemDataRole.UserRole, item.id)
            if item.kind == "image" and item.image_data:
                image = QImage()
                image.loadFromData(item.image_data)
                list_item.setIcon(QPixmap.fromImage(image).scaled(32, 32, Qt.AspectRatioMode.KeepAspectRatio))
            self._list.addItem(list_item)
        self._count_label.setText(f"{len(items)} elementos")

    def _selected_item(self) -> ClipItem | None:
        current = self._list.currentItem()
        if current is None:
            return None
        item_id = current.data(Qt.ItemDataRole.UserRole)
        return self._storage.get(item_id)

    def _on_item_activated(self, list_item: QListWidgetItem) -> None:
        item_id = list_item.data(Qt.ItemDataRole.UserRole)
        item = self._storage.get(item_id)
        if item is None:
            return
        self._paste.paste(item, synthesize=True)
        self.hide()

    def _on_context_menu(self, pos) -> None:
        list_item = self._list.itemAt(pos)
        if list_item is None:
            return
        item_id = list_item.data(Qt.ItemDataRole.UserRole)
        item = self._storage.get(item_id)
        if item is None:
            return

        menu = QMenu(self)
        pin_action = menu.addAction("Desanclar" if item.pinned else "Anclar")
        delete_action = menu.addAction("Eliminar")
        chosen = menu.exec(self._list.mapToGlobal(pos))
        if chosen == pin_action:
            self._storage.set_pinned(item.id, not item.pinned)
            self.refresh()
        elif chosen == delete_action:
            self._storage.delete(item.id)
            self.refresh()

    def keyPressEvent(self, event):
        if event.key() == Qt.Key.Key_Escape:
            self.hide()
            return
        if event.key() in (Qt.Key.Key_Delete, Qt.Key.Key_Backspace):
            item = self._selected_item()
            if item is not None:
                self._storage.delete(item.id)
                self.refresh()
            return
        super().keyPressEvent(event)

    def show_and_focus(self) -> None:
        self.refresh()
        self.show()
        self.raise_()
        self.activateWindow()
        self._search.setFocus()
