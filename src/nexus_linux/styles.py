"""Visual theme, adapted from Nexus's Material 3 Expressive ("midnight teal")
theme -- see Nexus-original/Nexus/Views/Themes/Material3Theme.swift.

Chosen over the macOS-default Liquid Glass theme because true backdrop blur
("ultraThinMaterial") has no equivalent in Qt Widgets without fighting KWin's
blur effect per-window; midnight teal is a flat/glow theme that translates
directly to QSS + QGraphicsDropShadowEffect and was already designed to look
right always-dark, matching how most KDE/Wayland desktops run.

2026-08-24 design pass: Inter (confirmed installed on Erwin, the closest
open alternative to San Francisco) replaces the Qt default UI font, kind
badges use recolored KDE Breeze icons instead of emoji for a more
"native app" feel, and list rows became real QWidget rows (row_widget.py)
instead of plain QListWidgetItem text so spacing/hierarchy can match a
polished macOS list (icon chip, title, muted metadata line)."""

from PySide6.QtCore import QSize, Qt
from PySide6.QtGui import QColor, QIcon, QPainter, QPixmap
from PySide6.QtWidgets import QGraphicsDropShadowEffect, QWidget

BG = "#0A0F1A"
BG_ELEVATED = "#0D141F"
CARD_BG = "#111B28"
CARD_BG_HOVER = "#16222F"
CARD_BORDER = "rgba(126, 247, 230, 0.16)"
CARD_BORDER_HOVER = "rgba(126, 247, 230, 0.38)"
ACCENT = "#00E6F0"
ACCENT_DIM = "rgba(0, 230, 240, 0.14)"
SECONDARY = "#7EF7E6"
TEXT_PRIMARY = "#EEF6F7"
TEXT_SECONDARY = "#8CA3AA"
TEXT_TERTIARY = "#5D717A"
DANGER = "#FF7A7A"

RADIUS_PANEL = 18
RADIUS_CARD = 12
RADIUS_CHIP = 9
RADIUS_BADGE = 17  # half of row_widget.BADGE_SIZE (34) -- a true circle chip

FONT_FAMILY = '"Inter", "Inter Display", "Cantarell", -apple-system, sans-serif'

QSS = f"""
* {{
    font-family: {FONT_FAMILY};
}}

QWidget {{
    background-color: {BG};
    color: {TEXT_PRIMARY};
    font-size: 13px;
}}

QWidget#panelRoot {{
    background-color: {BG};
    border-radius: {RADIUS_PANEL}px;
}}

QLabel#title {{
    font-size: 19px;
    font-weight: 600;
    letter-spacing: -0.2px;
    color: {TEXT_PRIMARY};
}}

QLabel#subtitle {{
    color: {TEXT_SECONDARY};
    font-size: 11.5px;
}}

QLabel#rowTitle {{
    color: {TEXT_PRIMARY};
    font-size: 13px;
    font-weight: 500;
    background: transparent;
}}

QLabel#rowMeta {{
    color: {TEXT_TERTIARY};
    font-size: 10.5px;
    background: transparent;
}}

QLineEdit {{
    background-color: {CARD_BG};
    border: 1px solid {CARD_BORDER};
    border-radius: {RADIUS_CHIP}px;
    padding: 9px 13px;
    color: {TEXT_PRIMARY};
    selection-background-color: {ACCENT_DIM};
    font-size: 13px;
}}

QLineEdit:focus {{
    border: 1px solid {ACCENT};
    background-color: {BG_ELEVATED};
}}

QListWidget {{
    background-color: transparent;
    border: none;
    outline: none;
}}

QListWidget::item {{
    background-color: transparent;
    border: none;
    border-radius: {RADIUS_CARD}px;
    padding: 0px;
    margin: 3px 1px;
}}

QListWidget::item:selected {{
    background-color: transparent;
}}

QWidget#clipRow {{
    background-color: {CARD_BG};
    border: 1px solid {CARD_BORDER};
    border-radius: {RADIUS_CARD}px;
}}

QWidget#clipRow[selected="true"] {{
    background-color: {ACCENT_DIM};
    border: 1px solid {ACCENT};
}}

QWidget#iconBadge {{
    background-color: rgba(0, 230, 240, 0.16);
    border: 1px solid rgba(126, 247, 230, 0.18);
    border-radius: {RADIUS_BADGE}px;
}}

QListWidget#sidebarList::item {{
    background-color: transparent;
    border: none;
    border-radius: {RADIUS_CHIP}px;
    padding: 7px 9px;
    margin: 1px 0;
    color: {TEXT_SECONDARY};
    font-size: 12.5px;
}}

QListWidget#sidebarList::item:hover {{
    background-color: {CARD_BG_HOVER};
    border: none;
}}

QListWidget#sidebarList::item:selected {{
    background-color: {ACCENT_DIM};
    border: none;
    color: {ACCENT};
    font-weight: 600;
}}

QPushButton {{
    background-color: {CARD_BG};
    border: 1px solid {CARD_BORDER};
    border-radius: {RADIUS_CHIP}px;
    padding: 8px 16px;
    color: {TEXT_PRIMARY};
    font-size: 12.5px;
    font-weight: 500;
}}

QPushButton:hover {{
    background-color: {CARD_BG_HOVER};
    border: 1px solid {CARD_BORDER_HOVER};
}}

QPushButton:pressed {{
    background-color: {ACCENT_DIM};
}}

QPushButton#primary {{
    background-color: {ACCENT};
    color: #001416;
    border: none;
    font-weight: 600;
    padding: 10px 18px;
}}

QPushButton#primary:hover {{
    background-color: {SECONDARY};
}}

QPushButton#primary:disabled {{
    background-color: {CARD_BG};
    color: {TEXT_TERTIARY};
}}

QPushButton#danger {{
    color: {DANGER};
    border-color: rgba(255, 122, 122, 0.3);
}}

QPushButton#danger:hover {{
    background-color: rgba(255, 122, 122, 0.1);
    border-color: rgba(255, 122, 122, 0.5);
}}

QPushButton#flat {{
    background-color: transparent;
    border: none;
    color: {TEXT_SECONDARY};
    font-weight: 500;
}}

QPushButton#flat:hover {{
    color: {TEXT_PRIMARY};
    background-color: {CARD_BG_HOVER};
}}

QPushButton#toggleActive {{
    background-color: {ACCENT_DIM};
    border: 1px solid {ACCENT};
    color: {ACCENT};
    font-weight: 600;
}}

QMenu {{
    background-color: {CARD_BG};
    border: 1px solid {CARD_BORDER};
    border-radius: {RADIUS_CHIP}px;
    padding: 6px;
    color: {TEXT_PRIMARY};
}}

QMenu::item {{
    padding: 7px 22px;
    border-radius: 7px;
    font-size: 12.5px;
}}

QMenu::separator {{
    height: 1px;
    background: {CARD_BORDER};
    margin: 6px 4px;
}}

QMenu::item:selected {{
    background-color: {ACCENT_DIM};
    color: {ACCENT};
}}

QScrollBar:vertical {{
    background: transparent;
    width: 9px;
    margin: 0;
}}

QScrollBar::handle:vertical {{
    background: {CARD_BORDER_HOVER};
    border-radius: 4px;
    min-height: 28px;
}}

QScrollBar::handle:vertical:hover {{
    background: {ACCENT};
}}

QScrollBar::add-line:vertical, QScrollBar::sub-line:vertical {{
    height: 0;
}}

QLabel#badge {{
    background-color: {ACCENT_DIM};
    color: {ACCENT};
    border-radius: 7px;
    padding: 2px 8px;
    font-size: 10.5px;
    font-weight: 600;
}}

QLabel#emptyState {{
    color: {TEXT_SECONDARY};
    font-size: 13px;
}}
"""

_icon_cache: dict[tuple[str, str, int], QIcon] = {}


def icon(name: str, color: str = TEXT_SECONDARY, size: int = 16) -> QIcon:
    """A KDE Breeze icon recolored to fit the theme -- native-feeling glyphs
    (matching what the user already sees everywhere else in Plasma) instead
    of emoji, tinted so they read correctly on the always-dark background
    regardless of which icon theme/light-dark variant the desktop is set to."""
    key = (name, color, size)
    if key in _icon_cache:
        return _icon_cache[key]

    source = QIcon.fromTheme(name)
    pixmap = source.pixmap(QSize(size, size))
    if pixmap.isNull():
        _icon_cache[key] = QIcon()
        return _icon_cache[key]

    tinted = QPixmap(pixmap.size())
    tinted.fill(Qt.GlobalColor.transparent)
    painter = QPainter(tinted)
    painter.drawPixmap(0, 0, pixmap)
    painter.setCompositionMode(QPainter.CompositionMode.CompositionMode_SourceIn)
    painter.fillRect(tinted.rect(), QColor(color))
    painter.end()

    result = QIcon(tinted)
    _icon_cache[key] = result
    return result


KIND_ICON_NAMES = {
    "text": "text-x-generic",
    "url": "link",
    "image": "image-x-generic",
    "file": "package-x-generic",
}


def kind_icon(kind: str, color: str = ACCENT, size: int = 17) -> QIcon:
    return icon(KIND_ICON_NAMES.get(kind, "text-x-generic"), color, size)


def apply_glow(widget: QWidget, color: str = ACCENT, radius: int = 18, opacity: int = 120) -> None:
    """Mirrors ThemeSpec.glow on ClipItemCard -- a soft ambient glow, applied
    via QGraphicsDropShadowEffect since QSS has no box-shadow equivalent."""
    effect = QGraphicsDropShadowEffect(widget)
    qcolor = QColor(color)
    qcolor.setAlpha(opacity)
    effect.setColor(qcolor)
    effect.setBlurRadius(radius)
    effect.setOffset(0, 0)
    widget.setGraphicsEffect(effect)


def apply_card_shadow(widget: QWidget, opacity: int = 90, radius: int = 22, y_offset: int = 6) -> None:
    """A soft, low, dark elevation shadow -- the macOS "card floating above
    the background" look -- rather than the neon glow above."""
    effect = QGraphicsDropShadowEffect(widget)
    color = QColor("#000000")
    color.setAlpha(opacity)
    effect.setColor(color)
    effect.setBlurRadius(radius)
    effect.setOffset(0, y_offset)
    widget.setGraphicsEffect(effect)
