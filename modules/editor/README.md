# Modulo Editor (Equipo Rojo)

**Equipo responsable**: Equipo Rojo (Víctor Gael Solorzano Sánchez, Cesar Josué Soto Langarica, Claudio Nathaniel Suárez del Real Ramírez)  
**Referencia**: Arduino IDE 2.3.10 y Espressif ESP-IDF — Proyecto ESP32 IDE  
**Version**: 1.0.0  

Módulo plug-in del IDE ESP32 que implementa la experiencia completa de edición de código fuente C/C++ (Arduino y Espressif ESP-IDF) con soporte íntegro para el menú **Edit**, atajos de teclado unificados, resaltado de sintaxis adaptable por tema (`TokensIde`: Oscuro, Claro y Alto Contraste), búsqueda/reemplazo circular y persistencia en SQLite.

---

## Estructura

```
modules/editor/
├── backend/                  # Paquete Python: editor_backend (PEP 420, sin __init__.py)
│   ├── editor_backend/
│   │   ├── modulo.py         # API pública: registrar(app)
│   │   ├── routes.py         # 6 Endpoints FastAPI (/api/v1/editor/*)
│   │   ├── models.py         # Entidades de dominio
│   │   └── controllers/      # Format, Search (regex + historial SQLite) y Config (SQLite)
│   ├── pruebas/unitarias/    # Suite pytest (12 pruebas, 92% cobertura)
│   └── pyproject.toml
├── frontend/                 # Paquete Dart/Flutter: editor_ui
│   ├── lib/
│   │   ├── editor_ui.dart    # Export público del paquete
│   │   ├── modulo_editor.dart # Implementa ModuloIde (id: 'editor')
│   │   ├── nucleo/           # EditManager, SearchManager, SyntaxHighlighter, EditorState, ShortcutManager
│   │   ├── servicios/        # ApiEditor (cliente HTTP REST)
│   │   └── ui/               # VistaEditor, MenuEditWidget, FindReplaceBar, diálogos
│   ├── test/                 # Suite completa TC-001..TC-026 en Flutter
│   └── pubspec.yaml
└── README.md
```

---

## Distribución de Responsabilidades (Equipo Rojo)

| Integrante | Rol | Responsabilidades Principales |
|---|---|---|
| **Víctor** | **Dev A** | Núcleo del editor, Sistema Undo/Redo con agrupación por palabras (`EditManager`), Comment / Uncomment, Auto Format e integración del menú Edit. |
| **César** | **Dev B** | Resaltado de sintaxis C/C++/Arduino/ESP-IDF adaptable por tema (`CppSyntaxHighlighterController`), Cut/Copy/Paste, Copy for Forum (Markdown), motor de búsqueda y rendimiento. |
| **Nathaniel** | **Dev C** | Configuración de atajos (`EditorShortcutWrapper`), Select All, Go to Line (`DialogoIrALinea`), Indentación, interfaz Find/Replace y Replace in Files, zoom de fuente y plan de pruebas `TC-001`..`TC-026`. |

---

## Decisiones Técnicas Cerradas (Sección 29 del Documento de Diseño)

| Decisión | Definición Acordada e Implementada |
|---|---|
| **Motor del editor** | Controlador nativo extensible de Flutter (`CppSyntaxHighlighterController extends TextEditingController`), compatible multiplataforma (Web, Windows, Linux, macOS), licencia BSD/MIT, sin dependencias WebView pesadas e integrado con `TokensIde`. |
| **Atajos de teclado** | `Ctrl+Z` (Undo), `Ctrl+Y` / `Ctrl+Shift+Z` (Redo), `Ctrl+X` (Cut), `Ctrl+C` (Copy), `Ctrl+V` (Paste), `Ctrl+A` (Select All), `Ctrl+G` (Go to Line), `Ctrl+/` (Comment/Uncomment), `Ctrl+]` (Increase Indent), `Ctrl+[` (Decrease Indent), `Shift+Alt+F` (Auto Format), `Ctrl+F` (Find), `F3` (Find Next), `Shift+F3` (Find Previous), `Ctrl+E` (Use Selection for Find), `Ctrl+Shift+F` (Replace in Files), `Esc` (Cerrar búsqueda), `Ctrl+=` (Increase Font Size), `Ctrl+-` (Decrease Font Size). |
| **Go to Line** | Numeración basada en `1` (`1..totalLineas`). Si el valor es inválido o fuera de rango, `goToLine` retorna `false` sin mutar el cursor y `DialogoIrALinea` muestra mensaje de validación. |
| **Find Next / Previous** | Navegación circular determinista (`(i + 1) % total` y `(i - 1 + total) % total`); cuando hay `0` coincidencias muestra `"Sin resultados"` sin bloquear el editor. |
| **Auto Format** | Unidad estándar de `2` espacios configurables (`1..8`), directivas `#` alineadas a columna `0`, ajuste estructural por bloques `{ }` y preservación de comentarios multilínea `/* ... */` (con soporte opcional de `clang-format` en backend). |
| **Replace in Files** | Restringido a extensiones de código (`.ino`, `.cpp`, `.c`, `.h`, `.hpp`, `.txt`), excluyendo directorios ocultos, `build`, `venv` y `node_modules`, soportando sensibilidad a mayúsculas, palabra completa (`\b...\b`) y secuencias escapadas C (`\n`, `\t`). |
| **Copy for Forum** | Bloque cercado Markdown con identificador `cpp`: ```` ```cpp\n<código>\n``` ````. |
| **Límites de fuente** | Base `14 pt`, mínimo `8 pt`, máximo `36 pt`, incremento/decremento de `2 pt` (puramente visual). |
| **Rendimiento** | Validado con archivos de `2,500+` líneas C/ESP-IDF con umbral `< 1,000 ms` (observado `~34 ms` en backend). |

---

## Endpoints REST (`/api/v1/editor`)

| Método | Ruta | Descripción |
|---|---|---|
| `POST` | `/formato` | Formatea código C/C++/Arduino/ESP-IDF respetando `tab_size`. |
| `POST` | `/buscar-archivos` | Busca coincidencias en archivos del proyecto (`sensible_mayusculas`, `palabra_completa`). |
| `POST` | `/reemplazar-archivos` | Reemplaza coincidencias dentro del alcance permitido y registra en historial. |
| `GET` | `/historial-busqueda` | Consulta las operaciones recientes almacenadas en `editor_historial_busqueda`. |
| `GET` | `/configuracion` | Obtiene la configuración activa desde `editor_configuracion` en SQLite (con fallback en memoria). |
| `PUT` | `/configuracion` | Actualiza y persiste la configuración del editor validando rangos seguros. |
