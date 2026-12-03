# Archivo: modules/editor/backend/pruebas/unitarias/test_editor_api_s6.py
"""Pruebas unitarias y de endpoints HTTP para el modulo Editor (Sprint 6 — S6-03)."""

from __future__ import annotations

from contextlib import contextmanager
from pathlib import Path

import editor_backend.controllers.config_controller as config_ctrl
import editor_backend.controllers.search_controller as search_ctrl
from editor_backend.models import ConfiguracionEditor
from editor_backend.modulo import registrar
from fastapi import FastAPI
from fastapi.testclient import TestClient

import ide_core.db.connection as db_conn


@contextmanager
def _bd_aislada(tmp_path: Path):
    ruta_orig = db_conn.RUTA_BD
    pool_orig = db_conn._POOL_ACTIVO
    raiz_orig = search_ctrl.DIRECTORIO_PROYECTOS_DEFECTO
    db_conn.RUTA_BD = tmp_path / "test_editor_s6.db"
    db_conn._POOL_ACTIVO = False
    search_ctrl.DIRECTORIO_PROYECTOS_DEFECTO = tmp_path
    config_ctrl._configuracion_actual = ConfiguracionEditor()
    try:
        db_conn.init_pool()
        db_conn.aplicar_esquemas_completos()
        yield
    finally:
        db_conn.RUTA_BD = ruta_orig
        db_conn._POOL_ACTIVO = pool_orig
        search_ctrl.DIRECTORIO_PROYECTOS_DEFECTO = raiz_orig
        config_ctrl._configuracion_actual = ConfiguracionEditor()


def test_formato_codigo_cpp():
    app = FastAPI()
    registrar(app)
    with TestClient(app) as client:
        codigo_desordenado = (
            '#include <stdio.h>\nvoid app_main(){\nif(true){\nprintf("hola");\n}\n}'
        )
        r = client.post(
            "/api/v1/editor/formato",
            json={"codigo": codigo_desordenado, "tab_size": 2},
        )
        assert r.status_code == 200
        lineas = r.json()["codigo_formateado"].splitlines()
        assert lineas[0] == "#include <stdio.h>"
        assert lineas[1].startswith("void app_main()") and lineas[1].endswith("{")
        assert lineas[2].startswith("  if") and lineas[2].endswith("{")
        assert lineas[3] == '    printf("hola");'
        assert lineas[4] == "  }"
        assert lineas[5] == "}"


def test_buscar_y_reemplazar_en_archivos_con_historial_exacto(tmp_path: Path):
    carpeta = tmp_path / "proyecto_esp"
    carpeta.mkdir()
    archivo_c = carpeta / "main.c"
    archivo_c.write_text(
        "void app_main(void) {\n  int baud = 9600;\n  int baud_rate = 115200;\n}\n",
        encoding="utf-8",
    )

    with _bd_aislada(tmp_path):
        app = FastAPI()
        registrar(app)
        with TestClient(app) as client:
            r_busq = client.post(
                "/api/v1/editor/buscar-archivos",
                json={
                    "termino": "baud",
                    "directorio": str(carpeta),
                    "sensible_mayusculas": True,
                    "palabra_completa": True,
                },
            )
            assert r_busq.status_code == 200
            assert r_busq.json()["total_coincidencias"] == 1

            r_reemp = client.post(
                "/api/v1/editor/reemplazar-archivos",
                json={
                    "termino": "baud",
                    "reemplazo": "uart_baud",
                    "directorio": str(carpeta),
                    "sensible_mayusculas": True,
                    "palabra_completa": True,
                },
            )
            assert r_reemp.status_code == 200
            assert r_reemp.json()["total_reemplazos"] == 1
            contenido = archivo_c.read_text(encoding="utf-8")
            assert "int uart_baud = 9600;" in contenido
            assert "int baud_rate = 115200;" in contenido

            # M4: exactamente 2 filas (1 busqueda + 1 reemplazo, sin duplicados)
            r_hist = client.get("/api/v1/editor/historial-busqueda")
            assert r_hist.status_code == 200
            assert r_hist.json()["total"] == 2

            # C2: directorio fuera de alcance -> 403, termino espacios -> 400
            r_403 = client.post(
                "/api/v1/editor/buscar-archivos",
                json={"termino": "baud", "directorio": str(tmp_path.parent)},
            )
            assert r_403.status_code == 403

            r_400 = client.post(
                "/api/v1/editor/buscar-archivos",
                json={"termino": "   ", "directorio": str(carpeta)},
            )
            assert r_400.status_code == 400


def test_configuracion_editor_persistencia_real_sqlite(tmp_path: Path):
    with _bd_aislada(tmp_path):
        app = FastAPI()
        registrar(app)
        with TestClient(app) as client:
            r_get = client.get("/api/v1/editor/configuracion")
            assert r_get.status_code == 200

            r_put = client.put(
                "/api/v1/editor/configuracion",
                json={
                    "tamanio_fuente": 20,
                    "tamanio_tabulacion": 4,
                    "usar_espacios": False,
                    "tema_editor": "circuito_alto_contraste",
                },
            )
            assert r_put.status_code == 200
            assert r_put.json()["persistido"] is True

            # Simular reinicio de estado en memoria para comprobar lectura desde SQLite
            config_ctrl._configuracion_actual = ConfiguracionEditor()

            r_despues = client.get("/api/v1/editor/configuracion")
            assert r_despues.status_code == 200
            datos = r_despues.json()
            assert datos["tamanio_fuente"] == 20
            assert datos["tamanio_tabulacion"] == 4
            assert datos["usar_espacios"] is False
            assert datos["tema_editor"] == "circuito_alto_contraste"
