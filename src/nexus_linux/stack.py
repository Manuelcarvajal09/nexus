"""Mirrors Nexus Stack: a temporary collection session (not persisted beyond
the clip_items table itself -- the "stack" is just an ordered list of ids)
that arms the next clip on the pasteboard and consumes FIFO by default or
LIFO when reversed. Resets when closed, same as the Swift version."""

from dataclasses import dataclass, field
from typing import Optional

from .paste_service import PasteService
from .storage import ClipItem, StorageService


@dataclass
class ClipStack:
    storage: StorageService
    paste_service: PasteService
    reversed_order: bool = False
    _items: list[ClipItem] = field(default_factory=list)

    def add(self, item: ClipItem) -> None:
        self._items.append(item)

    def remove_persistent(self, item_id: int) -> None:
        self._items = [i for i in self._items if i.id != item_id]
        self.storage.delete(item_id)

    def items(self) -> list[ClipItem]:
        return list(self._items)

    def clear(self) -> None:
        self._items.clear()

    def _next_index(self) -> Optional[int]:
        if not self._items:
            return None
        return len(self._items) - 1 if self.reversed_order else 0

    def arm_next(self) -> Optional[ClipItem]:
        """Writes the next clip (FIFO head / LIFO tail) to the system
        clipboard without consuming it, so a real Ctrl+V picks it up."""
        idx = self._next_index()
        if idx is None:
            return None
        item = self._items[idx]
        self.paste_service.write_to_clipboard(item)
        return item

    def consume_next(self) -> Optional[ClipItem]:
        idx = self._next_index()
        if idx is None:
            return None
        return self._items.pop(idx)
