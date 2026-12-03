# Archivo: modules/compilador/backend/compilador_backend/modulo.py
"""Punto de entrada del modulo Compilador ESP-IDF."""

from compilador_backend.routes import router
from fastapi import FastAPI

NOMBRE_MODULO = "compilador"
VERSION_MODULO = "1.0.0"


def registrar(app: FastAPI) -> None:
    """Registra las rutas del modulo Compilador en el FastAPI principal."""
    app.include_router(router)
