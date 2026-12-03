"""Script auxiliar de validacion manual para el modulo Editor (Equipo Rojo).

Independiente del cwd: resuelve la raiz del monorepo desde __file__ y aisla
la base de datos SQLite y el directorio de archivos en carpetas temporales.
"""

import os
import pathlib
import sys
import tempfile
import time

MONOREPO_ROOT = pathlib.Path(__file__).resolve().parents[1]
if str(MONOREPO_ROOT) not in sys.path:
    sys.path.insert(0, str(MONOREPO_ROOT))


def test_editor_models():
    """Test de entidades y modelos del editor."""
    from editor_backend.models import (
        CoincidenciaArchivo,
        ConfiguracionEditor,
        ResultadoBusquedaArchivos,
    )

    cfg = ConfiguracionEditor(tamanio_fuente=16, tamanio_tabulacion=4)
    d = cfg.a_dict()
    assert d["tamanio_fuente"] == 16
    assert d["tamanio_tabulacion"] == 4
    assert d["usar_espacios"] is True

    c = CoincidenciaArchivo("sketch.ino", 10, 5, "Serial.begin(115200);")
    assert c.linea == 10
    assert c.columna == 5

    res = ResultadoBusquedaArchivos("Serial", 1, 1, [c.a_dict()])
    assert res.total_coincidencias == 1
    print("test_editor_models PASSED")


def test_editor_format():
    """Test del controlador de formato C/C++ (Auto Format - REQ-013 / TC-013)."""
    from editor_backend.controllers.format_controller import formatear_codigo_cpp

    codigo = "void setup(){\n// nota /* sin cierre\npinMode(2, OUTPUT);\n}"
    resultado = formatear_codigo_cpp(codigo, tab_size=2)
    assert resultado["exitoso"] is True
    assert "  pinMode(2, OUTPUT);" in resultado["codigo_formateado"]
    print("test_editor_format PASSED")


def test_editor_config_and_sqlite():
    """Test de persistencia de configuracion en SQLite aislada (REQ-018, REQ-019)."""
    import editor_backend.controllers.config_controller as config_ctrl
    from editor_backend.models import ConfiguracionEditor

    import ide_core.db.connection as db_conn

    with tempfile.TemporaryDirectory() as tmpdir:
        ruta_orig = db_conn.RUTA_BD
        pool_orig = db_conn._POOL_ACTIVO
        db_conn.RUTA_BD = pathlib.Path(tmpdir) / "test_editor_suite.db"
        db_conn._POOL_ACTIVO = False
        config_ctrl._configuracion_actual = ConfiguracionEditor()
        try:
            db_conn.init_pool()
            db_conn.aplicar_esquemas_completos()

            config_ctrl.actualizar_configuracion({"tamanio_fuente": 50})
            assert config_ctrl.obtener_configuracion()["tamanio_fuente"] == 36

            config_ctrl.actualizar_configuracion({"tamanio_fuente": 4})
            assert config_ctrl.obtener_configuracion()["tamanio_fuente"] == 8

            res = config_ctrl.actualizar_configuracion(
                {"tamanio_fuente": 16, "tema_editor": "circuito_claro"}
            )
            assert res["persistido"] is True
            config_ctrl._configuracion_actual = ConfiguracionEditor()
            recargado = config_ctrl.obtener_configuracion()
            assert recargado["tamanio_fuente"] == 16
            assert recargado["tema_editor"] == "circuito_claro"
        finally:
            db_conn.RUTA_BD = ruta_orig
            db_conn._POOL_ACTIVO = pool_orig
            config_ctrl._configuracion_actual = ConfiguracionEditor()

    print("test_editor_config_and_sqlite PASSED")


def test_editor_search_and_whole_word():
    """Test de busqueda y reemplazo seguro en archivos temporales (REQ-017)."""
    import editor_backend.controllers.search_controller as search_ctrl

    with tempfile.TemporaryDirectory() as tmpdir:
        raiz_orig = search_ctrl.DIRECTORIO_PROYECTOS_DEFECTO
        search_ctrl.DIRECTORIO_PROYECTOS_DEFECTO = pathlib.Path(tmpdir)
        try:
            test_file = os.path.join(tmpdir, "test_sketch.ino")
            control_file = os.path.join(tmpdir, "control.h")
            with open(test_file, "wb") as f:
                f.write(
                    b"int pin = 2;\nint pin_led = 4;\nvoid setup() {\n  Serial.begin(115200);\n}\n"
                )
            with open(control_file, "wb") as f:
                f.write(b"#define VERSION 1\n")

            res_exacta = search_ctrl.buscar_en_archivos(
                "pin", directorio=tmpdir, palabra_completa=True
            )
            assert res_exacta["total_coincidencias"] == 1

            rep = search_ctrl.reemplazar_en_archivos(
                "pin", "gpio_pin", directorio=tmpdir, palabra_completa=True
            )
            assert rep["exitoso"] is True
            assert rep["total_reemplazos"] == 1
            assert rep["archivos_modificados"] == 1

            with open(test_file, "rb") as f:
                contenido = f.read()
            assert b"\r\n" not in contenido
            assert b"int gpio_pin = 2;\nint pin_led = 4;\n" in contenido

            with open(control_file, "rb") as f:
                assert f.read() == b"#define VERSION 1\n"
        finally:
            search_ctrl.DIRECTORIO_PROYECTOS_DEFECTO = raiz_orig

    print("test_editor_search_and_whole_word PASSED")


def test_editor_large_file_performance():
    """Test de rendimiento del formateador backend con 2500 lineas."""
    from editor_backend.controllers.format_controller import formatear_codigo_cpp

    lineas = ["#include <stdio.h>", "void app_main(void) {"]
    for i in range(2500):
        lineas.append(f"int var_{i} = {i};")
    lineas.append("}")
    codigo = "\n".join(lineas)

    inicio = time.perf_counter()
    res = formatear_codigo_cpp(codigo, tab_size=2)
    elapsed_ms = (time.perf_counter() - inicio) * 1000.0

    assert res["exitoso"] is True
    assert "  int var_2499 = 2499;" in res["codigo_formateado"]
    assert elapsed_ms < 1000.0, f"Tiempo excesivo: {elapsed_ms:.2f} ms"
    print(f"test_editor_large_file_performance PASSED ({elapsed_ms:.2f} ms)")


def test_editor_modulo_registrar():
    """Test del punto de entrada registrar(app) del modulo Editor."""
    from editor_backend.modulo import NOMBRE_MODULO, VERSION_MODULO, registrar
    from fastapi import FastAPI

    assert NOMBRE_MODULO == "editor"
    assert VERSION_MODULO == "1.0.0"

    app = FastAPI()
    registrar(app)

    route_paths = []
    for r in app.routes:
        if getattr(r, "path", ""):
            route_paths.append(getattr(r, "path", ""))
        if hasattr(r, "original_router"):
            for sub_r in getattr(r.original_router, "routes", []):
                if getattr(sub_r, "path", ""):
                    route_paths.append(getattr(sub_r, "path", ""))

    assert any("editor" in str(p) for p in route_paths)
    print("test_editor_modulo_registrar PASSED")


def test_ci_cd_signature():
    """Verificacion de ausencia de __init__.py desde la raiz del monorepo."""
    ignorar = {".venv", ".git", "build", "dist", ".pytest_cache", "__pycache__"}
    init_files = [
        p
        for p in MONOREPO_ROOT.rglob("__init__.py")
        if not any(parte in ignorar or parte.startswith("venv") for parte in p.parts)
    ]
    assert (
        len(init_files) == 0
    ), f"Archivos __init__.py prohibidos encontrados: {init_files}"
    print("test_ci_cd_signature PASSED (0 __init__.py)")


if __name__ == "__main__":
    print("=== Running Editor Module (Equipo Rojo) Automated Tests ===\n")
    tests = [
        test_editor_models,
        test_editor_format,
        test_editor_config_and_sqlite,
        test_editor_search_and_whole_word,
        test_editor_large_file_performance,
        test_editor_modulo_registrar,
        test_ci_cd_signature,
    ]

    passed = 0
    failed = 0

    for test in tests:
        try:
            test()
            passed += 1
        except Exception as e:
            print(f"test {test.__name__} FAILED: {e}")
            failed += 1

    print(f"\n=== Results: {passed} passed, {failed} failed ===")
    if failed > 0:
        sys.exit(1)
    else:
        print("=== ALL EDITOR TESTS PASSED ===")
