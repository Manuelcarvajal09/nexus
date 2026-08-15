# Nexus

Gestor de portapapeles para macOS. App de barra de menús (sin icono en el Dock).

## Uso

| Atajo | Acción |
|---|---|
| ⇧⌘V | Panel principal: historial, búsqueda, pinboards |
| ⇧⌘C | Nexus stack: sesión de recolección (ver abajo) |
| ↩ | Pega el item seleccionado en la app activa |
| ⌘1–9 | Pegado rápido por posición |
| ⎋ / ✕ | Cierra el panel |

### Nexus stack

1. Pulsa ⇧⌘C: se abre vacío, anclado a la derecha y **siempre encima de todo**.
2. Copia con ⌘C en cualquier app: cada copia se añade al stack.
3. Pega con ⌘V donde quieras: cada pegado consume el siguiente item
   (FIFO por defecto; el botón ↑↓ cambia a LIFO).
4. Al pegar el último item, la ventana se cierra sola.

Todas las ventanas son redimensionables y recuerdan su tamaño y posición.

- **Doble clic** en una tarjeta = pegar. **Arrastra** una tarjeta a un pinboard del sidebar para fijarla.
- Los items del historial se borran automáticamente a los **30 días**; los pinboards son **permanentes**.
- 5 temas intercambiables en Ajustes: Liquid Glass, Minimalista, Material 3 Expressive, Storem y Tech Neon.
- Los atajos son editables en Ajustes, junto con arranque al login, ignorar gestores de contraseñas y limpieza manual.

## Permisos

La primera vez que pegues, macOS pedirá permiso de **Accesibilidad**
(Ajustes del Sistema → Privacidad y seguridad → Accesibilidad → Nexus).
Sin él, Nexus copia al portapapeles pero no puede pulsar ⌘V por ti.

## Datos

- Historial: `~/Documents/Nexus/data/Nexus.sqlite` (Core Data, local)
- Configuración: UserDefaults

## Build

```sh
./build.sh   # compila con swiftc (Command Line Tools) y genera Nexus.app
```

Notas técnicas:

- Esta máquina solo tiene Command Line Tools (sin Xcode), por lo que el build
  usa `swiftc` directamente en lugar de `xcodebuild`. `Nexus.xcodeproj` está
  incluido y funciona si instalas Xcode (`xcodebuild -scheme Nexus`).
- La persistencia usa **Core Data** (la base de SwiftData) en vez de SwiftData:
  el plugin de macros `@Model` de SwiftData solo se distribuye con Xcode
  completo y no puede compilarse con las Command Line Tools. La API interna
  (`StorageService`) y la ubicación de los datos son las especificadas.
- Compilado contra el SDK de macOS 26.5 (el SDK 27 beta requiere plugins de
  macros de SwiftUI exclusivos de Xcode). Target mínimo: macOS 14.0, arm64.
