# Migración de Nexus a Linux (Erwin)

Estado: 2026-08-23. Core funcional y verificado en vivo sobre Erwin (CachyOS, KDE Plasma 6, Wayland).

## Origen

- `Nexus-original` (macOS): copia íntegra e intocada de `~/Documents/Nexus`, Swift + SwiftUI/AppKit + Core Data. Ver ese repo para el diseño original.
- `Nexus-linux`: reescritura independiente, Python 3 + PySide6 (Qt6). No comparte código fuente con el original (SwiftUI/AppKit/Core Data no existen en Linux), pero replica su diseño: modelo de datos, dedup SHA-256, retención de 30 días, Stack FIFO/LIFO.

## Por qué no se "portó" código literalmente

23 de 24 archivos Swift del original importan AppKit, SwiftUI, Core Data o Carbon/CGEvent. Código Swift reutilizable tal cual: ~0%. Lo que se reutilizó es el diseño (ver `storage.py`, que replica el esquema y la regla de captura de `StorageService.swift`).

## Arquitectura Linux

| Pieza | macOS (original) | Linux (esta versión) |
|---|---|---|
| UI | SwiftUI/AppKit | PySide6 (Qt6 widgets) |
| Persistencia | Core Data → SQLite | SQLite directo (`sqlite3` stdlib) |
| Ruta de datos | hardcode `~/Documents/Nexus/data` | XDG: `~/.local/share/nexus/nexus.sqlite` |
| Monitoreo de portapapeles | `NSPasteboard` polling 0.5s | `wl-paste --watch` (ver hallazgo #1) |
| Escritura al portapapeles | `NSPasteboard` | `wl-copy` (ver hallazgo #2) |
| Paste sintético | `CGEvent` (Cmd-V) | `ydotool` (Ctrl+V) vía `ydotoold` |
| Tray | `NSStatusItem` | `QSystemTrayIcon` |
| Shortcuts globales | Carbon hotkeys | `kglobalaccel` vía D-Bus (ver hallazgo #3) |
| Autostart | `SMAppService` | XDG autostart (`~/.config/autostart/*.desktop`) |
| Launcher | `.app` bundle | `.desktop` en `~/.local/share/applications` |

## Hallazgos técnicos (verificados en vivo contra Erwin, no supuestos)

### 1. QClipboard no recibe cambios hechos por otras apps en Wayland

Wayland, por diseño de seguridad, solo entrega eventos de `wl_data_device` (selección de portapapeles) al cliente que tiene el foco de teclado en ese momento. Un gestor de portapapeles en segundo plano casi nunca tiene foco, así que `QClipboard.dataChanged()` de Qt6 simplemente nunca dispara para copias hechas en otras apps. Verificado: copié texto con `wl-copy` mientras Nexus corría con `QClipboard` + polling de respaldo cada 2s — cero capturas.

**Solución**: `wl-paste --watch` usa el protocolo `wlr-data-control-v1`/`ext-data-control-v1`, diseñado explícitamente para herramientas privilegiadas de portapapeles (gestores de historial), sin depender del foco. Es la vía correcta y sancionada — no hay que desactivar ninguna protección de Wayland. `ClipboardMonitor` ahora lanza `wl-paste --watch echo changed` como subproceso y, en cada tick, hace `wl-paste --list-types` + `wl-paste -t <mime>` para clasificar y leer el contenido.

### 2. QClipboard tampoco escribe correctamente en este Qt6.11/PySide6

Aislado con tres pruebas progresivas: `QApplication` sin ventana, con ventana visible, con ventana visible+activada — en ningún caso `clipboard.setText()`/`setMimeData()` propagó al compositor (`wl-paste` seguía devolviendo el contenido anterior). Esto no es un problema de foco/serial de nuestro código; parece un hueco real en el backend Wayland de Qt 6.11 para escritura.

**Solución**: `PasteService.write_to_clipboard` usa `wl-copy` (subproceso) en vez de `QClipboard`. Verificado funcionando: escribir vía `wl-copy` y leer inmediatamente con `wl-paste` refleja el cambio correctamente.

### 3. La API D-Bus de kglobalaccel no es la que sugiere la documentación superficial

Reverse-verificado con `busctl --user introspect org.kde.kglobalaccel /kglobalaccel` y `/component/<id>`:
- Los ids de componente se vuelven segmentos de ruta D-Bus → rechazan `-`; usar solo `_`.
- `setShortcut` vive en `/kglobalaccel` (firma `as ai u → ai`, tomando enteros Qt de `QKeySequence`), no en el objeto del componente — ese solo expone `globalShortcutPressed/Released/Repeated` y helpers de introspección.
- `QDBusInterface.call()` de PySide6 auto-serializa una lista de enteros Python como `av` (variant array) y un entero plano como `i`, no como `ai`/`u` que exige el método real — no hay forma limpia de forzar esos tipos con `.call()` genérico, así que se usa `busctl` (subprocess) para las dos llamadas tipadas.
- Para conectar la señal `globalShortcutPressed`, `QDBusConnection.connect(..., receiver, "slot(Types)")` requiere el string envuelto con el helper `PySide6.QtCore.SLOT(...)` — un string crudo pierde el primer carácter (Qt lo interpreta como el prefijo de código de tipo del macro `SLOT()`/`SIGNAL()` de Qt clásico).

Resultado verificado: `Meta+Shift+V` registrado y funcional contra el kglobalaccel real de Erwin.

## Dependencias instaladas en Erwin

Todo sin `sudo` (ver Fase 12 del encargo — se evitó bloquear la migración):
- `PySide6` 6.11.2 — instalado en un venv dedicado (`Nexus-linux/.venv`), no a nivel de sistema. `qt6-base`/`qt6-tools` del sistema ya estaban presentes; PySide6 trae sus propios plugins Qt (incluido `libqwayland.so`), así que ni siquiera hizo falta el paquete `qt6-wayland` del sistema.
- `ydotoold` (servicio de usuario, ya venía instalado como paquete `ydotool`): habilitado con `systemctl --user enable --now ydotool.service`. No necesitó sudo — el ACL de `/dev/uinput` ya daba `rw-` a `manuelcarvajal` (probablemente vía regla udev de CachyOS con tag `uaccess` para la sesión activa).
- `wl-clipboard` (`wl-copy`/`wl-paste`) — ya venía instalado.

Nada quedó pendiente de sudo.

## Estado funcional verificado en vivo

- ✅ Arranca sin crash, se mantiene estable (CPU/mem bajos, probado 35s+ corriendo).
- ✅ Captura de texto en tiempo real (`wl-copy` externo → aparece en `nexus.sqlite` en <2s).
- ✅ Captura de imágenes (PNG vía `wl-copy -t image/png` → capturado con `kind=image`).
- ✅ Escritura al portapapeles (`PasteService.write_to_clipboard` → verificado con `wl-paste`).
- ✅ `ydotool key` (paste sintético) ejecuta sin error.
- ✅ Atajo global `Meta+Shift+V` registrado contra kglobalaccel real.
- ✅ Persistencia SQLite en `~/.local/share/nexus/nexus.sqlite` (ruta XDG).
- ✅ Autostart instalado (`~/.config/autostart/nexus-linux.desktop`).
- ✅ Launcher instalado (`~/.local/share/applications/nexus-linux.desktop`).

## Pendiente / no verificado aún (requiere interacción humana real)

- Paste sintético (`ydotool`) pegando de verdad dentro de una app enfocada (Konsole, Dolphin, navegador) — el comando se ejecuta sin error pero nadie ha confirmado visualmente el resultado.
- Ventana principal (`MainWindow`) abierta y usada con mouse/teclado real — clic en un elemento, búsqueda, menú contextual (anclar/eliminar).
- Icono de bandeja visible y funcional en el panel de KDE (el proceso registra un `QSystemTrayIcon`, pero no se confirmó visualmente que aparezca en el system tray de Plasma).
- Atajo `Meta+Shift+V` presionado de verdad por un humano (solo se verificó que el registro D-Bus fue aceptado, no que dispare el callback al presionarlo).
- Lanzador desde el menú de aplicaciones de KDE (¿aparece "Nexus" al buscar en el launcher?).
- **Nexus Stack no está cableado a la UI todavía.** `stack.py` existe y replica la lógica FIFO/LIFO del original, pero no hay atajo ni ventana que lo exponga — pendiente de una próxima iteración.
- Purga de retención (30 días) — lógica implementada (`purge_older_than`), corre cada 6h, no se ha probado con datos viejos reales.

## Seguridad / datos

- El historial de clips de macOS (`Nexus-original/data`, 182M) **no se transfirió** a Erwin — es información potencialmente sensible (Fase 10/11 del encargo). Erwin arranca con una base de datos vacía y construye su propio historial desde cero.
- Ningún contenido de portapapeles se envió a servicios externos ni se procesó con IA en este trabajo — solo código y metadatos de longitud/tipo se usaron para depuración (ej. `length(image_data)`), nunca el contenido en texto plano de nada sensible.

## Rollback

Ver `uninstall.sh` — elimina el launcher, el autostart y el venv. **Nunca** toca `~/.local/share/nexus` (tu historial) salvo que pases `--purge-data` explícitamente. El código fuente en `~/Projects/Nexus-linux` tampoco se toca; para quitarlo del todo, `rm -rf ~/Projects/Nexus-linux` en Erwin.
