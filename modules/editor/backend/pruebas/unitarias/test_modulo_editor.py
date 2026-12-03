"""Pruebas unitarias aisladas del modulo Editor (Equipo Rojo)."""

import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import editor_backend.controllers.config_controller as config_ctrl
import editor_backend.controllers.search_controller as search_ctrl
import pytest
from editor_backend.controllers.format_controller import formatear_codigo_cpp
from editor_backend.models import (
    CoincidenciaArchivo,
    ConfiguracionEditor,
    ResultadoBusquedaArchivos,
)
from editor_backend.modulo import NOMBRE_MODULO, VERSION_MODULO
from editor_backend.routes import router

import ide_core.db.connection as db_conn


@pytest.fixture(autouse=True)
def _aislar_entorno_editor(tmp_path: Path, monkeypatch: pytest.MonkeyPatch):
    """Aisla BD SQLite, configuracion en memoria y raiz de archivos por prueba."""
    ruta_orig = db_conn.RUTA_BD
    pool_orig = db_conn._POOL_ACTIVO
    monkeypatch.setattr(db_conn, "RUTA_BD", tmp_path / "unit_editor.db")
    monkeypatch.setattr(db_conn, "_POOL_ACTIVO", False)
    monkeypatch.setattr(search_ctrl, "DIRECTORIO_PROYECTOS_DEFECTO", tmp_path)
    config_ctrl._configuracion_actual = ConfiguracionEditor()
    yield
    config_ctrl._configuracion_actual = ConfiguracionEditor()
    db_conn.RUTA_BD = ruta_orig
    db_conn._POOL_ACTIVO = pool_orig


def test_modulo_identificado():
    assert NOMBRE_MODULO == "editor"
    assert VERSION_MODULO == "1.0.0"


def test_models_configuracion():
    cfg = ConfiguracionEditor(tamanio_fuente=16, tamanio_tabulacion=4)
    d = cfg.a_dict()
    assert d["tamanio_fuente"] == 16
    assert d["tamanio_tabulacion"] == 4
    assert d["usar_espacios"] is True

    coincidencia = CoincidenciaArchivo("main.c", 8, 3, "printf('ok');")
    resumen = ResultadoBusquedaArchivos("printf", 1, 1, [coincidencia.a_dict()])
    assert resumen.a_dict()["total_coincidencias"] == 1


def test_formatear_codigo_cpp_basico_y_comentarios_en_linea(
    monkeypatch: pytest.MonkeyPatch,
):
    codigo = (
        "#include <stdio.h>\n"
        "// ver /* nota que no abre bloque\n"
        "void app_main(void){\n"
        'if(true){\nprintf("{no cuenta}");\n}\n'
        "}\n"
    )
    # 1. Validar con el motor activo (clang-format en Linux o nativo en Windows)
    res_activo = formatear_codigo_cpp(codigo, tab_size=2)
    assert res_activo["exitoso"] is True
    lineas_act = res_activo["codigo_formateado"].splitlines()
    assert lineas_act[0] == "#include <stdio.h>"
    assert any(l.startswith("  if") and l.endswith("{") for l in lineas_act)
    assert '    printf("{no cuenta}");' in lineas_act

    # 2. Validar deterministamente el formateador nativo (sin clang-format)
    monkeypatch.setattr("shutil.which", lambda _: None)
    resultado = formatear_codigo_cpp(codigo, tab_size=2)
    assert resultado["exitoso"] is True
    lineas = resultado["codigo_formateado"].splitlines()
    assert lineas[0] == "#include <stdio.h>"
    assert lineas[2] == "void app_main(void){"
    assert lineas[3] == "  if(true){"
    assert lineas[4] == '    printf("{no cuenta}");'
    assert lineas[5] == "  }"
    assert lineas[6] == "}"


def test_busqueda_palabra_completa_simbolos_y_sin_ruta_absoluta(tmp_path: Path):
    archivo = tmp_path / "main.c"
    archivo_control = tmp_path / "control.c"
    archivo.write_bytes(
        b"int led = 2;\nint led_pin = 4;\nbool enabled = true;\ncount++;\n"
    )
    archivo_control.write_bytes(b"void otra_funcion(void) {}\n")

    # Palabra completa con identificador normal
    res_exacta = search_ctrl.buscar_en_archivos(
        "led", directorio=str(tmp_path), palabra_completa=True
    )
    assert res_exacta["exitoso"] is True
    assert res_exacta["total_coincidencias"] == 1
    assert "ruta_absoluta" not in res_exacta["archivos"][0]

    # Palabra completa con simbolos no-palabra (M2: count++)
    res_simbolo = search_ctrl.buscar_en_archivos(
        "count++", directorio=str(tmp_path), palabra_completa=True
    )
    assert res_simbolo["total_coincidencias"] == 1

    # Reemplazo preserva saltos de linea LF exactos (A8)
    reemp = search_ctrl.reemplazar_en_archivos(
        "led", "gpio_led", directorio=str(tmp_path), palabra_completa=True
    )
    assert reemp["exitoso"] is True
    assert reemp["archivos_modificados"] == 1
    assert reemp["total_reemplazos"] == 1
    crudo = archivo.read_bytes()
    assert b"\r\n" not in crudo
    assert b"int gpio_led = 2;\nint led_pin = 4;\n" in crudo
    assert archivo_control.read_bytes() == b"void otra_funcion(void) {}\n"


def test_seguridad_directorio_termino_vacio_y_latin1(tmp_path: Path):
    # C2: rechazo de directorio fuera del alcance permitido
    fuera = tmp_path.parent
    res_fuera = search_ctrl.buscar_en_archivos("int", directorio=str(fuera))
    assert res_fuera["exitoso"] is False
    assert "fuera del alcance" in res_fuera["error"].lower()

    # C2: rechazo de termino solo espacios
    res_espacios = search_ctrl.buscar_en_archivos("   ", directorio=str(tmp_path))
    assert res_espacios["exitoso"] is False

    # A8: directorio inexistente en reemplazo debe devolver exitoso=False
    res_invalido = search_ctrl.reemplazar_en_archivos(
        "int", "long", directorio=str(tmp_path / "no_existe")
    )
    assert res_invalido["exitoso"] is False

    # A8: archivo Latin-1 no UTF-8 se omite limpiamente sin lanzar excepcion
    latin1 = tmp_path / "legacy.c"
    latin1.write_bytes(b"// ca\xf1on\nint x = 1;\n")
    res_l1 = search_ctrl.buscar_en_archivos("int", directorio=str(tmp_path))
    assert res_l1["exitoso"] is True
    assert len(res_l1["archivos_omitidos"]) == 1


def test_reemplazo_con_secuencias_escape_c(tmp_path: Path):
    archivo = tmp_path / "log.c"
    archivo.write_bytes(b'printf("hola");\n')

    reemp = search_ctrl.reemplazar_en_archivos(
        'printf("hola");',
        r'printf("hola\n\t%d", 1);',
        directorio=str(tmp_path),
    )
    assert reemp["exitoso"] is True
    assert r'printf("hola\n\t%d", 1);' in archivo.read_text(encoding="utf-8")


def test_rendimiento_archivo_grande_tc026(tmp_path: Path):
    lineas = ["#include <stdio.h>", "void app_main(void) {"]
    for i in range(2500):
        lineas.append(f'  printf("muestra_{i}: %d\\n", {i});')
    lineas.append("}")
    codigo_grande = "\n".join(lineas)

    archivo_grande = tmp_path / "grande.c"
    archivo_grande.write_text(codigo_grande, encoding="utf-8")

    t0 = time.perf_counter()
    res_fmt = formatear_codigo_cpp(codigo_grande, tab_size=2)
    duracion_fmt_ms = (time.perf_counter() - t0) * 1000.0

    assert res_fmt["exitoso"] is True
    assert len(res_fmt["codigo_formateado"].splitlines()) == len(lineas)
    assert duracion_fmt_ms < 1000.0

    t1 = time.perf_counter()
    res_busq = search_ctrl.buscar_en_archivos(
        "muestra_1999", directorio=str(tmp_path), palabra_completa=True
    )
    duracion_busq_ms = (time.perf_counter() - t1) * 1000.0

    assert res_busq["total_coincidencias"] == 1
    assert duracion_busq_ms < 1000.0


def test_configuracion_concurrencia_sqlite_singleton():
    db_conn.init_pool()
    db_conn.aplicar_esquemas_completos()

    def _actualizar(valor: int):
        return config_ctrl.actualizar_configuracion(
            {"tamanio_fuente": 10 + (valor % 10)}
        )

    with ThreadPoolExecutor(max_workers=8) as pool:
        resultados = list(pool.map(_actualizar, range(24)))

    assert all(r["exitoso"] and r["persistido"] for r in resultados)
    with db_conn.conexion() as conn:
        total_filas = conn.execute(
            "SELECT COUNT(*) FROM editor_configuracion"
        ).fetchone()[0]
    assert total_filas == 1


def test_rutas_editor():
    assert router is not None
    rutas = [r.path for r in router.routes]
    assert "/api/v1/editor/formato" in rutas
    assert "/api/v1/editor/buscar-archivos" in rutas
    assert "/api/v1/editor/reemplazar-archivos" in rutas
    assert "/api/v1/editor/historial-busqueda" in rutas
    assert "/api/v1/editor/configuracion" in rutas
