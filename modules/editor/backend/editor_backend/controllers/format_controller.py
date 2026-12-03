# Archivo: modules/editor/backend/editor_backend/controllers/format_controller.py
"""Controlador para formateo de codigo C/C++/Arduino/ESP-IDF (Auto Format)."""

import shutil
import subprocess


def _limpiar_comentarios_y_cadenas(linea: str, en_bloque: bool) -> tuple[str, bool]:
    """Extrae solo el codigo efectivo de una linea ignorando cadenas y comentarios."""
    salida: list[str] = []
    i = 0
    n = len(linea)
    en_comilla: str | None = None

    while i < n:
        ch = linea[i]
        nxt = linea[i + 1] if i + 1 < n else ""

        if en_bloque:
            if ch == "*" and nxt == "/":
                en_bloque = False
                i += 2
                continue
            i += 1
            continue

        if en_comilla is not None:
            if ch == "\\" and i + 1 < n:
                i += 2
                continue
            if ch == en_comilla:
                en_comilla = None
            i += 1
            continue

        if ch == "/" and nxt == "/":
            break
        if ch == "/" and nxt == "*":
            en_bloque = True
            i += 2
            continue
        if ch in ('"', "'"):
            en_comilla = ch
            i += 1
            continue

        salida.append(ch)
        i += 1

    return "".join(salida), en_bloque


def formatear_codigo_cpp(codigo: str, tab_size: int = 2) -> dict:
    """Aplica reglas de formateo al codigo C/C++/Arduino/ESP-IDF.

    Intenta usar clang-format si esta instalado; de lo contrario, aplica
    formato por reglas de indentacion estructural respetando comentarios y cadenas.
    """
    if not codigo.strip():
        return {"exitoso": True, "codigo_formateado": codigo, "error": ""}

    # 1. Intentar clang-format si existe en el sistema
    clang_format_path = shutil.which("clang-format")
    if clang_format_path:
        try:
            estilo = f"{{BasedOnStyle: Google, IndentWidth: {tab_size}}}"
            proceso = subprocess.run(
                [clang_format_path, f"-style={estilo}"],
                input=codigo,
                capture_output=True,
                text=True,
                timeout=5,
            )
            if proceso.returncode == 0:
                return {
                    "exitoso": True,
                    "codigo_formateado": proceso.stdout,
                    "error": "",
                }
        except Exception:
            pass

    # 2. Formateador nativo basado en analisis de llaves fuera de comentarios/cadenas
    indent_unit = " " * tab_size
    lineas = codigo.split("\n")
    nivel_indent = 0
    lineas_formateadas: list[str] = []
    en_comentario_bloque = False

    for linea in lineas:
        linea_strip = linea.strip()

        if not linea_strip:
            lineas_formateadas.append("")
            continue

        if not en_comentario_bloque and linea_strip.startswith("#"):
            lineas_formateadas.append(linea_strip)
            continue

        estaba_en_bloque = en_comentario_bloque
        codigo_efectivo, en_comentario_bloque = _limpiar_comentarios_y_cadenas(
            linea_strip, en_comentario_bloque
        )

        if estaba_en_bloque and not codigo_efectivo.strip():
            lineas_formateadas.append((indent_unit * nivel_indent) + linea_strip)
            continue

        efectivo_strip = codigo_efectivo.strip()
        aperturas = efectivo_strip.count("{")
        cierres = efectivo_strip.count("}")

        if efectivo_strip.startswith("}"):
            nivel_indent = max(0, nivel_indent - 1)
            lineas_formateadas.append((indent_unit * nivel_indent) + linea_strip)
            nivel_indent = max(0, nivel_indent + aperturas - (cierres - 1))
        else:
            lineas_formateadas.append((indent_unit * nivel_indent) + linea_strip)
            nivel_indent = max(0, nivel_indent + aperturas - cierres)

    resultado = "\n".join(lineas_formateadas)
    return {"exitoso": True, "codigo_formateado": resultado, "error": ""}
