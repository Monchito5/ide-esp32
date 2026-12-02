# Archivo: modules/editor/backend/editor_backend/controllers/config_controller.py
"""Controlador para la persistencia de configuraciones del editor en SQLite."""

import sqlite3

from editor_backend.models import ConfiguracionEditor

from ide_core.db.connection import ErrorConexion, conexion

_configuracion_actual = ConfiguracionEditor()


def _cargar_desde_sqlite() -> ConfiguracionEditor | None:
    """Lee la configuracion mas reciente desde SQLite si el pool esta disponible."""
    try:
        with conexion() as conn:
            fila = conn.execute("""
                SELECT tamanio_fuente, tamanio_tabulacion, usar_espacios,
                       resaltado_sintaxis, auto_formato_guardar, tema_editor
                FROM editor_configuracion
                ORDER BY id DESC
                LIMIT 1
                """).fetchone()
            if fila is None:
                return None
            return ConfiguracionEditor(
                tamanio_fuente=max(8, min(36, int(fila["tamanio_fuente"]))),
                tamanio_tabulacion=max(1, min(8, int(fila["tamanio_tabulacion"]))),
                usar_espacios=bool(fila["usar_espacios"]),
                resaltado_sintaxis=bool(fila["resaltado_sintaxis"]),
                auto_formato_guardar=bool(fila["auto_formato_guardar"]),
                tema_editor=str(fila["tema_editor"]),
            )
    except (ErrorConexion, sqlite3.Error):
        return None


def _guardar_en_sqlite(cfg: ConfiguracionEditor) -> bool:
    """Persiste la configuracion en la tabla editor_configuracion si existe."""
    try:
        with conexion() as conn:
            existente = conn.execute(
                "SELECT id FROM editor_configuracion ORDER BY id DESC LIMIT 1"
            ).fetchone()
            parametros = (
                cfg.tamanio_fuente,
                cfg.tamanio_tabulacion,
                1 if cfg.usar_espacios else 0,
                1 if cfg.resaltado_sintaxis else 0,
                1 if cfg.auto_formato_guardar else 0,
                cfg.tema_editor,
            )
            if existente is not None:
                conn.execute(
                    """
                    UPDATE editor_configuracion
                    SET tamanio_fuente = ?,
                        tamanio_tabulacion = ?,
                        usar_espacios = ?,
                        resaltado_sintaxis = ?,
                        auto_formato_guardar = ?,
                        tema_editor = ?,
                        fecha_actualizacion = CURRENT_TIMESTAMP
                    WHERE id = ?
                    """,
                    (*parametros, int(existente["id"])),
                )
            else:
                conn.execute(
                    """
                    INSERT INTO editor_configuracion (
                        tamanio_fuente,
                        tamanio_tabulacion,
                        usar_espacios,
                        resaltado_sintaxis,
                        auto_formato_guardar,
                        tema_editor
                    ) VALUES (?, ?, ?, ?, ?, ?)
                    """,
                    parametros,
                )
        return True
    except (ErrorConexion, sqlite3.Error):
        return False


def obtener_configuracion() -> dict:
    """Devuelve la configuracion actual del editor (SQLite con fallback en memoria)."""
    global _configuracion_actual
    desde_bd = _cargar_desde_sqlite()
    if desde_bd is not None:
        _configuracion_actual = desde_bd
    return _configuracion_actual.a_dict()


def actualizar_configuracion(nuevos_valores: dict) -> dict:
    """Actualiza y persiste los valores de configuracion del editor."""
    global _configuracion_actual

    desde_bd = _cargar_desde_sqlite()
    if desde_bd is not None:
        _configuracion_actual = desde_bd

    if "tamanio_fuente" in nuevos_valores:
        # Respetar limites seguros de zoom (8px a 36px)
        _configuracion_actual.tamanio_fuente = max(
            8, min(36, int(nuevos_valores["tamanio_fuente"]))
        )
    if "tamanio_tabulacion" in nuevos_valores:
        _configuracion_actual.tamanio_tabulacion = max(
            1, min(8, int(nuevos_valores["tamanio_tabulacion"]))
        )
    if "usar_espacios" in nuevos_valores:
        _configuracion_actual.usar_espacios = bool(nuevos_valores["usar_espacios"])
    if "resaltado_sintaxis" in nuevos_valores:
        _configuracion_actual.resaltado_sintaxis = bool(
            nuevos_valores["resaltado_sintaxis"]
        )
    if "auto_formato_guardar" in nuevos_valores:
        _configuracion_actual.auto_formato_guardar = bool(
            nuevos_valores["auto_formato_guardar"]
        )
    if "tema_editor" in nuevos_valores:
        _configuracion_actual.tema_editor = str(nuevos_valores["tema_editor"])

    persistido = _guardar_en_sqlite(_configuracion_actual)
    return {
        "exitoso": True,
        "persistido": persistido,
        "configuracion": _configuracion_actual.a_dict(),
    }
