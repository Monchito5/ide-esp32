# Reporte de Validación Técnica — Módulo Editor (Equipo Rojo)

**Fecha de actualización**: 2 de diciembre de 2026  
**Rama**: `feature/editor-cierre-equipo-rojo` (basada en `develop`)  
**Equipo responsable**: Equipo Rojo (Víctor Gael Solorzano Sánchez, Cesar Josué Soto Langarica, Claudio Nathaniel Suárez del Real Ramírez)  
**Proyecto**: ESP32 IDE (Referencia: Arduino IDE 2.3.10 y Espressif ESP-IDF)  

---

## 1. Resumen Ejecutivo y Transparencia de Alcance

Este reporte documenta el estado real del **Módulo Editor (`modules/editor`)** tras aplicar todas las correcciones internas derivadas de la auditoría técnica (`C2`–`C4`, `A1`–`A10`, `M1`–`M12`).

> [!IMPORTANT]
> **Alcance deliberado de esta rama (Hallazgo C1):**  
> Por instrucción explícita del equipo, esta rama **no modifica** `core/frontend/lib/ui/layout/layout_principal.dart` ni `apps/ide/`. Por lo tanto, `ModuloEditor` / `VistaEditor` está implementado y probado como paquete plug-in desacoplado (`editor_ui`), pero **su montaje final dentro del área principal de `LayoutPrincipal` queda pendiente** para la fase de integración con el equipo propietario del shell.

> [!NOTE]
> **Estado real de ejecución de pruebas en este entorno:**  
> - **Backend Python (`pytest`)**: **Ejecutado y verificado localmente** (`12/12 PASSED`, cobertura global en `editor_backend`: **86%**).  
> - **Frontend Flutter (`flutter test`)**: **Implementado y auditado estáticamente**, pero **NO ejecutado localmente** porque el SDK de Flutter/Dart no está instalado en este equipo. Su validación definitiva corre en GitHub Actions (`.github/workflows/ci-dart.yml`).

---

## 2. Remediaciones Aplicadas de la Auditoría

| ID | Severidad | Corrección Implementada |
|---|---|---|
| **C1** | Crítico | Documentado con transparencia: `LayoutPrincipal` no se modifica en esta rama para respetar el aislamiento de `core/frontend`. |
| **C2** | Crítico | `search_controller.py` restringe búsqueda/reemplazo a `DIRECTORIO_DATOS / "proyectos"` (rechazando directorios fuera de alcance con HTTP `403`), valida términos vacíos/solo espacios (HTTP `400`), impone límites (`200` archivos, `500` coincidencias, `2 MB`/archivo) y elimina `ruta_absoluta` de las respuestas HTTP. |
| **C3** | Crítico | `EditorState` escucha a `SearchManager` y `FindReplaceBar` usa `ListenableBuilder(listenable: sm)`; `modulo_test.dart` verifica el montaje/desmontaje real de `FindReplaceBar` en pantalla y `"Sin resultados"`. |
| **C4** | Crítico | `SearchManager` rastrea `_textoIndexado` y reindexa automáticamente ante cualquier cambio en `controller.text`, validando rangos antes de cortar subcadenas. |
| **A1** | Alto | `EditManager.paste()` inserta al final del documento cuando `!selection.isValid` (sin foco previo) en lugar de reemplazar todo el texto. |
| **A2** | Alto | `EditManager.toggleComment()` corrige el límite exacto (`<= finLineaActual`) para no afectar la línea anterior y preserva la selección para re-toggle inmediato. |
| **A3** | Alto | `EditManager.cut()` aplica el cambio al `controller` sincrónicamente antes de `await Clipboard.setData(...)`. |
| **A4** | Alto | `SearchManager.replace()` y `replaceAll()` invocan `editManager.registrarCambio()` y `sincronizarEstadoActual()`. |
| **A5 / M11** | Alto / Medio | Fixture `autouse` en `test_modulo_editor.py` y `_bd_aislada` en `test_editor_api_s6.py` aíslan `RUTA_BD`, `_POOL_ACTIVO`, `DIRECTORIO_PROYECTOS_DEFECTO` y `_configuracion_actual` sin tocar `datos/ide.db`. |
| **A6** | Alto | `test_editor_api_s6.py::test_formato_codigo_cpp` valida línea por línea la indentación exacta en lugar de una disyunción tautológica. |
| **A7** | Alto | `EditorState` implementa `cargarConfiguracion(api)` y `guardarConfiguracion(api)`, conectados desde `VistaEditor`, `MenuEditWidget` y `EditorShortcutWrapper`. |
| **A8** | Alto | `search_controller.py` usa `newline=""` (preserva LF/CRLF), escritura atómica con `tempfile` + `os.replace`, omisión segura de archivos no UTF-8 (`archivos_omitidos`) y `exitoso: False` ante directorios inválidos. |
| **A9** | Alto | Caché de `TextSpan` en `CppSyntaxHighlighterController`, caché de `_totalLineas` en `EditorState` y `testWidgets` real de renderizado de `VistaEditor` con `2,500` líneas en `modulo_test.dart`. |
| **A10** | Alto | Guardia `if (!mounted) return;` en `DialogoReemplazarArchivos`, timeouts de `10 s` y `dispose()` en `ApiEditor`. |
| **M1** | Medio | `format_controller.py` y `EditManager.autoFormatLocal()` ignoran llaves y `/*` dentro de comentarios `//`, bloques `/* ... */` y cadenas literales. |
| **M2** | Medio | `palabra_completa` aplica `(?<!\w)` / `(?!\w)` solo en extremos alfanuméricos, soportando términos con símbolos como `count++`. |
| **M3** | Medio | Agregado `Ctrl+Shift+C` (*Copy for Forum*), `Ctrl+Shift+=`, `Ctrl+Add`, `NumpadAdd` y `NumpadSubtract`. *(Limitación conocida: atajos específicos de macOS `Cmd` y distribuciones de teclado ES/LatAm para `/` y `[]` requieren validación en hardware).* |
| **M4** | Medio | `reemplazar_en_archivos` usa `_buscar_interno` sin duplicar fila en `editor_historial_busqueda` (verificado `total == 2` exacto). |
| **M5** | Medio | `config_controller.py` sincroniza estado con `threading.Lock()` y upsert atómico (`ON CONFLICT(id) DO UPDATE`) sobre `id = 1`. |
| **M6** | Medio | `ApiEditor` propaga `exitoso: False` y `error` en errores de red y códigos HTTP `4xx`/`5xx`, con timeouts de `10 s` y método `dispose()`. |
| **M7** | Medio | Actualizado `shared/contratos/editor/api_v1.json` con `palabra_completa`, `GET /historial-busqueda`, `tema_editor` y respuesta real de `PUT /configuracion`. |
| **M8** | Medio | `tests/editor_tests.py` resuelve `MONOREPO_ROOT` desde `__file__` (independiente del `cwd`) y se documenta como script auxiliar manual (CI ejecuta `modules/editor/backend/pruebas/`). |
| **M9** | Medio | `VistaEditor` añade scroll horizontal al área de código para evitar desalineación del gutter y `EditorState` calcula `Ln/Col` usando `extentOffset`. |
| **M10** | Medio | `DialogoReemplazarArchivos` y `MenuEditWidget` usan `TokensIde.of(context)`; `CppSyntaxHighlighterController` incorpora paleta dedicada de Alto Contraste (`>= 7:1`). |
| **M12** | Medio | `EditManager.decreaseIndent()` retira tabulaciones iniciales (`\t`) además de espacios. |

---

## 3. Matriz de Requerimientos y Estado Real de Validación (`TC-001`..`TC-026`)

| Caso | Req. | Funcionalidad | Suite | Estado Real |
|---|---|---|---|---|
| **TC-001** | REQ-001 | Undo (programático y escritura manual por palabras) | `modulo_test.dart` | **Pendiente CI (`ci-dart.yml`)** |
| **TC-002** | REQ-002 | Redo sobre historial previamente deshecho | `modulo_test.dart` | **Pendiente CI (`ci-dart.yml`)** |
| **TC-003** | REQ-005 | Cut sincronizado hacia portapapeles | `modulo_test.dart` | **Pendiente CI (`ci-dart.yml`)** |
| **TC-004** | REQ-003 | Copy sin mutar documento | `modulo_test.dart` | **Pendiente CI (`ci-dart.yml`)** |
| **TC-005** | REQ-006 | Paste en cursor y sin foco previo | `modulo_test.dart` | **Pendiente CI (`ci-dart.yml`)** |
| **TC-006** | REQ-007 | Select All | `modulo_test.dart` | **Pendiente CI (`ci-dart.yml`)** |
| **TC-007** | REQ-008 | Go to Line válido (base 1) | `modulo_test.dart` | **Pendiente CI (`ci-dart.yml`)** |
| **TC-008** | REQ-009 | Copy for Forum (` ```cpp `) | `modulo_test.dart` | **Pendiente CI (`ci-dart.yml`)** |
| **TC-009 / 010** | REQ-010 | Comment / Uncomment (inicio de línea y multilínea) | `modulo_test.dart` | **Pendiente CI (`ci-dart.yml`)** |
| **TC-011 / 012** | REQ-011/012 | Increase / Decrease Indent (espacios y `\t`) | `modulo_test.dart` | **Pendiente CI (`ci-dart.yml`)** |
| **TC-013** | REQ-013 | Auto Format (backend ejecutado / frontend en CI) | `test_modulo_editor.py`, `test_editor_api_s6.py`, `modulo_test.dart` | **Backend PASSED / Frontend Pendiente CI** |
| **TC-014..017** | REQ-004/014..016 | Find, Next/Previous circular, símbolos (`count++`), Selection | `modulo_test.dart` | **Pendiente CI (`ci-dart.yml`)** |
| **TC-018 / 025** | REQ-017 | Replace in Files acotado, LF preservado y palabra completa | `test_modulo_editor.py`, `test_editor_api_s6.py`, `modulo_test.dart` | **Backend PASSED / Frontend Pendiente CI** |
| **TC-019 / 020** | REQ-018/019 | Ajuste de fuente (8..36 pt) y persistencia SQLite | `test_editor_api_s6.py`, `modulo_test.dart` | **Backend PASSED / Frontend Pendiente CI** |
| **TC-021 / 022** | REQ-020/021 | WidgetTest de menú, atajos y `FindReplaceBar` real | `modulo_test.dart` | **Pendiente CI (`ci-dart.yml`)** |
| **TC-023 / 024** | REQ-022 | Condiciones límite (0 resultados, líneas fuera de rango, Latin-1) | `test_modulo_editor.py`, `modulo_test.dart` | **Backend PASSED / Frontend Pendiente CI** |
| **TC-026** | REQ-023 | Rendimiento 2,500 líneas (`43.33 ms` backend; widget en CI) | `test_modulo_editor.py`, `modulo_test.dart` | **Backend PASSED / Frontend Pendiente CI** |

---

## 4. Evidencia Local Ejecutada (Python)

### A. Pytest (`modules/editor/backend/pruebas`) — `12/12 PASSED`, `86%` cobertura
```text
modules/editor/backend/editor_backend/controllers/config_controller.py      49      6    88%
modules/editor/backend/editor_backend/controllers/format_controller.py      79     19    76%
modules/editor/backend/editor_backend/controllers/search_controller.py     153     27    82%
modules/editor/backend/editor_backend/models.py                             23      0   100%
modules/editor/backend/editor_backend/modulo.py                              6      0   100%
modules/editor/backend/editor_backend/routes.py                             53      0   100%
TOTAL                                                                      363     52    86%
======================== 12 passed in 1.63s ========================
```

### B. Gates de Calidad Verificados
* **PEP 420 (`0` archivos `__init__.py`)**: Verificado (`[]`).
* **`black --check` (los 7 paquetes backend)**: `86 files would be left unchanged` (código de salida `0`).
* **`isort --check-only` (los 7 paquetes backend)**: Sin diferencias (código de salida `0`).
* **Script auxiliar `tests/editor_tests.py`**: `7/7 PASSED` (formateador 2,500 líneas en `43.33 ms`).
* **Auditoría estática Dart (`modules/editor/frontend`)**: `0` líneas fuera de 80 columnas y comas finales consistentes en los 14 archivos del módulo.
