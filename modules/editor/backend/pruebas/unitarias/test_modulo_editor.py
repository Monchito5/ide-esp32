"""Pruebas unitarias del modulo Editor (Equipo Rojo)."""

import time
from pathlib import Path

from editor_backend.controllers.config_controller import (
    actualizar_configuracion,
    obtener_configuracion,
)
from editor_backend.controllers.format_controller import formatear_codigo_cpp
from editor_backend.controllers.search_controller import (
    buscar_en_archivos,
    reemplazar_en_archivos,
)
from editor_backend.models import (
    CoincidenciaArchivo,
    ConfiguracionEditor,
    ResultadoBusquedaArchivos,
)
from editor_backend.modulo import NOMBRE_MODULO, VERSION_MODULO
from editor_backend.routes import router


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


def test_formatear_codigo_cpp_basico():
    codigo_desordenado = "void setup(){\nSerial.begin(115200);\n}"
    resultado = formatear_codigo_cpp(codigo_desordenado, tab_size=2)
    assert resultado["exitoso"] is True
    assert "  Serial.begin(115200);" in resultado["codigo_formateado"]


def test_formatear_codigo_vacio_y_comentarios_bloque():
    vacio = formatear_codigo_cpp("   \n  ", tab_size=2)
    assert vacio["exitoso"] is True

    con_bloque = (
        "#include <stdio.h>\n"
        "/* comentario\n"
        "multilinea */\n"
        "void app_main(void){\n"
        "int led = 2;\n"
        "}\n"
    )
    res = formatear_codigo_cpp(con_bloque, tab_size=2)
    assert res["exitoso"] is True
    assert "#include <stdio.h>" in res["codigo_formateado"]
    assert "  int led = 2;" in res["codigo_formateado"]


def test_busqueda_palabra_completa_y_archivos_control(tmp_path: Path):
    archivo_objetivo = tmp_path / "main.c"
    archivo_control = tmp_path / "control.c"
    archivo_ignorado = tmp_path / "notas.bin"

    archivo_objetivo.write_text(
        "int led = 2;\nint led_pin = 4;\nbool enabled = true;\n",
        encoding="utf-8",
    )
    archivo_control.write_text("void otra_funcion(void) {}\n", encoding="utf-8")
    archivo_ignorado.write_bytes(b"\x00\x01led\x02")

    # Subcadena: coincide con led, led_pin y enabled (3 coincidencias)
    res_parcial = buscar_en_archivos(
        "led",
        directorio=str(tmp_path),
        palabra_completa=False,
    )
    assert res_parcial["total_coincidencias"] == 3

    # Palabra completa: solo coincide con el identificador exacto 'led' (1)
    res_exacta = buscar_en_archivos(
        "led",
        directorio=str(tmp_path),
        palabra_completa=True,
    )
    assert res_exacta["total_coincidencias"] == 1
    assert res_exacta["archivos_con_coincidencias"] == 1

    # Reemplazar solo palabra completa sin alterar led_pin, enabled ni control.c
    reemp = reemplazar_en_archivos(
        "led",
        "gpio_led",
        directorio=str(tmp_path),
        palabra_completa=True,
    )
    assert reemp["exitoso"] is True
    assert reemp["archivos_modificados"] == 1
    assert reemp["total_reemplazos"] == 1

    nuevo_texto = archivo_objetivo.read_text(encoding="utf-8")
    assert "int gpio_led = 2;" in nuevo_texto
    assert "int led_pin = 4;" in nuevo_texto
    assert "bool enabled = true;" in nuevo_texto
    assert archivo_control.read_text(encoding="utf-8") == "void otra_funcion(void) {}\n"


def test_reemplazo_con_secuencias_escape_c(tmp_path: Path):
    archivo = tmp_path / "log.c"
    archivo.write_text('printf("hola");\n', encoding="utf-8")

    reemp = reemplazar_en_archivos(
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
    res_busq = buscar_en_archivos(
        "muestra_1999", directorio=str(tmp_path), palabra_completa=True
    )
    duracion_busq_ms = (time.perf_counter() - t1) * 1000.0

    assert res_busq["total_coincidencias"] == 1
    assert duracion_busq_ms < 1000.0


def test_controlador_configuracion():
    cfg = obtener_configuracion()
    assert "tamanio_fuente" in cfg

    actualizado = actualizar_configuracion(
        {"tamanio_fuente": 18, "tema_editor": "dracula"}
    )
    assert actualizado["exitoso"] is True
    assert actualizado["configuracion"]["tamanio_fuente"] == 18
    assert actualizado["configuracion"]["tema_editor"] == "dracula"

    # Restaurar valor predeterminado
    actualizar_configuracion({"tamanio_fuente": 14, "tema_editor": "monokai"})


def test_rutas_editor():
    assert router is not None
    rutas = [r.path for r in router.routes]
    assert "/api/v1/editor/formato" in rutas
    assert "/api/v1/editor/buscar-archivos" in rutas
    assert "/api/v1/editor/reemplazar-archivos" in rutas
    assert "/api/v1/editor/historial-busqueda" in rutas
    assert "/api/v1/editor/configuracion" in rutas
