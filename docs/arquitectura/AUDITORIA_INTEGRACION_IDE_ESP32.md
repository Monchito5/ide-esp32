# Auditoria de Integracion, Accesibilidad y Riesgos — IDE ESP32 (develop)

Este documento consolida la evidencia tecnica para auditar la integracion completa de modulos en el monorepo `ide-esp32`, el endurecimiento de los items de riesgo 4 y 5, las correcciones de accesibilidad y memoria en Flutter, y la traduccion nativa de `Esp32-EditorCompilador` dentro de `modules/compilador/`.

## 1. Matriz de Arquitectura e Integracion de Modulos

| Modulo | Backend (`MODULOS_REGISTRADOS`) | Frontend (`construirModulos()`) | Contrato / Esquema SQL |
|---|---|---|---|
| `herramientas` | `herramientas_backend.modulo` | `ModuloHerramientas` | `sql/02_schema_herramientas.sql`, `09_schema_sprint4_flash.sql`, `10_schema_sprint5_monitor.sql` |
| `archivo` | `archivo_backend.modulo` | `ModuloArchivo` | `sql/07_schema_archivo.sql` |
| `simulacion` | `simulacion_backend.modulo` | `ModuloSimulacion` | `sql/06_schema_simulacion.sql` |
| `sketch` | `sketch_backend.modulo` | `ModuloSketch` | `modules/sketch/backend` |
| `editor` | `editor_backend.modulo` | `ModuloEditor` | `sql/02_schema_editor.sql` |
| `menu-log` | `menu_log_backend.modulo` | `ModuloMenuLog` | `sql/08_schema_menu_log.sql` |
| `ayuda` | `N/A (solo UI)` | `ModuloAyuda` | Contenido estatico HTTPS/MIT |
| `compilador` | `compilador_backend.modulo` | `ModuloCompilador` | `shared/contratos/compilador/*.json`, `sql/11_schema_compilador.sql` |

La sincronizacion entre vistas del IDE se centraliza en `EstadoEspacioTrabajoIde` (`core/frontend/lib/nucleo/estado_espacio_trabajo.dart`), permitiendo abrir documentos desde **Archivo**, **Sketch** y **Compilador** en **ModuloEditor**, ejecutar acciones del menu superior (`Archivo`, `Editar`, `Ver`, `Sketch`, `Herramientas`, `Ayuda`), y navegar desde diagnósticos GCC/ld hacia la linea exacta en el editor.

## 2. Portabilidad y Cumplimiento PEP 420

- **Cero archivos `__init__.py`**: Validado en los directorios de codigo fuente del monorepo (`core`, `modules`, `apps`, `shared`, `sql`) tras las ediciones finales (`PEP420_MATCHES: []`).
- **Imports absolutos**: `compilador_backend` importa unicamente mediante nombres de paquete completos (`compilador_backend.*`, `ide_core.*`, `sketch_backend.*`, `menu_log_backend.*`).
- **Rutas portables sin constantes absolutas**: El workspace del compilador se ubica bajo `DIRECTORIO_DATOS / "compilador_workspace"` en `compilador_backend/utils/idf_workspace.py` (con override `COMPILADOR_WORKSPACE_DIR` para pruebas) y reutiliza `sketch_backend.esp_idf_backend.preparar_entorno_idf()`.

## 3. Resolucion de Items de Riesgo 4 y 5

### Item 4 — Concurrencia, locks y persistencia asincrona SQLite

| Superficie | Riesgo cubierto | Mitigacion implementada |
|---|---|---|
| `modules/herramientas/backend/herramientas_backend/controllers/monitor_serie.py` | Bloqueos SQLite, descarte silencioso ante `queue.Full`, cierre abrupto con eventos en cola y fallo en un lote afectando otras BDs | En `_hilo_escritura_sqlite`: aislamiento `try/except` por cada `ruta_bd`, `PRAGMA journal_mode = WAL;`, `PRAGMA synchronous = NORMAL;`, `PRAGMA busy_timeout = 5000;`, contador `_eventos_descartados_sqlite` con logging acotado y `atexit.register(gestor_monitor_global.sincronizar_persistencia, 1.5)` |
| `modules/compilador/backend/compilador_backend/utils/idf_workspace.py` | Compilaciones o acceso simultaneo al mismo proyecto/puerto USB y procesos hijos huerfanos tras timeout | `_STATE_LOCK` (`threading.Lock`) protegiendo `proyectos_ocupados` y `puertos_ocupados` con liberacion garantizada en bloques `try/finally`, mas `_kill_on_timeout()` con `taskkill /F /T /PID <pid>` en Windows antes de `proc.kill()` para liberar puertos COM en procesos hijos |
| `modules/compilador/backend/compilador_backend/controllers/flash_controller.py` | Crecimiento ilimitado de estado de jobs HTTP/WS y desconexion abrupta de WebSocket mid-flash | `_JOBS_LOCK` acotando `_MAX_FLASH_JOBS = 20` y `_MAX_JOB_EVENTS = 200`; `manejar_flasheo_websocket` incorpora bandera `desconectado = threading.Event()` y manejo seguro en `send_async`/`emit_threadsafe` |

### Item 5 — Cobertura de Pipelines CI (Python y Dart)

| Workflow | Cobertura configurada |
|---|---|
| `.github/workflows/ci-python.yml` | Dispara tambien ante cambios en `shared/contratos/**` y `sql/**`; verifica 0 `__init__.py`, `black --check`, `isort --check-only`, ejecuta `python tests/editor_tests.py` (con exclusion de directorios `venv*`) y ejecuta `pytest` + `--cov-fail-under=70` sobre los **8** paquetes backend (incluyendo `compilador_backend` y la prueba de timeout `test_run_process_timeout_corta_ejecucion`) |
| `.github/workflows/ci-dart.yml` | Ejecuta `flutter pub get`, `dart format --output=none --set-exit-if-changed .`, `flutter analyze` en los **10** paquetes Dart/Flutter y `flutter test` en `core-frontend`, `archivo-frontend`, `herramientas-frontend`, `editor-frontend`, `ayuda-frontend`, `simulacion-frontend`, `compilador-frontend` e `ide-app` |

## 4. Accesibilidad (WCAG 2.2 AA), Fugas de Memoria y Overflows

- **Integracion nativa de Archivo y cierre real en Win32 (`ide_esp32/sistema_anfitrion`)**:
  - `apps/ide/windows/runner/{CMakeLists.txt,flutter_window.h,flutter_window.cpp}` expone `IFileOpenDialog` (**Abrir**), `IFileSaveDialog` (**Guardar como** eligiendo carpeta y nombre exacto con filtros `.c`/`.cpp`/`.h`/`.ino`) y `WM_CLOSE` (**Cerrar aplicación**) usando limpieza RAII (`ComGuard`).
  - `core/frontend/lib/servicios/servicio_explorador_nativo.dart` incorpora bloqueo anti-reentrancia `_dialogoActivo` (Riesgo 4), preservacion de cancelacion nativa, respaldos multiplataforma Web/IO (`explorador_plataforma_{stub,io}.dart`) y confirmacion previa `confirmarYCerrarAplicacion` conectada en `LayoutPrincipal` y `VistaArchivo`, con respaldo exacto en `archivo_backend` (`SaveAsRequest.create_project_folder=False`).

- **Tres temas completos (`Oscuro`, `Claro`, `Alto Contraste`)**:
  - `core/frontend/lib/ui/temas/tokens_ide.dart`: 8 tokens de sintaxis (`sintaxis*`) y `paletaCanalesPlotter` diferenciados por tema.
  - `core/frontend/lib/ui/temas/tema_ide.dart`: tematizacion global de `popupMenuTheme`, `snackBarTheme`, `chipTheme`, `tabBarTheme`, botones e iconos.
  - Eliminacion de colores fijos incompatibles en `layout_principal.dart` (incluyendo `selectedItemBuilder` para el selector de modo), `panel_monitor_serie.dart`, `panel_plotter_serie.dart`, `dialogos_flash_sprint4.dart`, `panel_menu_log.dart` (encapsulado en `Material` para `ListTile`), `ayuda`, `editor`, `archivo`, `sketch`, `herramientas`, `simulacion` y `compilador`.
- **Memoria, UX decluttered y correccion de desbordes `RenderFlex`**:
  - `dispose()` garantizado para `TextEditingController` modales (`dialogos_flash_sprint4.dart`, `simulacion_screen.dart`, `layout_principal.dart`) y timers periodicos/flash (`_timerFlashShell`, `_consultandoFlashShell`).
  - `tp.dispose()` y `shouldRepaint` real en `CustomPainter`s, `ValueNotifier<double>` + `RepaintBoundary` para el reloj de simulacion, buffers acotados y `EstadoSenales.sincronizarClaves`.
  - **Limites minimos/maximos en frontend**: `WM_GETMINMAXINFO` (`900x560` escalado por DPI) en `apps/ide/windows/runner/win32_window.cpp`, escudo logico minimo `800x540` + `TextScaler` acotado (`0.85..1.35`) en `apps/ide/lib/main.dart`, fuente acotada (`10..28pt`) en `EditorState`/`VistaEditor` y zoom acotado (`50%..250%`) en `SimulacionScreen`.
  - **Simulador de circuitos sin desbordes ni asignaciones GPU en animaciones**: `WidgetParteCircuito` migrado a `StatefulWidget` con `Listenable` cacheado (`nivelDe` + `cicloListenableDe` + `analogicoDe`), `foregroundDecoration` para el anillo de seleccion sin alterar dimensiones interiores, eliminacion de `BoxShadow` blur dinamico en LEDs y nuevos componentes interactivos (`ide-potentiometer` con perilla rotativa + `Slider`, `ide-rgb-led`, `ide-buzzer`, `ide-hc-sr04`, `ide-dht22` y plantilla `potenciometroYLed()`).
  - **NavigationRail (`13px bottom`)**: reducido a 6 destinos principales (`Sketch`, `Archivo`, `Compilador`, `Monitor`, `Plotter`, `Simulador`) y envuelto en `LayoutBuilder` + `SingleChildScrollView` con altura minima calculada (`>= 512px`).
  - **Barra de herramientas y buscador del Editor (`0.800px bottom` x3 y `69px right`)**: opcion `mostrarMenuLocal: false` en `ModuloEditor` dentro del shell para ocultar controles duplicados, botones `_botonCompacto` (`28x28`, `shrinkWrap`) en `VistaEditor` y ancho adaptable + `Flexible` en `FindReplaceBar`.
  - **Depuracion de interfaz y vistas compactas (`900x560`)**: consola inferior `SALIDA ESP-IDF` colapsable por defecto (`28px`), chip `Opciones avanzadas` en `VistaCompilador`, menu `PopupMenuButton` `Más acciones` en `VistaArchivo`, despacho real del menu `Editar` + `Ver` + `Archivo` en `LayoutPrincipal`, y `LayoutBuilder` + toolbars horizontales en `SimulacionScreen`.

## 5. Trazabilidad de Traduccion (`Esp32-EditorCompilador` -> `modules/compilador`)

| Origen Node.js/TS | Destino Monorepo |
|---|---|
| `backend/utils/errorParser.js` | `modules/compilador/backend/compilador_backend/utils/error_parser.py` |
| `backend/utils/chipInfo.js` | `modules/compilador/backend/compilador_backend/utils/chip_info.py` |
| `backend/utils/idf.js` | `modules/compilador/backend/compilador_backend/utils/idf_workspace.py` |
| `backend/controllers/compileController.js` | `modules/compilador/backend/compilador_backend/controllers/compile_controller.py` |
| `backend/controllers/flashController.js` | `modules/compilador/backend/compilador_backend/controllers/flash_controller.py` |
| `backend/server.js` | `modules/compilador/backend/compilador_backend/routes.py` + `controllers/components_controller.py` + `modulo.py` |
| `docs/contracts/*.schema.json` | `shared/contratos/compilador/*.schema.json` |
| `src/main.ts` + `src/api/compilerClient.ts` | `modules/compilador/frontend/lib/{modulo_compilador.dart,servicios/api_compilador.dart,ui/vistas/vista_compilador.dart}` |

## 6. Evidencia de Verificacion y Comandos Reproducibles

- **Verificacion PEP 420 + Formato + Pytest (tras el ultimo cambio Python)**:
  - `PEP420_MATCHES: []`
  - `black --check` e `isort --check-only`: `96` archivos Python conformes (0 cambios pendientes).
  - `python tests/editor_tests.py`: **7/7 pruebas estructurales aprobadas** (`ALL EDITOR TESTS PASSED`).
  - `pytest` en los **8** paquetes backend: **105/105 pruebas aprobadas** con **73.39%** de cobertura global (`>= 70%`), incluyendo `SaveAsRequest.create_project_folder=False`, `test_concurrencia_locks_compilacion_puerto_y_liberacion_en_error` y `test_run_process_timeout_corta_ejecucion` (`< 4.0s` con `CREATE_NO_WINDOW` y cierre seguro de `stdout`).
- **Verificacion Flutter/Dart y Compilacion Win32 (tras el ultimo cambio Dart/C++)**:
  - `dart format --output=none --set-exit-if-changed .` + `flutter analyze`: **0 issues** en los **10** paquetes Dart/Flutter.
  - `flutter test`: **49/49 pruebas aprobadas** (`core/frontend` 1/1, `archivo` 1/1 en `vista_archivo_nativo_test.dart`, `herramientas` 1/1, `editor` 19/19, `ayuda` 5/5, `simulacion` 10/10, `compilador` 1/1, `apps/ide` 11/11 incluyendo `ux_accesibilidad_overflow_test.dart` en `1280x720`, `1024x600`, `900x560` y `480x320` más cierre desde menú superior).
  - `flutter build windows --debug --no-pub`: **PASS**, generando `apps/ide/build/windows/x64/runner/Debug/ide_app.exe` sin errores MSVC `/W4`.
- **Auditoria de PRs y ramas remotas**:
  - **PR #8 (`origin/feature/editor-cierre-equipo-rojo`, `95f8470`)**: integrado en `develop` (commit `2eb737e`), adaptando `_directorio_raiz_permitido()` en `search_controller.py`.
  - **`origin/feature/modulo-editor-equipo-rojo` (`a2ab3e5`)**: superado por PR #8.
  - **PR #5 (`feature/modulo-azul-menu-log`) y PR #7 (`archivo-sprint02`)**: **CERRADOS** al eliminar sus ramas remotas en `origin` tras verificar `git merge-base --is-ancestor` en `origin/develop`.

```powershell
# Verificacion rapida reproducible de auditoria
.\venv\Scripts\python.exe -c "import pathlib; ign = {'.venv', '.git', 'build', 'dist', '.pytest_cache'}; matches = [str(p) for p in pathlib.Path('.').rglob('__init__.py') if not any(i in ign or i.startswith('venv') for i in p.parts)]; print(matches); exit(1 if matches else 0)"
.\venv\Scripts\black.exe --check core/backend modules/herramientas/backend modules/archivo/backend modules/editor/backend modules/sketch/backend modules/simulacion/backend modules/menu-log/backend modules/compilador/backend
.\venv\Scripts\isort.exe --check-only core/backend modules/herramientas/backend modules/archivo/backend modules/editor/backend modules/sketch/backend modules/simulacion/backend modules/menu-log/backend modules/compilador/backend
.\venv\Scripts\pytest.exe core/backend/pruebas modules/herramientas/backend/pruebas modules/archivo/backend/pruebas modules/editor/backend/pruebas modules/sketch/backend/pruebas modules/menu-log/backend/pruebas modules/simulacion/backend/pruebas modules/compilador/backend/pruebas --cov=ide_core --cov=herramientas_backend --cov=archivo_backend --cov=editor_backend --cov=sketch_backend --cov=menu_log_backend --cov=simulacion_backend --cov=compilador_backend --cov-fail-under=70 -q
```

## 7. Registro de Commits en `develop`

1. `0976ebe` — `fix(herramientas): harden async sqlite queue with WAL, per-db isolation and atexit flush`
2. `557a086` — `feat(core-ui): add shared workspace state, WCAG 3-theme tokens and fix memory leaks`
3. `a9853d6` — `feat(ide): wire Archivo, Editor and Sketch modules into LayoutPrincipal workspace`
4. `e4131e7` — `feat(compilador): translate Esp32-EditorCompilador into native FastAPI and Flutter module`
5. `c7e124d` — `ci: cover compilador module, schema paths and full test matrix in Python and Dart workflows`
6. `2eb737e` — `feat(editor): integrate PR #8 config, multi-file search and comment-aware formatter`
7. `089a1c6` — `fix(compilador,ci): terminate Windows subprocess tree on timeout and add editor CI check`
8. `d42222b` — `fix(ui): resolve RenderFlex overflows, declutter IDE chrome and wire shell menus`
9. `68bd0fa` — `fix(compilador,ide): harden Windows timeout pipes and enforce minimum window/viewport/zoom bounds`
10. `88455dd` — `feat(simulacion): fix component animation overflows and add potentiometer, RGB LED, buzzer and sensors`
11. *(Siguiente slice pendiente de aprobacion)* Explorador de archivos nativo Windows (`IFileOpenDialog`/`IFileSaveDialog`), cierre limpio `WM_CLOSE`, respaldo multiplataforma y prueba `vista_archivo_nativo_test.dart`.
