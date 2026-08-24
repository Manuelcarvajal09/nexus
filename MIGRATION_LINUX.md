# Migración de Nexus a Linux (Erwin)

Estado: 2026-08-24. Core funcional, probado por Manuel en Erwin real (CachyOS, KDE Plasma 6, Wayland). Nexus Stack con UI propia. Rediseño visual aplicado (tema "midnight teal", ver `styles.py`).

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

**Estado real tras prueba humana (2026-08-24): NO funciona.** Manuel probó `Meta+Shift+V` (la tecla Meta es la tecla Windows/⊞) y varias combinaciones más — ninguna abrió el panel. Investigación adicional:
- El archivo `~/.config/kglobalshortcutsrc` sí queda con la entrada correcta (`toggle-main-panel=Meta+Shift+V,none,...`), o sea el *binding* se guarda bien.
- Pero `busctl --user introspect org.kde.kglobalaccel /component/nexus_linux` falla con "No such object path", incluso *mientras* el proceso que acaba de registrarlo sigue vivo y conectado — probado con `busctl` (proceso de un solo uso, se desconecta al terminar) y también con una conexión D-Bus persistente propia vía `dbus-next` (librería Python pura, sin necesidad de headers de sistema) que se queda corriendo con un loop `asyncio` — mismo resultado en ambos casos. `allComponents` sí lista `/component/nexus_linux`, pero cualquier llamada directa a ese path individual falla. No se logró aislar la causa exacta en el tiempo disponible; podría ser una particularidad de esta versión de `kglobalaccel` en CachyOS.
- **No bloqueante**: se comprobó que el ícono de bandeja SÍ funciona (confirmado por Manuel, prueba manual 1) y es la vía de apertura confiable. Se agregó además un atajo local `Ctrl+Shift+C` (solo funciona con una ventana de Nexus ya enfocada, no es un atajo global de sistema) para saltar directo a Nexus Stack.
- **Alternativa recomendada si Manuel quiere un atajo de teclado real**: usar el editor nativo de KDE (Ajustes del Sistema → Atajos → Atajos personalizados) para crear un atajo que ejecute un comando — esa vía sí es 100% confiable porque pasa por la UI real de KDE en vez de la API D-Bus de bajo nivel. Pendiente de implementar si lo pide.

## Dependencias instaladas en Erwin

Todo sin `sudo` (ver Fase 12 del encargo — se evitó bloquear la migración):
- `PySide6` 6.11.2 — instalado en un venv dedicado (`Nexus-linux/.venv`), no a nivel de sistema. `qt6-base`/`qt6-tools` del sistema ya estaban presentes; PySide6 trae sus propios plugins Qt (incluido `libqwayland.so`), así que ni siquiera hizo falta el paquete `qt6-wayland` del sistema.
- `ydotoold` (servicio de usuario, ya venía instalado como paquete `ydotool`): habilitado con `systemctl --user enable --now ydotool.service`. No necesitó sudo — el ACL de `/dev/uinput` ya daba `rw-` a `manuelcarvajal` (probablemente vía regla udev de CachyOS con tag `uaccess` para la sesión activa).
- `wl-clipboard` (`wl-copy`/`wl-paste`) — ya venía instalado.

Nada quedó pendiente de sudo.

## Estado funcional verificado (código + prueba humana real de Manuel, 2026-08-24)

- ✅ Arranca sin crash, estable, sobrevive reinicios (autostart confirmado: el log muestra arranques automáticos en sesiones nuevas).
- ✅ Captura de texto/imagen en tiempo real.
- ✅ Escritura al portapapeles + historial persistente — **confirmado por Manuel** (prueba manual 1: copiar "uno"/"dos", reabrir Nexus, ambos aparecen).
- ✅ Paste real (`ydotool`) dentro de una app enfocada — **confirmado por Manuel** (prueba manual 2: pegar funciona).
- ✅ Ícono de bandeja + lanzador en el menú de aplicaciones de KDE — **confirmado por Manuel** (prueba manual 4). Verificado también por D-Bus: el tray expone correctamente `org.kde.StatusNotifierItem` con `Activate` funcional.
- ✅ Nexus Stack: lógica FIFO/LIFO + ventana propia (`StackWindow`), abre desde el menú de la bandeja ("Nexus Stack") o `Ctrl+Shift+C` con Nexus enfocado. Recolecta capturas mientras está abierta, botón "Pegar siguiente", clic derecho para eliminar, toggle FIFO/LIFO.
- ✅ Rediseño visual: tema oscuro "midnight teal" (adaptado de `Material3Theme.swift` del original) vía `styles.py` — fondo azul-marino, cards redondeadas, acento cian, tipografía consistente. Verificado visualmente con captura de pantalla de la ventana real.
- ❌ Atajo global `Meta+Shift+V` — **confirmado roto por Manuel** (prueba manual 3). Ver hallazgo #3 arriba para el detalle de la investigación.
- ⏳ Purga de retención (30 días) — implementada, corre cada 6h, no probada aún con datos viejos reales (no ha pasado suficiente tiempo).
- ✅ **Pinboards** (`pinboard_sidebar.py`): tableros con nombre + color/emoji, un mismo clip puede vivir en varios a la vez (igual que `Pinboard.swift` — no es un simple booleano "pinned"), exentos de la purga de 30 días. Sidebar de 160px con "Historial" + lista de boards, botón "+" para crear, clic derecho para renombrar/cambiar ícono/eliminar. Desde un clip: clic derecho → "Agregar a pinboard" (checkbox por board). Probado en vivo: creación, membresía, filtrado por board, y exención de retención — los 4 verificados por código, más confirmación visual de la UI.
- **2026-08-24, segunda vuelta tras feedback de Manuel**: el "+" original era un botón de 24px casi invisible (estilo `flat`, texto gris apagado) y todo dependía de clic derecho, sin ninguna pista de que existiera. Rehecho: botón "+ Nuevo pinboard" grande y con color de acento al fondo del sidebar, texto de ayuda visible ("Clic derecho en un pinboard para editar, mover o eliminar"), y en la lista principal dos botones explícitos "📌 Agregar a pinboard" / "Eliminar" (se habilitan al seleccionar un item) — así ya no depende solo de saber hacer clic derecho. Se agregó también reordenar boards (Mover arriba/abajo en el menú contextual), que antes no existía en absoluto.
- **Simplificado vs. el original** (documentado, no pendiente): sin drag-and-drop para arrastrar clips a un board (se usa el botón/menú "Agregar a pinboard" en su lugar), y el editor de ícono usa una lista de emojis sugeridos en vez del selector completo de 20 colores + grid. Si los quieres, se agregan después.

## Seguridad / datos

- El historial de clips de macOS (`Nexus-original/data`, 182M) **no se transfirió** a Erwin — es información potencialmente sensible (Fase 10/11 del encargo). Erwin arranca con una base de datos vacía y construye su propio historial desde cero.
- Ningún contenido de portapapeles se envió a servicios externos ni se procesó con IA en este trabajo — solo código y metadatos de longitud/tipo se usaron para depuración (ej. `length(image_data)`), nunca el contenido en texto plano de nada sensible.
- **Nota 2026-08-24**: para verificar visualmente el diseño se usan capturas de pantalla remotas (`spectacle -a`, ventana activa) en Erwin. Manuel confirmó que esto no es un problema — su historial real de portapapeles puede aparecer en esas capturas durante la verificación. Aun así, cada captura se borra del scratchpad inmediatamente después de revisarla (no se conservan ni se comparten).

## Rollback

Ver `uninstall.sh` — elimina el launcher, el autostart y el venv. **Nunca** toca `~/.local/share/nexus` (tu historial) salvo que pases `--purge-data` explícitamente. El código fuente en `~/Projects/Nexus-linux` tampoco se toca; para quitarlo del todo, `rm -rf ~/Projects/Nexus-linux` en Erwin.
