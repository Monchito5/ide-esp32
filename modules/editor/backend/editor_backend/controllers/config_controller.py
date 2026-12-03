# Archivo: modules/editor/backend/editor_backend/controllers/config_controller.py
"""Controlador para la persistencia de configuraciones del editor en SQLite."""

import sqlite3
import threading

from editor_backend.models import ConfiguracionEditor

from ide_core.db.connection import ErrorConexion, conexion

_config_lock = threading.Lock()
_configuracion_actual = ConfiguracionEditor()


def _cargar_desde_sqlite() -> ConfiguracionEditor | None:
    """Lee la configuracion persistida desde SQLite si el pool esta disponible."""
    try:
        with conexion() as conn:
            fila = conn.execute("""
                SELECT tamanio_fuente, tamanio_tabulacion, usar_espacios,
                       resaltado_sintaxis, auto_formato_guardar, tema_editor
                FROM editor_configuracion
                WHERE id = 1
                LIMIT 1
                """).fetchone()
            if fila is None:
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
    """Persiste atomicamente la configuracion (registro unico id=1) en SQLite."""
    try:
        with conexion() as conn:
            conn.execute(
                """
                INSERT INTO editor_configuracion (
                    id,
                    usuario_id,
                    tamanio_fuente,
                    tamanio_tabulacion,
                    usar_espacios,
                    resaltado_sintaxis,
                    auto_formato_guardar,
                    tema_editor,
                    fecha_actualizacion
                ) VALUES (1, 1, ?, ?, ?, ?, ?, ?, CURRENT_TIMESTAMP)
                ON CONFLICT(id) DO UPDATE SET
                    tamanio_fuente = excluded.tamanio_fuente,
                    tamanio_tabulacion = excluded.tamanio_tabulacion,
                    usar_espacios = excluded.usar_espacios,
                    resaltado_sintaxis = excluded.resaltado_sintaxis,
                    auto_formato_guardar = excluded.auto_formato_guardar,
                    tema_editor = excluded.tema_editor,
                    fecha_actualizacion = CURRENT_TIMESTAMP
                """,
                (
                    cfg.tamanio_fuente,
                    cfg.tamanio_tabulacion,
                    1 if cfg.usar_espacios else 0,
                    1 if cfg.resaltado_sintaxis else 0,
                    1 if cfg.auto_formato_guardar else 0,
                    cfg.tema_editor,
                ),
            )
        return True
    except (ErrorConexion, sqlite3.Error):
        return False


def obtener_configuracion() -> dict:
    """Devuelve la configuracion actual del editor (SQLite con fallback en memoria)."""
    global _configuracion_actual
    with _config_lock:
        desde_bd = _cargar_desde_sqlite()
        if desde_bd is not None:
            _configuracion_actual = desde_bd
        return _configuracion_actual.a_dict()


def actualizar_configuracion(nuevos_valores: dict) -> dict:
    """Actualiza y persiste los valores de configuracion de forma segura en hilos."""
    global _configuracion_actual
    with _config_lock:
        desde_bd = _cargar_desde_sqlite()
        if desde_bd is not None:
            _configuracion_actual = desde_bd

        if "tamanio_fuente" in nuevos_valores:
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
