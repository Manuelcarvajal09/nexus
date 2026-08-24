"""Visual theme, adapted from Nexus's Material 3 Expressive ("midnight teal")
theme -- see Nexus-original/Nexus/Views/Themes/Material3Theme.swift.

Chosen over the macOS-default Liquid Glass theme because true backdrop blur
("ultraThinMaterial") has no equivalent in Qt Widgets without fighting KWin's
blur effect per-window; midnight teal is a flat/glow theme that translates
directly to QSS + QGraphicsDropShadowEffect and was already designed to look
right always-dark, matching how most KDE/Wayland desktops run.
"""

from PySide6.QtGui import QColor
from PySide6.QtWidgets import QGraphicsDropShadowEffect, QWidget

BG = "#0A0F1A"
CARD_BG = "#101A26"
CARD_BG_HOVER = "#142433"
CARD_BORDER = "rgba(126, 247, 230, 0.22)"
CARD_BORDER_HOVER = "rgba(126, 247, 230, 0.45)"
ACCENT = "#00E6F0"
ACCENT_DIM = "rgba(0, 230, 240, 0.15)"
SECONDARY = "#7EF7E6"
TEXT_PRIMARY = "#E6F1F3"
TEXT_SECONDARY = "#8FA3A8"
DANGER = "#FF6B6B"

RADIUS_PANEL = 16
RADIUS_CARD = 10
RADIUS_CHIP = 8

QSS = f"""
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
    font-size: 16px;
    font-weight: 600;
    color: {TEXT_PRIMARY};
}}

QLabel#subtitle {{
    color: {TEXT_SECONDARY};
    font-size: 11px;
}}

QLineEdit {{
    background-color: {CARD_BG};
    border: 1px solid {CARD_BORDER};
    border-radius: {RADIUS_CHIP}px;
    padding: 8px 12px;
    color: {TEXT_PRIMARY};
    selection-background-color: {ACCENT_DIM};
}}

QLineEdit:focus {{
    border: 1px solid {ACCENT};
}}

QListWidget {{
    background-color: transparent;
    border: none;
    outline: none;
}}

QListWidget::item {{
    background-color: {CARD_BG};
    border: 1px solid {CARD_BORDER};
    border-radius: {RADIUS_CARD}px;
    padding: 10px;
    margin: 4px 2px;
    color: {TEXT_PRIMARY};
}}

QListWidget::item:hover {{
    background-color: {CARD_BG_HOVER};
    border: 1px solid {CARD_BORDER_HOVER};
}}

QListWidget::item:selected {{
    background-color: {ACCENT_DIM};
    border: 1px solid {ACCENT};
    color: {TEXT_PRIMARY};
}}

QListWidget#sidebarList::item {{
    background-color: transparent;
    border: none;
    border-radius: {RADIUS_CHIP}px;
    padding: 6px 8px;
    margin: 1px 0;
    color: {TEXT_SECONDARY};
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
    padding: 7px 14px;
    color: {TEXT_PRIMARY};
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
    color: {BG};
    border: none;
    font-weight: 600;
}}

QPushButton#primary:hover {{
    background-color: {SECONDARY};
}}

QPushButton#danger {{
    color: {DANGER};
    border-color: rgba(255, 107, 107, 0.35);
}}

QPushButton#flat {{
    background-color: transparent;
    border: none;
    color: {TEXT_SECONDARY};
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
    padding: 4px;
    color: {TEXT_PRIMARY};
}}

QMenu::item {{
    padding: 6px 20px;
    border-radius: 6px;
}}

QMenu::item:selected {{
    background-color: {ACCENT_DIM};
    color: {ACCENT};
}}

QScrollBar:vertical {{
    background: transparent;
    width: 8px;
    margin: 0;
}}

QScrollBar::handle:vertical {{
    background: {CARD_BORDER_HOVER};
    border-radius: 4px;
    min-height: 24px;
}}

QScrollBar::add-line:vertical, QScrollBar::sub-line:vertical {{
    height: 0;
}}

QLabel#badge {{
    background-color: {ACCENT_DIM};
    color: {ACCENT};
    border-radius: 6px;
    padding: 1px 6px;
    font-size: 10px;
    font-weight: 600;
}}

QLabel#emptyState {{
    color: {TEXT_SECONDARY};
    font-size: 13px;
}}
"""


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
