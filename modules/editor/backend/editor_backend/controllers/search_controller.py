# Archivo: modules/editor/backend/editor_backend/controllers/search_controller.py
"""Controlador para busqueda y reemplazo en multiples archivos (Replace in Files)."""

import os
import re
import sqlite3
from pathlib import Path
from typing import Optional

from ide_core.db.connection import ErrorConexion, conexion

EXTENSIONES_PERMITIDAS = {".ino", ".cpp", ".c", ".h", ".hpp", ".txt"}


def _compilar_patron(
    termino: str,
    sensible_mayusculas: bool = False,
    palabra_completa: bool = False,
) -> re.Pattern[str]:
    """Construye la expresion regular respetando mayusculas y frontera de palabra."""
    escapado = re.escape(termino)
    patron = rf"\b{escapado}\b" if palabra_completa else escapado
    flags = 0 if sensible_mayusculas else re.IGNORECASE
    return re.compile(patron, flags)


def _registrar_historial_busqueda(
    termino: str,
    reemplazo: Optional[str],
    sensible_mayusculas: bool,
    palabra_completa: bool,
) -> None:
    """Registra la operacion en editor_historial_busqueda si SQLite esta activo."""
    try:
        with conexion() as conn:
            conn.execute(
                """
                INSERT INTO editor_historial_busqueda (
                    termino, reemplazo, sensible_mayusculas, palabra_completa
                ) VALUES (?, ?, ?, ?)
                """,
                (
                    termino,
                    reemplazo,
                    1 if sensible_mayusculas else 0,
                    1 if palabra_completa else 0,
                ),
            )
    except (ErrorConexion, sqlite3.Error):
        pass


def obtener_historial_busqueda(limite: int = 20) -> list[dict]:
    """Devuelve las busquedas recientes almacenadas en SQLite."""
    limite_seguro = max(1, min(100, int(limite)))
    try:
        with conexion() as conn:
            filas = conn.execute(
                """
                SELECT id, termino, reemplazo, sensible_mayusculas,
                       palabra_completa, fecha
                FROM editor_historial_busqueda
                ORDER BY id DESC
                LIMIT ?
                """,
                (limite_seguro,),
            ).fetchall()
            return [
                {
                    "id": int(f["id"]),
                    "termino": str(f["termino"]),
                    "reemplazo": f["reemplazo"],
                    "sensible_mayusculas": bool(f["sensible_mayusculas"]),
                    "palabra_completa": bool(f["palabra_completa"]),
                    "fecha": str(f["fecha"]),
                }
                for f in filas
            ]
    except (ErrorConexion, sqlite3.Error):
        return []


def buscar_en_archivos(
    termino: str,
    directorio: Optional[str] = None,
    sensible_mayusculas: bool = False,
    palabra_completa: bool = False,
) -> dict:
    """Busca coincidencias del termino en los archivos de codigo del proyecto."""
    if not termino:
        return {"total_coincidencias": 0, "archivos": []}

    ruta_base = Path(directorio) if directorio else Path.cwd()
    if not ruta_base.exists() or not ruta_base.is_dir():
        return {
            "total_coincidencias": 0,
            "archivos": [],
            "error": "Directorio no valido",
        }

    regex = _compilar_patron(termino, sensible_mayusculas, palabra_completa)
    coincidencias_por_archivo = []
    total = 0

    for raiz, dirs, archivos in os.walk(ruta_base):
        # Excluir carpetas irrelevantes como git, build, cache
        dirs[:] = [
            d
            for d in dirs
            if not d.startswith(".") and d not in {"build", "venv", "node_modules"}
        ]

        for nombre_archivo in archivos:
            ext = os.path.splitext(nombre_archivo)[1].lower()
            if ext not in EXTENSIONES_PERMITIDAS:
                continue

            ruta_completa = Path(raiz) / nombre_archivo
            try:
                with open(ruta_completa, "r", encoding="utf-8", errors="ignore") as f:
                    lineas = f.readlines()
            except Exception:
                continue

            coincidencias_archivo = []
            for num_linea, contenido in enumerate(lineas, start=1):
                for match in regex.finditer(contenido):
                    coincidencias_archivo.append(
                        {
                            "linea": num_linea,
                            "columna": match.start() + 1,
                            "texto": contenido.strip(),
                        }
                    )
                    total += 1

            if coincidencias_archivo:
                coincidencias_por_archivo.append(
                    {
                        "archivo": str(ruta_completa.relative_to(ruta_base)),
                        "ruta_absoluta": str(ruta_completa),
                        "total": len(coincidencias_archivo),
                        "coincidencias": coincidencias_archivo,
                    }
                )

    _registrar_historial_busqueda(termino, None, sensible_mayusculas, palabra_completa)

    return {
        "total_coincidencias": total,
        "archivos_con_coincidencias": len(coincidencias_por_archivo),
        "archivos": coincidencias_por_archivo,
    }


def reemplazar_en_archivos(
    termino: str,
    reemplazo: str,
    directorio: Optional[str] = None,
    sensible_mayusculas: bool = False,
    palabra_completa: bool = False,
) -> dict:
    """Reemplaza coincidencias de un termino en los archivos permitidos del proyecto."""
    if not termino:
        return {"archivos_modificados": 0, "total_reemplazos": 0, "detalles": []}

    busqueda = buscar_en_archivos(
        termino, directorio, sensible_mayusculas, palabra_completa
    )
    archivos = busqueda.get("archivos", [])
    regex = _compilar_patron(termino, sensible_mayusculas, palabra_completa)

    archivos_modificados = 0
    total_reemplazos = 0
    detalles = []

    for item in archivos:
        ruta = item["ruta_absoluta"]
        try:
            with open(ruta, "r", encoding="utf-8") as f:
                contenido = f.read()

            nuevo_contenido, ocurrencias = regex.subn(lambda _: reemplazo, contenido)

            if ocurrencias > 0:
                with open(ruta, "w", encoding="utf-8") as f:
                    f.write(nuevo_contenido)
                archivos_modificados += 1
                total_reemplazos += ocurrencias
                detalles.append({"archivo": item["archivo"], "reemplazos": ocurrencias})
        except Exception as e:
            detalles.append({"archivo": item["archivo"], "error": str(e)})

    _registrar_historial_busqueda(
        termino, reemplazo, sensible_mayusculas, palabra_completa
    )

    return {
        "exitoso": True,
        "archivos_modificados": archivos_modificados,
        "total_reemplazos": total_reemplazos,
        "detalles": detalles,
    }
