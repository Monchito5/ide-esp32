# Archivo: modules/compilador/backend/compilador_backend/routes.py
"""Rutas FastAPI del modulo Compilador ESP-IDF integrado."""

import asyncio
import re
import time

from compilador_backend.controllers.compile_controller import (
    compilar_codigo,
    listar_proyectos,
)
from compilador_backend.controllers.components_controller import (
    agregar_componente,
    buscar_componentes,
)
from compilador_backend.controllers.flash_controller import (
    iniciar_flasheo_http,
    listar_puertos,
    manejar_flasheo_websocket,
    obtener_estado_flasheo,
    verificar_conexion,
)
from compilador_backend.utils.idf_workspace import (
    TARGETS,
    cancel_project_build,
    run_idf,
)
from fastapi import APIRouter, Body, Query, WebSocket

from ide_core.config.constants import PREFIJO_API

router = APIRouter(prefix=f"{PREFIJO_API}/compilador", tags=["Compilador ESP-IDF"])
_IDF_VER_RE = re.compile(r"ESP-IDF v[^\s]+")
_RUN_IDF_ORIGINAL = run_idf
_HEALTH_CACHE: tuple[float, str | None] | None = None
_HEALTH_CACHE_TTL_S = 300.0


@router.get("/health")
def endpoint_salud_compilador() -> dict:
    """Verifica disponibilidad del modulo compilador y de idf.py con cache."""
    global _HEALTH_CACHE
    idf_version: str | None = None
    usar_cache = run_idf is _RUN_IDF_ORIGINAL and _HEALTH_CACHE is not None
    if usar_cache and _HEALTH_CACHE is not None:
        ts, cached_ver = _HEALTH_CACHE
        if (time.monotonic() - ts) < _HEALTH_CACHE_TTL_S:
            return {
                "status": "OK",
                "service": "ESP32 IDE Backend (Compilador ESP-IDF)",
                "idf": cached_ver,
                "idfError": (
                    None
                    if cached_ver
                    else "idf.py no disponible: configura IDF_PATH o instala Espressif ESP-IDF."
                ),
            }

    res = (
        run_idf(["--version"], timeout_s=15.0)
        if run_idf is _RUN_IDF_ORIGINAL
        else run_idf(["--version"])
    )
    output = (res.get("output") or "").strip()
    if res.get("code") == 0:
        match = _IDF_VER_RE.search(output)
        idf_version = match.group(0) if match else (output or "ESP-IDF")
    if run_idf is _RUN_IDF_ORIGINAL:
        _HEALTH_CACHE = (time.monotonic(), idf_version)
    return {
        "status": "OK",
        "service": "ESP32 IDE Backend (Compilador ESP-IDF)",
        "idf": idf_version,
        "idfError": (
            None
            if res.get("code") == 0
            else "idf.py no disponible: configura IDF_PATH o instala Espressif ESP-IDF."
        ),
    }


@router.post("/compile/cancel")
def endpoint_cancelar_compilacion(payload: dict = Body(default={})) -> dict:
    """Cancela una compilacion en curso para liberar el bloqueo del proyecto."""
    project_name = str((payload or {}).get("projectName") or "esp32_sketch").strip()
    cancelado = cancel_project_build(project_name)
    return {"success": True, "cancelled": cancelado, "projectName": project_name}


@router.get("/boards")
def endpoint_listar_boards() -> dict:
    """Devuelve los targets soportados por ESP-IDF."""
    return {"success": True, "boards": TARGETS}


@router.post("/compile")
async def endpoint_compilar(payload: dict = Body(...)):
    """Compila el proyecto o codigo activo con ESP-IDF y devuelve diagnosticos."""
    return await asyncio.to_thread(compilar_codigo, payload)


@router.get("/projects")
def endpoint_listar_proyectos() -> dict:
    """Lista los proyectos guardados en el workspace del compilador."""
    return listar_proyectos()


@router.get("/ports")
def endpoint_listar_puertos():
    """Lista puertos seriales USB disponibles."""
    return listar_puertos()


@router.get("/ports/check")
async def endpoint_verificar_puerto(port: str = Query(default="")):
    """Confirma comunicacion fisica con el ESP32 mediante esptool read_mac."""
    return await asyncio.to_thread(verificar_conexion, port)


@router.get("/components/search")
async def endpoint_buscar_componentes(q: str = Query(default="", max_length=100)):
    """Busca componentes en el ESP Component Registry."""
    return await asyncio.to_thread(buscar_componentes, q)


@router.post("/components/add")
async def endpoint_agregar_componente(payload: dict = Body(...)):
    """Agrega una dependencia mediante idf.py add-dependency."""
    return await asyncio.to_thread(agregar_componente, payload)


@router.post("/flash")
def endpoint_iniciar_flasheo_http(payload: dict = Body(...)):
    """Inicia flasheo en segundo plano y retorna job_id para monitoreo HTTP."""
    return iniciar_flasheo_http(payload)


@router.get("/flash/{job_id}")
def endpoint_estado_flasheo_http(job_id: str):
    """Consulta progreso y eventos recientes de un trabajo de flasheo."""
    return obtener_estado_flasheo(job_id)


@router.websocket("/ws/flash")
async def endpoint_flasheo_websocket(websocket: WebSocket) -> None:
    """Flasheo en vivo por WebSocket."""
    await manejar_flasheo_websocket(websocket)
