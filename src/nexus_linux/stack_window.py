"""UI for Nexus Stack: mirrors PasteStack.swift -- collects new captures
while open, shows them in FIFO/LIFO collection order, arms the next one on
the system clipboard, and lets a real Ctrl+V consume it. Rows can be
removed persistently (right-click / Delete), matching the original."""

from PySide6.QtCore import Qt
from PySide6.QtGui import QImage, QPixmap
from PySide6.QtWidgets import (
    QHBoxLayout,
    QLabel,
    QListWidget,
    QListWidgetItem,
    QPushButton,
    QVBoxLayout,
    QWidget,
)

from . import styles
from .stack import ClipStack


class StackWindow(QWidget):
    def __init__(self, clip_stack: ClipStack, parent=None):
        super().__init__(parent)
        self._stack = clip_stack

        self.setWindowTitle("Nexus Stack")
        self.resize(380, 520)
        self.setWindowFlag(Qt.WindowType.WindowStaysOnTopHint, True)

        root = QVBoxLayout(self)
        root.setContentsMargins(16, 16, 16, 16)
        root.setSpacing(10)

        header = QHBoxLayout()
        title_box = QVBoxLayout()
        title = QLabel("Nexus Stack")
        title.setObjectName("title")
        self._subtitle = QLabel("")
        self._subtitle.setObjectName("subtitle")
        title_box.addWidget(title)
        title_box.addWidget(self._subtitle)
        header.addLayout(title_box)
        header.addStretch()

        self._order_btn = QPushButton("FIFO")
        self._order_btn.setToolTip("Cambia el orden de consumo: FIFO (primero en entrar) / LIFO (último en entrar)")
        self._order_btn.clicked.connect(self._toggle_order)
        header.addWidget(self._order_btn)
        root.addLayout(header)

        self._list = QListWidget()
        self._list.setContextMenuPolicy(Qt.ContextMenuPolicy.CustomContextMenu)
        self._list.customContextMenuRequested.connect(self._on_context_menu)
        root.addWidget(self._list, stretch=1)

        self._empty_label = QLabel("Copia algo para empezar a coleccionar en el Stack.")
        self._empty_label.setObjectName("emptyState")
        self._empty_label.setAlignment(Qt.AlignmentFlag.AlignCenter)
        self._empty_label.setWordWrap(True)
        root.addWidget(self._empty_label)

        footer = QHBoxLayout()
        clear_btn = QPushButton("Vaciar")
        clear_btn.setObjectName("flat")
        clear_btn.clicked.connect(self._on_clear)
        footer.addWidget(clear_btn)
        footer.addStretch()
        self._paste_next_btn = QPushButton("Pegar siguiente")
        self._paste_next_btn.setObjectName("primary")
        self._paste_next_btn.clicked.connect(self._on_paste_next)
        footer.addWidget(self._paste_next_btn)
        root.addLayout(footer)

        self.setStyleSheet(styles.QSS)
        self.refresh()

    def is_collecting(self) -> bool:
        return self.isVisible()

    def add_capture(self, item) -> None:
        self._stack.add(item)
        self.refresh()

    def refresh(self) -> None:
        items = self._stack.items()
        self._list.clear()
        display_order = list(reversed(items)) if self._stack.reversed_order else items
        for item in display_order:
            label = item.preview()
            list_item = QListWidgetItem(label)
            list_item.setData(Qt.ItemDataRole.UserRole, item.id)
            if item.kind == "image" and item.image_data:
                image = QImage()
                image.loadFromData(item.image_data)
                list_item.setIcon(QPixmap.fromImage(image).scaled(32, 32, Qt.AspectRatioMode.KeepAspectRatio))
            self._list.addItem(list_item)

        count = len(items)
        order_label = "LIFO (último → primero)" if self._stack.reversed_order else "FIFO (primero → primero)"
        self._subtitle.setText(f"{count} elemento{'s' if count != 1 else ''} · {order_label}")
        self._empty_label.setVisible(count == 0)
        self._list.setVisible(count > 0)
        self._paste_next_btn.setEnabled(count > 0)

    def _toggle_order(self) -> None:
        self._stack.reversed_order = not self._stack.reversed_order
        self._order_btn.setText("LIFO" if self._stack.reversed_order else "FIFO")
        self._order_btn.setObjectName("toggleActive" if self._stack.reversed_order else "")
        self._order_btn.setStyleSheet(styles.QSS)
        self.refresh()

    def _on_paste_next(self) -> None:
        item = self._stack.arm_next()
        if item is None:
            return
        self._stack.paste_service.synthetic_paste()
        self._stack.consume_next()
        self.refresh()

    def _on_context_menu(self, pos) -> None:
        from PySide6.QtWidgets import QMenu

        list_item = self._list.itemAt(pos)
        if list_item is None:
            return
        item_id = list_item.data(Qt.ItemDataRole.UserRole)

        menu = QMenu(self)
        delete_action = menu.addAction("Eliminar")
        chosen = menu.exec(self._list.mapToGlobal(pos))
        if chosen == delete_action:
            self._stack.remove_persistent(item_id)
            self.refresh()

    def _on_clear(self) -> None:
        self._stack.clear()
        self.refresh()

    def keyPressEvent(self, event) -> None:
        if event.key() == Qt.Key.Key_Escape:
            self.hide()
            return
        if event.key() in (Qt.Key.Key_Delete, Qt.Key.Key_Backspace):
            current = self._list.currentItem()
            if current is not None:
                item_id = current.data(Qt.ItemDataRole.UserRole)
                self._stack.remove_persistent(item_id)
                self.refresh()
            return
        super().keyPressEvent(event)

    def show_and_focus(self) -> None:
        self.refresh()
        self.show()
        self.raise_()
        self.activateWindow()
