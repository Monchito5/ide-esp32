# Archivo: modules/compilador/backend/compilador_backend/controllers/flash_controller.py
"""Controlador de puertos USB, esptool handshake y flasheo WS/HTTP ESP-IDF."""

import asyncio
import json
import re
import threading
import uuid
from collections.abc import Callable
from datetime import datetime, timezone

from compilador_backend.utils.chip_info import parse_chip_info
from compilador_backend.utils.idf_workspace import (
    NAME_RE,
    PORT_RE,
    acquire_port,
    acquire_project,
    project_dir,
    registrar_ejecucion_bd,
    release_port,
    release_project,
    run_esptool,
    run_idf,
)
from fastapi import WebSocket, WebSocketDisconnect
from fastapi.responses import JSONResponse
from serial.tools import list_ports

_WRITING_PREFIX_RE = re.compile(r"^Writing at 0x[0-9a-f]+", re.IGNORECASE)
_PCT_RE = re.compile(r"(\d+(?:\.\d+)?)\s*%")
_WROTE_RE = re.compile(r"^Wrote \d+ bytes")
_CONNECTING_RE = re.compile(r"Connecting")
_ERASING_RE = re.compile(r"Erasing|will be erased", re.IGNORECASE)
_VERIFYING_RE = re.compile(r"Hash of data verified")
_LINE_ERR_RE = re.compile(r"error|failed|timed out|could not open", re.IGNORECASE)
_ZERO_ERR_RE = re.compile(r"0 errors", re.IGNORECASE)

_JOBS_LOCK = threading.Lock()
_FLASH_JOBS: dict[str, dict] = {}
_MAX_FLASH_JOBS = 20
_MAX_JOB_EVENTS = 200


def _publicar_menu_log(mensaje: str, nivel: str = "INFO") -> None:
    try:
        from menu_log_backend.modulo import publish

        publish(mensaje, level=nivel, source="compilador")
    except Exception:
        pass


def _suspender_monitor(port: str):
    try:
        from herramientas_backend.controllers.monitor_serie import (
            suspender_monitor_puerto,
        )

        return suspender_monitor_puerto(port)
    except Exception:
        return None


def _reanudar_monitor(snapshot) -> None:
    if not snapshot:
        return
    try:
        from herramientas_backend.controllers.monitor_serie import (
            reanudar_monitor_puerto,
        )

        reanudar_monitor_puerto(snapshot)
    except Exception:
        pass


def listar_puertos() -> JSONResponse:
    """Lista los puertos seriales USB detectados por pyserial."""
    try:
        puertos = []
        for p in list_ports.comports():
            puertos.append(
                {
                    "path": p.device,
                    "manufacturer": p.manufacturer or "Desconocido",
                    "serialNumber": p.serial_number or "",
                    "vendorId": f"0x{p.vid:04X}" if p.vid is not None else "",
                    "productId": f"0x{p.pid:04X}" if p.pid is not None else "",
                    "description": p.description or "",
                }
            )
        return JSONResponse(
            status_code=200, content={"success": True, "ports": puertos}
        )
    except Exception as exc:
        return JSONResponse(
            status_code=500,
            content={
                "success": False,
                "error": f"Error al detectar puertos USB: {exc}",
            },
        )


def verificar_conexion(port: str) -> JSONResponse:
    """Sondea el chip via esptool read_mac para confirmar respuesta fisica del ESP32."""
    puerto = (port or "").strip()
    if not PORT_RE.match(puerto):
        return JSONResponse(
            status_code=400,
            content={
                "success": False,
                "connected": False,
                "message": "Puerto invalido.",
            },
        )
    if not acquire_port(puerto):
        return JSONResponse(
            status_code=409,
            content={
                "success": False,
                "connected": False,
                "port": puerto,
                "message": "El puerto esta en uso (flasheo o verificacion en curso).",
            },
        )
    snap_monitor = _suspender_monitor(puerto)
    try:
        res = run_esptool(
            ["--port", puerto, "--baud", "115200", "read_mac"], timeout_s=20.0
        )
        info = parse_chip_info(
            res.get("output", ""),
            int(res.get("code", -1)),
            timed_out=bool(res.get("timed_out")),
        )
        return JSONResponse(
            status_code=200,
            content={
                "success": True,
                "port": puerto,
                **info,
                "checkedAt": datetime.now(timezone.utc).isoformat(),
                "log": res.get("output", ""),
            },
        )
    finally:
        _reanudar_monitor(snap_monitor)
        release_port(puerto)


def contar_imagenes(dir_path) -> int:
    """Lee flasher_args.json para saber cuantas imagenes escribira esptool."""
    flasher_args = dir_path / "build" / "flasher_args.json"
    if not flasher_args.is_file():
        return 3
    try:
        data = json.loads(flasher_args.read_text(encoding="utf-8"))
        flash_files = data.get("flash_files") or {}
        return max(1, len(flash_files))
    except Exception:
        return 3


def parsear_linea_flasheo(texto: str, escritas: int, total: int) -> tuple[dict, int]:
    """Convierte una linea de idf.py flash en un evento estructurado de progreso."""
    stage = None
    progress = None
    nuevas_escritas = escritas

    pct_match = _PCT_RE.search(texto) if _WRITING_PREFIX_RE.match(texto) else None
    if pct_match:
        stage = "WRITING_FLASH"
        pct = min(100.0, float(pct_match.group(1)))
        progress = round((escritas * 100.0 + pct) / max(1, total))
    elif _WROTE_RE.match(texto):
        nuevas_escritas = min(total, escritas + 1)
        stage = "WRITING_FLASH"
        progress = round((nuevas_escritas * 100.0) / max(1, total))
    elif _CONNECTING_RE.search(texto):
        stage = "CONNECTING"
    elif _ERASING_RE.search(texto):
        stage = "ERASING"
    elif _VERIFYING_RE.search(texto):
        stage = "VERIFYING"

    es_error = bool(_LINE_ERR_RE.search(texto) and not _ZERO_ERR_RE.search(texto))
    tipo = "WARNING" if es_error else ("PROGRESS" if progress is not None else "INFO")
    evento = {
        "type": tipo,
        "stage": stage or "FLASHING",
        "progress": progress,
        "message": texto,
    }
    return evento, nuevas_escritas


def _validar_parametros_flash(
    payload: dict,
) -> tuple[str | None, str | None, int | None, str | None]:
    port = str(payload.get("port") or "").strip()
    project_name = str(payload.get("projectName") or "").strip()
    if (
        not port
        or not PORT_RE.match(port)
        or not project_name
        or not NAME_RE.match(project_name)
    ):
        return None, None, None, "Faltan parametros validos: port y projectName."
    try:
        baud = int(payload.get("baudrate", 460800))
    except (TypeError, ValueError):
        return None, None, None, f"Baudrate invalido: {payload.get('baudrate')}"
    if baud < 9600 or baud > 2000000:
        return None, None, None, f"Baudrate invalido: {baud}"
    return port, project_name, baud, None


def _ejecutar_flasheo_core(
    *,
    port: str,
    project_name: str,
    baud: int,
    emit: Callable[[dict], None],
) -> bool:
    """Ejecuta idf.py flash enviando eventos progresivos via callback `emit`."""
    dir_path = project_dir(project_name)
    if not (dir_path / "build" / "flasher_args.json").is_file():
        emit(
            {
                "type": "ERROR",
                "stage": "INIT",
                "progress": None,
                "message": f'El proyecto "{project_name}" no esta compilado. Compilalo primero.',
            }
        )
        return False

    if not acquire_project(project_name):
        emit(
            {
                "type": "ERROR",
                "stage": "INIT",
                "progress": None,
                "message": "Este proyecto ya se esta compilando o flasheando.",
            }
        )
        return False

    if not acquire_port(port):
        release_project(project_name)
        emit(
            {
                "type": "ERROR",
                "stage": "INIT",
                "progress": None,
                "message": (
                    f"El puerto {port} esta en uso. "
                    "Espera a que termine la operacion actual."
                ),
            }
        )
        return False

    total = contar_imagenes(dir_path)
    escritas_ref = [0]

    def on_line(texto: str) -> None:
        evento, escritas_ref[0] = parsear_linea_flasheo(texto, escritas_ref[0], total)
        emit(evento)

    emit(
        {
            "type": "INFO",
            "stage": "CONNECTING",
            "progress": 0,
            "message": f'Flasheando "{project_name}" en {port} a {baud} baudios...',
        }
    )

    snap_monitor = _suspender_monitor(port)
    try:
        res = run_idf(
            ["-p", port, "-b", str(baud), "flash"], cwd=dir_path, on_line=on_line
        )
        code = int(res.get("code", -1))
        if code == 0:
            msg = "Código cargado"
            emit({"type": "SUCCESS", "stage": "DONE", "progress": 100, "message": msg})
            registrar_ejecucion_bd(
                tipo="flash",
                proyecto=project_name,
                puerto=port,
                exito=True,
                resumen=msg,
            )
            _publicar_menu_log(f"[{project_name}] {msg}", "SUCCESS")
            return True

        msg = (
            "No se pudo ejecutar idf.py. Verifica la instalacion de ESP-IDF."
            if res.get("spawn_error")
            else (
                f"El flasheo fallo (codigo {code}). Verifica que el puerto {port} "
                "no este ocupado y manten presionado BOOT si se queda en 'Connecting...'."
            )
        )
        emit({"type": "ERROR", "stage": "FAILED", "progress": None, "message": msg})
        registrar_ejecucion_bd(
            tipo="flash",
            proyecto=project_name,
            puerto=port,
            exito=False,
            resumen=msg,
        )
        _publicar_menu_log(f"[{project_name}] {msg}", "ERROR")
        return False
    finally:
        _reanudar_monitor(snap_monitor)
        release_project(project_name)
        release_port(port)


async def manejar_flasheo_websocket(websocket: WebSocket) -> None:
    """Canal WebSocket /ws/flash compatible con flash-websocket.schema.json."""
    await websocket.accept()
    loop = asyncio.get_running_loop()
    desconectado = threading.Event()

    async def send_async(msg: dict) -> None:
        if desconectado.is_set():
            return
        try:
            await websocket.send_text(json.dumps(msg, ensure_ascii=False))
        except (WebSocketDisconnect, RuntimeError, Exception):
            desconectado.set()

    await send_async(
        {
            "type": "INFO",
            "stage": "CONNECTED",
            "progress": None,
            "message": "Canal WebSocket conectado con el backend de flasheo.",
        }
    )

    try:
        while not desconectado.is_set():
            raw = await websocket.receive_text()
            try:
                data = json.loads(raw)
            except json.JSONDecodeError:
                await send_async(
                    {
                        "type": "ERROR",
                        "stage": "INIT",
                        "progress": None,
                        "message": "Formato JSON invalido en mensaje WebSocket.",
                    }
                )
                continue

            action = data.get("action")
            if action != "START_FLASH":
                await send_async(
                    {
                        "type": "WARNING",
                        "stage": "INIT",
                        "progress": None,
                        "message": f"Accion no reconocida: {action}",
                    }
                )
                continue

            payload = data.get("payload") or {}
            port, project_name, baud, err = _validar_parametros_flash(payload)
            if err or port is None or project_name is None or baud is None:
                await send_async(
                    {
                        "type": "ERROR",
                        "stage": "INIT",
                        "progress": None,
                        "message": err or "Parametros invalidos.",
                    }
                )
                continue

            def emit_threadsafe(msg: dict) -> None:
                if desconectado.is_set():
                    return
                try:
                    asyncio.run_coroutine_threadsafe(send_async(msg), loop)
                except RuntimeError:
                    desconectado.set()

            await asyncio.to_thread(
                _ejecutar_flasheo_core,
                port=port,
                project_name=project_name,
                baud=baud,
                emit=emit_threadsafe,
            )
    except WebSocketDisconnect:
        desconectado.set()
        return


def _podar_trabajos_antiguos() -> None:
    if len(_FLASH_JOBS) <= _MAX_FLASH_JOBS:
        return
    terminados = [k for k, v in _FLASH_JOBS.items() if v.get("done")]
    for job_id in terminados[: len(_FLASH_JOBS) - _MAX_FLASH_JOBS]:
        _FLASH_JOBS.pop(job_id, None)


def iniciar_flasheo_http(payload: dict) -> JSONResponse:
    """Inicia flasheo asincrono por HTTP y devuelve job_id para polling desde Flutter."""
    port, project_name, baud, err = _validar_parametros_flash(payload or {})
    if err or port is None or project_name is None or baud is None:
        return JSONResponse(
            status_code=400,
            content={"success": False, "message": err or "Parametros invalidos."},
        )

    job_id = uuid.uuid4().hex[:12]
    with _JOBS_LOCK:
        _podar_trabajos_antiguos()
        _FLASH_JOBS[job_id] = {
            "job_id": job_id,
            "projectName": project_name,
            "port": port,
            "baudrate": baud,
            "status": "RUNNING",
            "stage": "CONNECTING",
            "progress": 0,
            "message": f"Iniciando flasheo de {project_name} en {port}...",
            "done": False,
            "success": False,
            "events": [],
        }

    def emit_job(msg: dict) -> None:
        with _JOBS_LOCK:
            job = _FLASH_JOBS.get(job_id)
            if job is None:
                return
            events: list[dict] = job["events"]
            events.append(msg)
            if len(events) > _MAX_JOB_EVENTS:
                del events[: len(events) - _MAX_JOB_EVENTS]
            job["stage"] = msg.get("stage", job["stage"])
            if msg.get("progress") is not None:
                job["progress"] = msg["progress"]
            job["message"] = msg.get("message", job["message"])

    def worker() -> None:
        ok = _ejecutar_flasheo_core(
            port=port,
            project_name=project_name,
            baud=baud,
            emit=emit_job,
        )
        with _JOBS_LOCK:
            job = _FLASH_JOBS.get(job_id)
            if job is not None:
                job["done"] = True
                job["success"] = ok
                job["status"] = "DONE" if ok else "FAILED"

    threading.Thread(
        target=worker, daemon=True, name=f"compilador-flash-{job_id}"
    ).start()
    return JSONResponse(
        status_code=202,
        content={"success": True, "job_id": job_id, "status": "RUNNING"},
    )


def obtener_estado_flasheo(job_id: str) -> JSONResponse:
    """Devuelve el estado y eventos recientes de un trabajo de flasheo HTTP."""
    with _JOBS_LOCK:
        job = _FLASH_JOBS.get(job_id)
        if job is None:
            return JSONResponse(
                status_code=404,
                content={
                    "success": False,
                    "message": "Trabajo de flasheo no encontrado.",
                },
            )
        copia = {**job, "events": list(job["events"])}
    return JSONResponse(status_code=200, content={"success": True, **copia})
