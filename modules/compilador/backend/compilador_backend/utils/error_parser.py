# Archivo: modules/compilador/backend/compilador_backend/utils/error_parser.py
"""Parseo de diagnosticos de compilacion GCC / ld / ESP-IDF."""

import re

LINE_PATTERN = re.compile(
    r"^(.*?\.(?:c|cpp|h|hpp|ino)):(\d+):(\d+):\s*(fatal error|error|warning|note)\s*:\s*(.+)$"
)
LINKER_PATTERN = re.compile(r"undefined reference to [`'\"]?([^`'\"\s]+)")


def to_editor_filename(absolute_path: str) -> str:
    """Extrae solo el nombre de archivo visible para el editor."""
    parts = re.split(r"[\\/]", absolute_path or "")
    return parts[-1] or absolute_path


def map_severity(gcc_severity: str) -> str:
    """Normaliza la severidad de GCC al esquema soportado (error | warning | info)."""
    if gcc_severity == "note":
        return "info"
    if gcc_severity == "fatal error":
        return "error"
    return gcc_severity


def parse_compiler_output(raw_output: str) -> list[dict]:
    """Convierte la salida cruda de idf.py build en diagnosticos estructurados."""
    if not raw_output:
        return []

    errors: list[dict] = []
    seen: set[str] = set()

    def push(item: dict) -> None:
        key = (
            f"{item['file']}:{item['line']}:{item['column']}:"
            f"{item['severity']}:{item['message']}"
        )
        if key in seen:
            return
        seen.add(key)
        errors.append(item)

    for line in raw_output.splitlines():
        match = LINE_PATTERN.match(line)
        if match:
            file_path, line_no, col_no, severity, message = match.groups()
            push(
                {
                    "file": to_editor_filename(file_path),
                    "line": int(line_no),
                    "column": int(col_no),
                    "severity": map_severity(severity),
                    "message": message.strip(),
                }
            )
            continue

        linker = LINKER_PATTERN.search(line)
        if linker:
            symbol = linker.group(1)
            msg = (
                "No se encontro la funcion app_main(). En ESP-IDF el punto de entrada "
                "es 'void app_main(void)' (no setup/loop)."
                if symbol == "app_main"
                else (
                    f"Referencia no definida a '{symbol}' "
                    "(falta implementar la funcion o agregar el componente)."
                )
            )
            push(
                {
                    "file": "main.c",
                    "line": 1,
                    "column": 1,
                    "severity": "error",
                    "message": msg,
                }
            )

    return errors


def summarize_failure(errors: list[dict]) -> str:
    """Genera un resumen corto del fallo de compilacion."""
    error_count = sum(1 for item in errors if item.get("severity") == "error")
    warning_count = sum(1 for item in errors if item.get("severity") == "warning")

    if error_count == 0 and warning_count == 0:
        return "La compilacion fallo, pero no se pudo interpretar el detalle del error."

    parts: list[str] = []
    if error_count > 0:
        parts.append(f"{error_count} error(es)")
    if warning_count > 0:
        parts.append(f"{warning_count} advertencia(s)")
    return f"Compilacion fallida: {' y '.join(parts)}."
