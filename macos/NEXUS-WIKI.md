# Nexus — Documentación completa (wiki)

> **Propósito de este documento**: que cualquier persona o IA pueda entender qué es
> Nexus, cómo funciona por dentro, dónde están sus datos, y cómo reconstruirla e
> instalarla desde cero en otra Mac. Última actualización: 2026-07-05.

---

## 1. Qué es Nexus

Nexus es un **gestor de portapapeles para macOS** hecho a medida para Manuel
(carvajalescalera@gmail.com). Es una app de **barra de menús** (sin icono en el
Dock, sin ventana principal tradicional) escrita en **Swift + SwiftUI**, sin
ninguna dependencia externa.

- **Bundle ID**: `mx.com.storem.nexus`
- **Ubicación del proyecto**: `~/Documents/Nexus/`
- **App compilada**: `~/Documents/Nexus/Nexus.app`
- **Requisito mínimo**: macOS 14.0, Apple Silicon (arm64)

### Funcionalidades

| Función | Atajo | Descripción |
|---|---|---|
| Monitor de portapapeles | (automático) | Captura texto, URLs, imágenes y archivos cada 0.5 s, con dedupe y metadata (app de origen, fecha, tipo) |
| Panel principal | ⇧⌘V | Historial con búsqueda en tiempo real, grid de tarjetas, sidebar de pinboards, scroll infinito |
| Pegar item | ↩ (Enter) o doble clic | Pega en la app activa (sintetiza ⌘V) |
| Pegado rápido | ⌘1–⌘9 | Pega el item n del grid |
| Nexus stack | ⇧⌘C | Sesión de recolección (ver abajo) |
| Cerrar paneles | ⎋ / botón ✕ / repetir atajo | — |
| Pinboards | sidebar + drag&drop | Tableros permanentes con color; sus items NO caducan |
| Retención | (automático) | El historial se borra a los 30 días, al arrancar la app; los pinboards nunca |
| Temas | Ajustes | 5 temas + modo Sistema/Claro/Oscuro |
| Ajustes | menú de barra → Ajustes… | Tema, apariencia, atajos editables, arranque al login, ignorar gestores de contraseñas, vaciar historial |

### Flujo del Nexus stack (⇧⌘C)

1. Se abre **vacío**, anclado al borde derecho, **siempre encima** de todas las ventanas (nivel `statusBar`).
2. Todo lo que se copie con ⌘C (en cualquier app) mientras esté abierto se añade a la lista.
3. Cada ⌘V real del usuario consume el siguiente item (FIFO por defecto; botón ↑↓ = LIFO). El portapapeles siempre tiene precargado el item que toca.
4. Al pegar el último item, la ventana **se cierra sola**. Cada apertura inicia una sesión nueva.
5. La detección de ⌘V usa un monitor global de teclado → **requiere permiso de Accesibilidad**. Si falta, el stack muestra un aviso naranja con botón directo a Ajustes del Sistema y se auto-reactiva al concederlo (chequeo cada 2 s).

### Los 5 temas

1. **Liquid Glass** — vidrio real de macOS estilo Control Center: blur del fondo, tarjetas `ultraThinMaterial`, borde blanco luminoso, acento azul del sistema. Adaptativo claro/oscuro.
2. **Minimalista** — plano y sobrio. Adaptativo (claro `#F5F5F5` / oscuro `#1A1A1A`).
3. **Material 3 Expressive** — "midnight teal" (estilo Auralis): fondo Midnight Navy `#0A0F1A`, vidrio teñido Ocean Teal `#0D5B63`, acentos Cyan Glow `#00E6F0` y Mist Aqua `#7EF7E6`, texto Soft Ice Gray `#E6F1F3`, glow ambiental, radios orgánicos variables (28/20/24/32/16). **Siempre oscuro**.
4. **Storem** — Obsidian `#080807` con acentos Champagne `#D8B273` / Antique Gold `#B8943C`, títulos serif, oro ≤10% de superficie. **Siempre oscuro**.
5. **Tech Neon** — navy `#0A0E27` con cian/verde/magenta neón, monospace, glow pulsante. **Siempre oscuro**.

---

## 2. Dónde viven los datos ("credenciales" y estado)

Nexus **no usa contraseñas, cuentas ni servicios en la nube**. Todo es local:

| Qué | Dónde |
|---|---|
| Historial y pinboards | `~/Documents/Nexus/data/Nexus.sqlite` (+ `-wal`, `-shm`, y `.Nexus_SUPPORT/` para blobs de imágenes) — Core Data |
| Configuración (tema, apariencia, atajos, toggles) | `UserDefaults` del dominio `mx.com.storem.nexus` (claves con prefijo `nexus.*`) |
| Tamaño/posición de ventanas | `UserDefaults` (autosave `NexusMainPanel`, `NexusStackPanel`) |
| Certificado de firma | Llavero de inicio de sesión, identidad **"Nexus Local Signing"** (ver §4) |
| Permiso del sistema | Accesibilidad (Privacidad y seguridad → Accesibilidad → Nexus) |

**Backup de datos personales**: copiar la carpeta `~/Documents/Nexus/data/` con la app cerrada.

---

## 3. Arquitectura del código

Proyecto SwiftUI puro (sin paquetes externos). Estructura en `~/Documents/Nexus/`:

```
Nexus/
├── build.sh                  ← script de build oficial (ver §5)
├── Package.swift             ← manifiesto SPM (alternativo)
├── Nexus.xcodeproj/          ← proyecto Xcode (formato sincronizado, por si se instala Xcode)
├── Support/Info.plist        ← LSUIElement=true (menu bar app), bundle id, mín. macOS 14
├── README.md · NEXUS-WIKI.md
└── Nexus/                    ← código fuente
    ├── App/
    │   ├── NexusApp.swift            ← @main; arranca NSApplication con AppDelegate
    │   ├── AppDelegate.swift         ← status item + menú, crea/togglea los 3 paneles, ciclo de vida
    │   └── KeyboardShortcuts.swift   ← hotkeys globales con Carbon (RegisterEventHotKey), editables, persistidos en UserDefaults
    ├── Models/
    │   ├── ClipItem.swift            ← NSManagedObject: contentHash(SHA256, dedup), createdAt, typeRaw(text/url/image/file), textContent, imageData, sourceApp*, pinboard?
    │   ├── Pinboard.swift            ← NSManagedObject: name, colorHex, createdAt, items (inversa)
    │   └── Theme.swift               ← NexusTheme (5 casos), ThemeSpec (paleta/fuentes/radios/flags), AppearanceMode, Color.dynamic(light:dark:), Color(hex:)
    ├── Services/
    │   ├── ClipboardMonitor.swift    ← Timer 0.5s sobre NSPasteboard.changeCount; extrae archivo>imagen>texto/URL; ignora tipos "concealed" y gestores de contraseñas (opcional); postea .nexusClipboardChanged
    │   ├── StorageService.swift      ← Core Data con MODELO PROGRAMÁTICO (sin .xcdatamodeld); CRUD, búsqueda paginada, retención 30 días, vaciado
    │   └── ThemeManager.swift        ← ObservableObject: tema actual + AppearanceMode (aplica NSApp.appearance)
    ├── Views/
    │   ├── MainPanel.swift           ← panel ⇧⌘V (600×800, mín 520×480); grid 2 columnas, búsqueda, teclado (monitor local: ⎋/↩/flechas/⌘1-9); VisualEffectBlur
    │   ├── PasteStack.swift          ← Nexus stack ⇧⌘C (300×400, mín 260×300); sesión de recolección; monitor GLOBAL de ⌘V para consumir; banner de permiso
    │   ├── SettingsWindow.swift      ← Form: tema, modo Sistema/Claro/Oscuro, HotkeyRecorder, login item (SMAppService), toggle gestores de contraseñas, vaciar historial, estado del permiso
    │   ├── Components/               ← ClipItemCard (tarjeta con preview/pin/⌘n/drag), PinboardSidebar (CRUD tableros, drop), SearchBar
    │   └── Themes/                   ← 5 archivos, cada uno un `static let spec = ThemeSpec(...)`
    └── Utilities/
        ├── Constants.swift           ← rutas, claves UserDefaults, notificaciones, lista de gestores de contraseñas
        └── Utilities.swift           ← FloatingPanel (NSPanel borderless+nonactivating+resizable, autosave de frame), PasteService (copia + ⌘V sintético vía CGEvent; flag anti-doble-consumo), helpers
```

### Decisiones técnicas importantes (el "porqué")

1. **Core Data en lugar de SwiftData**: la Mac original solo tiene Command Line
   Tools (sin Xcode), y el plugin de macros `@Model` de SwiftData **solo se
   distribuye con Xcode completo** — es imposible de compilar con CLT. Core Data
   es la base sobre la que está construido SwiftData; el modelo se define
   programáticamente en `StorageService.managedObjectModel` (no hay archivo
   `.xcdatamodeld`).
2. **Se compila con `swiftc` directo, no con `xcodebuild`** (que también exige
   Xcode). `build.sh` lo hace todo. El `.xcodeproj` incluido funciona si algún
   día se instala Xcode.
3. **SDK fijado a macOS 26.x**: el SDK 27 (beta) convierte `@State` de SwiftUI en
   macro con plugin exclusivo de Xcode; con CLT no compila. `build.sh` elige
   automáticamente el SDK más nuevo que funcione (26.5 → 26 → default).
4. **Paneles no-activantes** (`nonactivatingPanel`): los paneles reciben teclado
   sin activar Nexus, así la app destino sigue en primer plano y el ⌘V sintético
   le llega a ella.
5. **Pegado automático** = escribir al portapapeles + CGEvent de ⌘V → requiere
   Accesibilidad. Sin permiso, Nexus solo copia y el usuario pega manualmente.
6. **Detección de pegado del stack** = `NSEvent.addGlobalMonitorForEvents(.keyDown)`
   → también requiere Accesibilidad (sin él macOS no entrega los eventos y el
   stack no avanza — síntoma clásico).
7. **Idioma 5 de Swift** (`-swift-version 5`) para evitar el modo estricto de
   concurrencia de Swift 6.

---

## 4. Firma de código (la parte más delicada)

**Problema**: con firma ad-hoc (`codesign -s -`), la identidad de la app cambia en
cada build → macOS invalida el permiso de Accesibilidad silenciosamente (el
interruptor se ve activado pero no funciona).

**Solución instalada**: un certificado autofirmado local llamado
**"Nexus Local Signing"** (RSA 2048, válido 10 años desde 2026-07-05), guardado en
el llavero de inicio de sesión y marcado como confiable para firma de código.
`build.sh` firma con él, la identidad es estable y el permiso se concede **una sola vez**.

- **No borrar** "Nexus Local Signing" del Acceso a Llaveros. Si se borra,
  `build.sh` avisa y cae a firma ad-hoc (vuelve el problema).
- No hay contraseñas que recordar: el certificado vive en el llavero.

**Cómo recrearlo en una Mac nueva** (o si se perdió) — ejecutar en Terminal:

```sh
cd /tmp
openssl req -x509 -newkey rsa:2048 -days 3650 -nodes \
  -keyout nexus-key.pem -out nexus-cert.pem \
  -subj "/CN=Nexus Local Signing" \
  -addext "keyUsage=critical,digitalSignature" \
  -addext "extendedKeyUsage=critical,codeSigning" \
  -addext "basicConstraints=critical,CA:false"
# El llavero de macOS solo acepta PKCS12 "legacy":
openssl pkcs12 -export -legacy -out nexus.p12 \
  -inkey nexus-key.pem -in nexus-cert.pem \
  -passout pass:nexuslocal -name "Nexus Local Signing"
security import nexus.p12 -k ~/Library/Keychains/login.keychain-db \
  -P nexuslocal -T /usr/bin/codesign
security add-trusted-cert -p codeSign \
  -k ~/Library/Keychains/login.keychain-db nexus-cert.pem   # pide tu contraseña
rm nexus-key.pem nexus-cert.pem nexus.p12
```

> Nota: al ser un certificado NUEVO, macOS pedirá el permiso de Accesibilidad una
> vez más. Es normal. Alternativa para conservar la identidad exacta: exportar
> "Nexus Local Signing" desde Acceso a Llaveros como .p12 en la Mac vieja e
> importarlo en la nueva (doble clic).

---

## 5. Cómo compilar / instalar desde cero (Mac nueva)

**Requisitos**: macOS 14+, Apple Silicon, y las Command Line Tools
(`xcode-select --install`). NO hace falta Xcode completo.

```sh
# 1. Restaurar el código (desde el backup zip o desde donde esté guardado)
unzip Nexus-backup-*.zip -d ~/Documents/     # debe quedar en ~/Documents/Nexus/

# 2. (Recomendado) Crear el certificado de firma — comandos del §4

# 3. Compilar
cd ~/Documents/Nexus && ./build.sh
#    → genera build/Release/Nexus.app y lo copia a ~/Documents/Nexus/Nexus.app

# 4. Abrir
open ~/Documents/Nexus/Nexus.app
```

**Después de abrirla por primera vez**:
1. Aparece el icono en la barra de menús (dos cuadrados punteados).
2. Conceder **Accesibilidad** cuando lo pida (Privacidad y seguridad →
   Accesibilidad → activar Nexus). Necesario para pegado automático y para que
   el Nexus stack detecte los ⌘V.
3. (Opcional) Ajustes → activar "Abrir Nexus al iniciar sesión".
4. (Opcional) Restaurar el historial: con la app cerrada, copiar la carpeta
   `data/` del backup a `~/Documents/Nexus/data/`.

---

## 6. Solución de problemas

| Síntoma | Causa | Arreglo |
|---|---|---|
| El stack no avanza al pegar, aunque Accesibilidad "está activado" | Permiso fantasma: la firma cambió y el permiso apunta a la app vieja | `tccutil reset Accessibility mx.com.storem.nexus`, relanzar Nexus y conceder de nuevo. Con el certificado del §4 esto ya no debería pasar |
| `build.sh` dice "certificado 'Nexus Local Signing' no encontrado" | El cert no está en el llavero | Recrearlo (§4) |
| Errores de compilación "external macro ... SwiftDataMacros/SwiftUIMacros not found" | Se intentó compilar SwiftData o contra el SDK 27 con solo CLT | Usar `build.sh` tal cual (elige SDK 26.x); no migrar a SwiftData sin Xcode |
| No pega automáticamente (solo copia) | Falta Accesibilidad | Concederla; Ajustes → Permisos muestra el estado |
| La app no arranca tras cambiar el esquema de datos | Store incompatible | Nexus lo borra y recrea solo; si no, eliminar `~/Documents/Nexus/data/` (se pierde el historial) |
| No captura lo copiado desde 1Password/Bitwarden/etc. | Toggle "Ignorar gestores de contraseñas" activado (por defecto) | Ajustes → Comportamiento |

---

## 7. Backup

- **Código**: zip del proyecto sin artefactos: carpetas `Nexus/`, `Support/`,
  `Nexus.xcodeproj/`, más `build.sh`, `Package.swift`, `README.md`,
  `NEXUS-WIKI.md`. (Existe `~/Documents/Nexus-backup-<fecha>.zip` generado con esto.)
- **Datos personales**: carpeta `data/` (historial/pinboards) — copiar aparte si
  se quiere conservar; contiene todo lo copiado, tratarla como información sensible.
- **Certificado**: exportable desde Acceso a Llaveros ("Nexus Local Signing" →
  clic derecho → Exportar) como .p12 con contraseña; o simplemente recrearlo (§4).
- La app compilada (`Nexus.app`, `build/`) **no necesita backup**: se regenera
  con `./build.sh`.

## 8. Historial de desarrollo (contexto para IAs)

- Creada el 2026-07-05 con Claude Code, íntegramente en esta Mac (sin Xcode).
- La spec original pedía SwiftData y xcodebuild; se sustituyeron por Core Data y
  swiftc por las limitaciones de toolchain explicadas en §3 (equivalencia
  funcional completa).
- El Nexus stack empezó mostrando el historial reciente con pegado por Enter;
  se rediseñó a "sesión de recolección" (abre vacío, ⌘C añade, ⌘V real consume,
  auto-cierre) a petición del usuario.
- Liquid Glass se rediseñó para imitar el Control Center de macOS 26; Material 3
  Expressive se rediseñó con la paleta "midnight teal" (§1) a partir de
  referencias visuales del usuario.
- Preferencias del usuario conocidas: interfaz en español, apps de barra de menús
  limpias, estética Apple-like, no quiere re-conceder permisos repetidamente.

---

## 9. Mantenimiento 1.1.0 (2026-08-15)

- El source oficial ahora está protegido por Git. Los datos `data/`, sus backups,
  bundles y productos de build se excluyen deliberadamente.
- `StorageService` conserva el store si Core Data no logra abrirlo; ya no borra
  silenciosamente `Nexus.sqlite` como recuperación ante un esquema incompatible.
- Los cards del panel principal y las filas de Nexus Stack exportan contenido
  nativo al arrastrar: texto, URL, PNG o URL de archivo. Los hashes solo viajan
  dentro del proceso para el drop a pinboards.
- Nexus Stack permite seleccionar una fila, eliminarla mediante menú contextual
  o Delete/Backspace, y persiste ese borrado en Core Data.
- El icono de la barra de menús usa `NexusStatusIcon`, derivado de
  `Brand/Icono_nexus.png` e incluido en el bundle a 18x18 y 36x36. La imagen se
  marca como template para que macOS la adapte al estado de la barra.
- El build oficial es `./build.sh --release`; `--test` deja un bundle separado y
  `--install` es la única modalidad que sustituye `Nexus.app`.
