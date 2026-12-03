# Archivo: modules/editor/backend/editor_backend/controllers/search_controller.py
"""Controlador para busqueda y reemplazo seguro en multiples archivos."""

import os
import re
import sqlite3
import tempfile
from pathlib import Path
from typing import Optional

from ide_core.config.constants import DIRECTORIO_DATOS
from ide_core.db.connection import ErrorConexion, conexion

EXTENSIONES_PERMITIDAS = {".ino", ".cpp", ".c", ".h", ".hpp"}
DIRECTORIO_PROYECTOS_DEFECTO = DIRECTORIO_DATOS / "proyectos"
MAX_ARCHIVOS_ESCANEO = 200
MAX_COINCIDENCIAS_RESPUESTA = 500
MAX_BYTES_ARCHIVO = 2 * 1024 * 1024  # 2 MB por archivo


def _directorio_raiz_permitido() -> Path:
    """Devuelve la raiz permitida: DIRECTORIO_DATOS en uso normal o override en pruebas."""
    raiz_datos = DIRECTORIO_DATOS.resolve()
    proj_resuelto = DIRECTORIO_PROYECTOS_DEFECTO.resolve()
    defecto_resuelto = (DIRECTORIO_DATOS / "proyectos").resolve()
    if proj_resuelto == defecto_resuelto:
        raiz_datos.mkdir(parents=True, exist_ok=True)
        return raiz_datos
    return proj_resuelto


def _resolver_directorio_seguro(
    directorio: Optional[str],
) -> tuple[Optional[Path], Optional[str]]:
    """Valida que el directorio objetivo exista y este dentro del alcance permitido."""
    raiz_permitida = _directorio_raiz_permitido()
    if directorio is None or not directorio.strip():
        raiz_permitida.mkdir(parents=True, exist_ok=True)
        return raiz_permitida, None

    try:
        objetivo = Path(directorio).resolve()
    except OSError:
        return None, "Directorio no valido"

    try:
        objetivo.relative_to(raiz_permitida)
    except ValueError:
        return None, "Directorio fuera del alcance permitido del espacio de trabajo"

    if not objetivo.exists() or not objetivo.is_dir():
        return None, "Directorio no valido"

    return objetivo, None


def _compilar_patron(
    termino: str,
    sensible_mayusculas: bool = False,
    palabra_completa: bool = False,
) -> re.Pattern[str]:
    """Construye la regex soportando palabra completa incluso con simbolos (ej. count++)."""
    escapado = re.escape(termino)
    if palabra_completa:
        prefijo = r"(?<!\w)" if re.match(r"\w", termino[0]) else ""
        sufijo = r"(?!\w)" if re.match(r"\w", termino[-1]) else ""
        patron = f"{prefijo}{escapado}{sufijo}"
    else:
        patron = escapado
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


def _buscar_interno(
    termino: str,
    directorio: Optional[str] = None,
    sensible_mayusculas: bool = False,
    palabra_completa: bool = False,
    incluir_rutas_internas: bool = False,
) -> dict:
    """Ejecuta el escaneo acotado en disco preservando UTF-8 estricto y limites."""
    if not termino or not termino.strip():
        return {
            "exitoso": False,
            "total_coincidencias": 0,
            "archivos": [],
            "error": "El termino de busqueda no puede estar vacio",
        }

    ruta_base, err_dir = _resolver_directorio_seguro(directorio)
    if err_dir or ruta_base is None:
        return {
            "exitoso": False,
            "total_coincidencias": 0,
            "archivos": [],
            "error": err_dir or "Directorio no valido",
        }

    regex = _compilar_patron(termino, sensible_mayusculas, palabra_completa)
    coincidencias_por_archivo = []
    archivos_omitidos: list[dict] = []
    total = 0
    archivos_revisados = 0
    truncado = False

    for raiz, dirs, archivos in os.walk(ruta_base):
        dirs[:] = sorted(
            d
            for d in dirs
            if not d.startswith(".") and d not in {"build", "venv", "node_modules"}
        )

        for nombre_archivo in sorted(archivos):
            ext = os.path.splitext(nombre_archivo)[1].lower()
            if ext not in EXTENSIONES_PERMITIDAS:
                continue

            if archivos_revisados >= MAX_ARCHIVOS_ESCANEO:
                truncado = True
                break

            ruta_completa = Path(raiz) / nombre_archivo
            relativo = str(ruta_completa.relative_to(ruta_base))

            try:
                if ruta_completa.stat().st_size > MAX_BYTES_ARCHIVO:
                    archivos_omitidos.append(
                        {"archivo": relativo, "motivo": "Excede limite 2 MB"}
                    )
                    continue
                with open(ruta_completa, "r", encoding="utf-8", newline="") as f:
                    contenido_completo = f.read()
            except UnicodeDecodeError:
                archivos_omitidos.append(
                    {"archivo": relativo, "motivo": "Codificacion no UTF-8"}
                )
                continue
            except OSError:
                continue

            archivos_revisados += 1
            coincidencias_archivo = []
            for num_linea, contenido in enumerate(
                contenido_completo.splitlines(), start=1
            ):
                for match in regex.finditer(contenido):
                    if total >= MAX_COINCIDENCIAS_RESPUESTA:
                        truncado = True
                        break
                    coincidencias_archivo.append(
                        {
                            "linea": num_linea,
                            "columna": match.start() + 1,
                            "texto": contenido.strip()[:200],
                        }
                    )
                    total += 1
                if truncado:
                    break

            if coincidencias_archivo:
                entrada = {
                    "archivo": relativo,
                    "total": len(coincidencias_archivo),
                    "coincidencias": coincidencias_archivo,
                }
                if incluir_rutas_internas:
                    entrada["_ruta_interna"] = str(ruta_completa)
                coincidencias_por_archivo.append(entrada)

            if truncado:
                break
        if truncado:
            break

    return {
        "exitoso": True,
        "total_coincidencias": total,
        "archivos_con_coincidencias": len(coincidencias_por_archivo),
        "truncado": truncado,
        "archivos": coincidencias_por_archivo,
        "archivos_omitidos": archivos_omitidos,
    }


def buscar_en_archivos(
    termino: str,
    directorio: Optional[str] = None,
    sensible_mayusculas: bool = False,
    palabra_completa: bool = False,
) -> dict:
    """Busca coincidencias del termino dentro del directorio permitido."""
    resultado = _buscar_interno(
        termino,
        directorio,
        sensible_mayusculas,
        palabra_completa,
        incluir_rutas_internas=False,
    )
    if resultado.get("exitoso"):
        _registrar_historial_busqueda(
            termino, None, sensible_mayusculas, palabra_completa
        )
    return resultado


def _escribir_atomico_utf8(ruta: Path, contenido: str) -> None:
    """Escribe contenido UTF-8 preservando fin de linea exacto mediante reemplazo atomico."""
    tmp_path: Optional[str] = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="w",
            encoding="utf-8",
            newline="",
            dir=str(ruta.parent),
            prefix=".editor_tmp_",
            delete=False,
        ) as tmp:
            tmp.write(contenido)
            tmp.flush()
            tmp_path = tmp.name
        os.replace(tmp_path, str(ruta))
    except Exception:
        if tmp_path and os.path.exists(tmp_path):
            try:
                os.remove(tmp_path)
            except OSError:
                pass
        raise


def reemplazar_en_archivos(
    termino: str,
    reemplazo: str,
    directorio: Optional[str] = None,
    sensible_mayusculas: bool = False,
    palabra_completa: bool = False,
) -> dict:
    """Reemplaza coincidencias de forma atomica preservando saltos de linea y UTF-8."""
    busqueda = _buscar_interno(
        termino,
        directorio,
        sensible_mayusculas,
        palabra_completa,
        incluir_rutas_internas=True,
    )
    if not busqueda.get("exitoso"):
        return {
            "exitoso": False,
            "archivos_modificados": 0,
            "total_reemplazos": 0,
            "detalles": [],
            "error": busqueda.get("error", "Error de validacion"),
        }

    archivos = busqueda.get("archivos", [])
    regex = _compilar_patron(termino, sensible_mayusculas, palabra_completa)

    archivos_modificados = 0
    total_reemplazos = 0
    detalles = []

    for item in archivos:
        ruta = Path(item["_ruta_interna"])
        try:
            with open(ruta, "r", encoding="utf-8", newline="") as f:
                contenido = f.read()

            nuevo_contenido, ocurrencias = regex.subn(lambda _: reemplazo, contenido)

            if ocurrencias > 0:
                _escribir_atomico_utf8(ruta, nuevo_contenido)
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
