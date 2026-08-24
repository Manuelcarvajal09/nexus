"""SQLite persistence, mirroring Nexus's Core Data schema (ClipItem) and its
capture rule: dedup by SHA-256, re-copying identical content updates
timestamp/source instead of creating a new row."""

import hashlib
import sqlite3
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Optional

from . import paths

SCHEMA = """
CREATE TABLE IF NOT EXISTS clip_items (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    content_hash TEXT NOT NULL UNIQUE,
    kind TEXT NOT NULL CHECK (kind IN ('text', 'url', 'image', 'file')),
    text_content TEXT,
    image_data BLOB,
    file_path TEXT,
    source_app TEXT,
    created_at REAL NOT NULL,
    updated_at REAL NOT NULL,
    pinned INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS idx_clip_items_updated_at ON clip_items(updated_at DESC);
"""


@dataclass
class ClipItem:
    id: int
    content_hash: str
    kind: str
    text_content: Optional[str]
    image_data: Optional[bytes]
    file_path: Optional[str]
    source_app: Optional[str]
    created_at: float
    updated_at: float
    pinned: bool

    def preview(self, max_len: int = 80) -> str:
        if self.kind == "image":
            return "[imagen]"
        if self.kind == "file":
            return self.file_path or "[archivo]"
        text = (self.text_content or "").replace("\n", " ").strip()
        return text[:max_len] + ("…" if len(text) > max_len else "")


class StorageService:
    def __init__(self, db_path: Path = paths.DB_PATH):
        paths.ensure_dirs()
        self._conn = sqlite3.connect(str(db_path))
        self._conn.executescript(SCHEMA)
        self._conn.commit()

    def close(self) -> None:
        self._conn.close()

    @staticmethod
    def hash_of(kind: str, text: Optional[str], image_data: Optional[bytes], file_path: Optional[str]) -> str:
        h = hashlib.sha256()
        h.update(kind.encode())
        if text is not None:
            h.update(text.encode("utf-8", "surrogatepass"))
        if image_data is not None:
            h.update(image_data)
        if file_path is not None:
            h.update(file_path.encode())
        return h.hexdigest()

    def capture(
        self,
        kind: str,
        text_content: Optional[str] = None,
        image_data: Optional[bytes] = None,
        file_path: Optional[str] = None,
        source_app: Optional[str] = None,
    ) -> ClipItem:
        content_hash = self.hash_of(kind, text_content, image_data, file_path)
        now = time.time()
        cur = self._conn.execute("SELECT id FROM clip_items WHERE content_hash = ?", (content_hash,))
        row = cur.fetchone()
        if row:
            self._conn.execute(
                "UPDATE clip_items SET updated_at = ?, source_app = ? WHERE id = ?",
                (now, source_app, row[0]),
            )
            self._conn.commit()
            return self.get(row[0])
        cur = self._conn.execute(
            """INSERT INTO clip_items
               (content_hash, kind, text_content, image_data, file_path, source_app, created_at, updated_at, pinned)
               VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0)""",
            (content_hash, kind, text_content, image_data, file_path, source_app, now, now),
        )
        self._conn.commit()
        return self.get(cur.lastrowid)

    def get(self, item_id: int) -> ClipItem:
        row = self._conn.execute("SELECT * FROM clip_items WHERE id = ?", (item_id,)).fetchone()
        return self._row_to_item(row)

    def recent(self, limit: int = 200, query: str = "") -> list[ClipItem]:
        if query:
            rows = self._conn.execute(
                """SELECT * FROM clip_items
                   WHERE text_content LIKE ? OR file_path LIKE ?
                   ORDER BY pinned DESC, updated_at DESC LIMIT ?""",
                (f"%{query}%", f"%{query}%", limit),
            ).fetchall()
        else:
            rows = self._conn.execute(
                "SELECT * FROM clip_items ORDER BY pinned DESC, updated_at DESC LIMIT ?",
                (limit,),
            ).fetchall()
        return [self._row_to_item(r) for r in rows]

    def delete(self, item_id: int) -> None:
        self._conn.execute("DELETE FROM clip_items WHERE id = ?", (item_id,))
        self._conn.commit()

    def set_pinned(self, item_id: int, pinned: bool) -> None:
        self._conn.execute("UPDATE clip_items SET pinned = ? WHERE id = ?", (int(pinned), item_id))
        self._conn.commit()

    def purge_older_than(self, days: int) -> int:
        cutoff = time.time() - days * 86400
        cur = self._conn.execute(
            "DELETE FROM clip_items WHERE updated_at < ? AND pinned = 0", (cutoff,)
        )
        self._conn.commit()
        return cur.rowcount

    @staticmethod
    def _row_to_item(row) -> Optional[ClipItem]:
        if row is None:
            return None
        return ClipItem(
            id=row[0],
            content_hash=row[1],
            kind=row[2],
            text_content=row[3],
            image_data=row[4],
            file_path=row[5],
            source_app=row[6],
            created_at=row[7],
            updated_at=row[8],
            pinned=bool(row[9]),
        )
