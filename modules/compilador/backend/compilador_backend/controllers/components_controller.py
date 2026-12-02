# Archivo: modules/compilador/backend/compilador_backend/controllers/components_controller.py
"""Controlador para buscar y agregar componentes del ESP Component Registry."""

import json
import re
from urllib import parse, request
from urllib.error import HTTPError, URLError

from compilador_backend.utils.idf_workspace import (
    NAME_RE,
    acquire_project,
    project_dir,
    release_project,
    run_idf,
)
from fastapi.responses import JSONResponse

_COMPONENT_RE = re.compile(
    r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+([=^~<>!*][A-Za-z0-9_.^~<>=!*,-]*)?$"
)


def buscar_componentes(query: str) -> JSONResponse:
    """Consulta el catalogo oficial components.espressif.com."""
    q = (query or "").strip()[:100]
    url = f"https://components.espressif.com/api/components?q={parse.quote(q)}"
    req = request.Request(
        url, headers={"Accept": "application/json", "User-Agent": "ide-esp32/1.0"}
    )
    try:
        with request.urlopen(req, timeout=8) as resp:
            raw = resp.read().decode("utf-8", errors="replace")
            data = json.loads(raw)
    except (HTTPError, URLError, TimeoutError, json.JSONDecodeError, OSError) as exc:
        return JSONResponse(
            status_code=502,
            content={
                "success": False,
                "error": f"No se pudo consultar el ESP Component Registry: {exc}",
            },
        )

    lista = (
        data
        if isinstance(data, list)
        else (data.get("items") or data.get("results") or [])
    )
    componentes = []
    for item in lista:
        if not isinstance(item, dict):
            continue
        ns = item.get("namespace")
        name = item.get("name")
        full_name = (
            f"{ns}/{name}" if (ns and name) else (item.get("full_name") or name or "")
        )
        latest = (
            item.get("latest_version")
            if isinstance(item.get("latest_version"), dict)
            else {}
        )
        componentes.append(
            {
                "name": full_name,
                "description": item.get("description")
                or latest.get("description")
                or "",
                "version": latest.get("version") or item.get("version"),
            }
        )
    return JSONResponse(
        status_code=200, content={"success": True, "components": componentes}
    )


def agregar_componente(body: dict) -> JSONResponse:
    """Agrega una dependencia mediante idf.py add-dependency al proyecto del workspace."""
    project_name = str((body or {}).get("projectName") or "").strip()
    component = str((body or {}).get("component") or "").strip()

    if not NAME_RE.match(project_name) or not project_dir(project_name).is_dir():
        return JSONResponse(
            status_code=400,
            content={
                "success": False,
                "error": "Proyecto invalido o no existe (compilalo una vez primero).",
            },
        )

    if not _COMPONENT_RE.match(component):
        return JSONResponse(
            status_code=400,
            content={
                "success": False,
                "error": "Componente invalido. Formato: namespace/nombre[^version]",
            },
        )

    if not acquire_project(project_name):
        return JSONResponse(
            status_code=409,
            content={
                "success": False,
                "error": "El proyecto esta ocupado compilando o flasheando.",
            },
        )

    try:
        res = run_idf(["add-dependency", component], cwd=project_dir(project_name))
        if res.get("code") != 0:
            return JSONResponse(
                status_code=400,
                content={"success": False, "error": res.get("output", "")},
            )
        return JSONResponse(
            status_code=200,
            content={
                "success": True,
                "message": (
                    f"Componente {component} agregado a {project_name}. "
                    "Se descargara al compilar."
                ),
                "output": res.get("output", ""),
            },
        )
    finally:
        release_project(project_name)
