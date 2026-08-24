"""Sidebar mirroring PinboardSidebar.swift: "Historial" (all items) plus a
list of named/colored/emoji boards. Selecting a board filters the main list;
right-click to rename/change icon or delete. New boards are created via a
"+" button (a simple QInputDialog stands in for the original's popover
editor -- drag-and-drop reordering and a full color/emoji picker are not
replicated here, kept as a documented simplification in MIGRATION_LINUX.md)."""

from PySide6.QtCore import Qt, Signal
from PySide6.QtGui import QColor, QPainter, QPixmap
from PySide6.QtWidgets import (
    QHBoxLayout,
    QInputDialog,
    QLabel,
    QListWidget,
    QListWidgetItem,
    QMenu,
    QPushButton,
    QVBoxLayout,
    QWidget,
)

from . import styles
from .storage import Pinboard, StorageService, SUGGESTED_EMOJI

HISTORY_ROW_ID = -1


def _color_dot(hex_color: str, size: int = 10) -> QPixmap:
    pixmap = QPixmap(size, size)
    pixmap.fill(Qt.GlobalColor.transparent)
    painter = QPainter(pixmap)
    painter.setRenderHint(QPainter.RenderHint.Antialiasing)
    painter.setBrush(QColor(hex_color))
    painter.setPen(Qt.PenStyle.NoPen)
    painter.drawEllipse(0, 0, size, size)
    painter.end()
    return pixmap


class PinboardSidebar(QWidget):
    board_selected = Signal(object)  # Pinboard | None (None = "Historial")
    changed = Signal()  # boards created/renamed/deleted -- caller should refresh

    def __init__(self, storage: StorageService, parent=None):
        super().__init__(parent)
        self._storage = storage
        self.setFixedWidth(160)

        root = QVBoxLayout(self)
        root.setContentsMargins(0, 0, 0, 0)
        root.setSpacing(6)

        label = QLabel("PINBOARDS")
        label.setObjectName("subtitle")
        root.addWidget(label)

        self._list = QListWidget()
        self._list.setObjectName("sidebarList")
        self._list.setContextMenuPolicy(Qt.ContextMenuPolicy.CustomContextMenu)
        self._list.customContextMenuRequested.connect(self._on_context_menu)
        self._list.currentItemChanged.connect(self._on_selection_changed)
        root.addWidget(self._list, stretch=1)

        add_btn = QPushButton("+ Nuevo pinboard")
        add_btn.setObjectName("primary")
        add_btn.clicked.connect(self._on_create)
        root.addWidget(add_btn)

        hint = QLabel("Clic derecho en un pinboard\npara editar, mover o eliminar.")
        hint.setObjectName("subtitle")
        hint.setWordWrap(True)
        root.addWidget(hint)

        self.refresh()

    def refresh(self) -> None:
        self._list.blockSignals(True)
        self._list.clear()

        history_item = QListWidgetItem(styles.icon("view-history", styles.TEXT_SECONDARY, 15), "Historial")
        history_item.setData(Qt.ItemDataRole.UserRole, HISTORY_ROW_ID)
        self._list.addItem(history_item)

        for board in self._storage.list_pinboards():
            list_item = QListWidgetItem(board.display_name if board.emoji else f"  {board.name}")
            if not board.emoji:
                list_item.setIcon(_color_dot(board.color_hex))
            list_item.setData(Qt.ItemDataRole.UserRole, board.id)
            self._list.addItem(list_item)

        self._list.setCurrentRow(0)
        self._list.blockSignals(False)

    def _on_selection_changed(self, current: QListWidgetItem, _previous) -> None:
        if current is None:
            return
        row_id = current.data(Qt.ItemDataRole.UserRole)
        if row_id == HISTORY_ROW_ID:
            self.board_selected.emit(None)
        else:
            self.board_selected.emit(self._storage.get_pinboard(row_id))

    def _on_create(self) -> None:
        count = len(self._storage.list_pinboards())
        name, ok = QInputDialog.getText(self, "Nuevo pinboard", "Nombre:", text=f"Pinboard {count + 1}")
        if not ok or not name.strip():
            return
        self._storage.create_pinboard(name.strip())
        self.refresh()
        self.changed.emit()

    def _on_context_menu(self, pos) -> None:
        list_item = self._list.itemAt(pos)
        if list_item is None:
            return
        row_id = list_item.data(Qt.ItemDataRole.UserRole)
        if row_id == HISTORY_ROW_ID:
            return

        menu = QMenu(self)
        rename_action = menu.addAction("Renombrar…")
        emoji_menu = menu.addMenu("Cambiar ícono")
        emoji_actions = {}
        for candidate in SUGGESTED_EMOJI:
            emoji_actions[emoji_menu.addAction(candidate)] = candidate
        menu.addSeparator()
        move_up_action = menu.addAction("Mover arriba")
        move_down_action = menu.addAction("Mover abajo")
        menu.addSeparator()
        delete_action = menu.addAction("Eliminar")
        chosen = menu.exec(self._list.mapToGlobal(pos))

        if chosen == rename_action:
            board = self._storage.get_pinboard(row_id)
            new_name, ok = QInputDialog.getText(self, "Renombrar pinboard", "Nombre:", text=board.name)
            if ok and new_name.strip():
                self._storage.update_pinboard(row_id, name=new_name.strip())
                self.refresh()
                self.changed.emit()
        elif chosen in emoji_actions:
            self._storage.update_pinboard(row_id, emoji=emoji_actions[chosen])
            self.refresh()
            self.changed.emit()
        elif chosen == move_up_action:
            self._storage.move_pinboard(row_id, -1)
            self.refresh()
            self.changed.emit()
        elif chosen == move_down_action:
            self._storage.move_pinboard(row_id, 1)
            self.refresh()
            self.changed.emit()
        elif chosen == delete_action:
            self._storage.delete_pinboard(row_id)
            self.refresh()
            self.changed.emit()
