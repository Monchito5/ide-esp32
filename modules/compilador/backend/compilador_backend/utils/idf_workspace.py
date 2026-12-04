# Archivo: modules/compilador/backend/compilador_backend/utils/idf_workspace.py
"""Utilidades portables para gestion de workspace ESP-IDF y ejecucion de procesos."""

import json
import os
import re
import shutil
import sqlite3
import subprocess
import threading
import time
from pathlib import Path
from typing import Callable

from ide_core.config.constants import DIRECTORIO_DATOS
from ide_core.db.connection import ErrorConexion, conexion
from ide_core.utils.logger import log_sistema

TARGETS = [
    {"id": "esp32", "name": "ESP32"},
    {"id": "esp32s2", "name": "ESP32-S2"},
    {"id": "esp32s3", "name": "ESP32-S3"},
    {"id": "esp32c3", "name": "ESP32-C3"},
    {"id": "esp32c6", "name": "ESP32-C6"},
    {"id": "esp32h2", "name": "ESP32-H2"},
]
TARGET_IDS = [item["id"] for item in TARGETS]

NAME_RE = re.compile(r"^[A-Za-z0-9_-]{1,64}$")
FILE_RE = re.compile(r"^[A-Za-z0-9_-]+\.(c|cpp|h|hpp)$")
SOURCE_RE = re.compile(r"\.(c|cpp)$")
PORT_RE = re.compile(r"^[A-Za-z0-9_./\\-]{1,128}$")
_TARGET_CFG_RE = re.compile(r'^CONFIG_IDF_TARGET="([^"]+)"', re.MULTILINE)
_HEAVY_IDF_RE = re.compile(
    r"\b(esp_wifi|esp_http|esp_https|mqtt_client|lwip|esp_bt|nimble|"
    r"nvs_flash|esp_spiffs|esp_vfs_fat|mdns|sdmmc|tinyusb|usb/)\b"
)
_LIGHT_COMPONENTS = (
    "freertos",
    "log",
    "esp_timer",
    "driver",
    "esp_driver_gpio",
    "esp_driver_uart",
    "esp_driver_ledc",
    "esp_driver_i2c",
    "esp_driver_spi",
    "esp_adc",
    "spi_flash",
)

_STATE_LOCK = threading.Lock()
proyectos_ocupados: set[str] = set()
proyectos_compilando: set[str] = set()
puertos_ocupados: set[str] = set()
_PROCESOS_COMPILACION: dict[str, subprocess.Popen] = {}
_CACHE_VERSION_IDF: tuple[float, dict] | None = None
_TTL_CACHE_VERSION_S = 300.0


def get_workspace_dir() -> Path:
    """Devuelve el directorio del workspace de compilacion, sin rutas fijas."""
    env_override = os.environ.get("COMPILADOR_WORKSPACE_DIR", "").strip()
    root = (
        Path(env_override)
        if env_override
        else (DIRECTORIO_DATOS / "compilador_workspace")
    )
    root.mkdir(parents=True, exist_ok=True)
    return root


def _obtener_entorno_espressif() -> tuple[str | None, Path | None, dict[str, str]]:
    """Reutiliza el detector EIM/ESP-IDF del modulo Sketch con fallback seguro."""
    try:
        from sketch_backend.esp_idf_backend import preparar_entorno_idf

        python_exe, idf_script, env_dict, _err = preparar_entorno_idf()
        if python_exe and idf_script and env_dict:
            return python_exe, idf_script, env_dict
    except Exception:
        pass
    env = os.environ.copy()
    env.setdefault("PYTHONUTF8", "1")
    env.setdefault("PYTHONIOENCODING", "utf-8")
    idf_path = env.get("IDF_PATH")
    if idf_path:
        cand = Path(idf_path) / "tools" / "idf.py"
        if cand.is_file():
            py = env.get("IDF_PYTHON") or shutil.which("python") or "python"
            return py, cand, env
    return None, None, env


def build_idf_command(args: list[str]) -> tuple[list[str], dict[str, str], bool]:
    """Construye comando y entorno para invocar idf.py sin shell cuando es posible."""
    python_exe, idf_script, env = _obtener_entorno_espressif()
    if python_exe and idf_script:
        return [python_exe, str(idf_script), *args], env, False
    return ["idf.py", *args], env, True


def build_esptool_command(args: list[str]) -> tuple[list[str], dict[str, str], bool]:
    """Construye comando para invocar esptool dentro del Python de ESP-IDF."""
    python_exe, _idf_script, env = _obtener_entorno_espressif()
    if python_exe:
        return [python_exe, "-m", "esptool", *args], env, False
    return ["esptool.py", *args], env, True


def run_process(
    cmd: list[str],
    *,
    cwd: Path | str | None = None,
    env: dict[str, str] | None = None,
    shell: bool = False,
    on_line: Callable[[str], None] | None = None,
    timeout_s: float | None = None,
    nombre: str | None = None,
    cancel_project: str | None = None,
) -> dict:
    """Ejecuta un proceso hijo capturando salida completa y lineas en vivo."""
    proc_env = dict(env or os.environ)
    proc_env["PYTHONUNBUFFERED"] = "1"
    label = nombre or (cmd[0] if cmd else "proceso")
    output_chunks: list[str] = []
    timed_out = False

    popen_kwargs: dict[str, object] = {}
    if os.name == "nt":
        popen_kwargs["creationflags"] = getattr(subprocess, "CREATE_NO_WINDOW", 0)

    try:
        proc = subprocess.Popen(
            cmd,
            cwd=str(cwd) if cwd else None,
            env=proc_env,
            shell=shell,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            encoding="utf-8",
            errors="replace",
            **popen_kwargs,
        )
    except FileNotFoundError as exc:
        return {
            "code": -1,
            "output": (
                f"No se pudo ejecutar {label}: {exc}. "
                "Verifica que Espressif ESP-IDF este instalado o IDF_PATH configurado."
            ),
            "spawn_error": True,
            "timed_out": False,
        }
    except Exception as exc:
        return {
            "code": -1,
            "output": f"No se pudo ejecutar {label}: {exc}.",
            "spawn_error": True,
            "timed_out": False,
        }

    if cancel_project:
        with _STATE_LOCK:
            _PROCESOS_COMPILACION[cancel_project] = proc

    timer: threading.Timer | None = None
    if timeout_s is not None and timeout_s > 0:

        def _kill_on_timeout() -> None:
            nonlocal timed_out
            timed_out = True
            try:
                if os.name == "nt" and proc.poll() is None:
                    subprocess.run(
                        ["taskkill", "/F", "/T", "/PID", str(proc.pid)],
                        capture_output=True,
                        timeout=3,
                        check=False,
                        creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
                    )
                if proc.poll() is None:
                    proc.kill()
            except Exception:
                pass
            finally:
                if proc.stdout is not None:
                    try:
                        proc.stdout.close()
                    except Exception:
                        pass

        timer = threading.Timer(timeout_s, _kill_on_timeout)
        timer.daemon = True
        timer.start()

    pending = ""
    try:
        if proc.stdout is not None:
            try:
                while True:
                    chunk = proc.stdout.read(256)
                    if not chunk:
                        break
                    output_chunks.append(chunk)
                    if on_line is not None:
                        pending += chunk
                        parts = re.split(r"\r\n|\n|\r", pending)
                        pending = parts.pop()
                        for linea in parts:
                            limpia = linea.strip()
                            if limpia:
                                on_line(limpia)
            except (ValueError, OSError):
                if not timed_out:
                    raise
        try:
            code = proc.wait(timeout=2 if timed_out else None)
        except subprocess.TimeoutExpired:
            code = -9
        if on_line is not None and pending.strip():
            on_line(pending.strip())
    finally:
        if cancel_project:
            with _STATE_LOCK:
                if _PROCESOS_COMPILACION.get(cancel_project) is proc:
                    _PROCESOS_COMPILACION.pop(cancel_project, None)
        if timer is not None:
            timer.cancel()
        if proc.stdout is not None:
            try:
                proc.stdout.close()
            except Exception:
                pass

    return {
        "code": code,
        "output": "".join(output_chunks),
        "spawn_error": False,
        "timed_out": timed_out,
    }


def _terminar_proceso_arbol(proc: subprocess.Popen) -> None:
    """Termina un subproceso y sus hijos de forma segura."""
    try:
        if os.name == "nt" and proc.poll() is None:
            subprocess.run(
                ["taskkill", "/F", "/T", "/PID", str(proc.pid)],
                capture_output=True,
                timeout=3,
                check=False,
                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
            )
        if proc.poll() is None:
            proc.kill()
    except Exception:
        pass
    if proc.stdout is not None:
        try:
            proc.stdout.close()
        except Exception:
            pass


def run_idf(args: list[str], **kwargs) -> dict:
    """Ejecuta idf.py con los argumentos indicados."""
    cmd, env, shell = build_idf_command(args)
    return run_process(cmd, env=env, shell=shell, nombre="idf.py", **kwargs)


def run_esptool(args: list[str], **kwargs) -> dict:
    """Ejecuta esptool con los argumentos indicados."""
    cmd, env, shell = build_esptool_command(args)
    return run_process(cmd, env=env, shell=shell, nombre="esptool", **kwargs)


def project_dir(project_name: str) -> Path:
    """Devuelve la ruta del proyecto dentro del workspace del compilador."""
    return get_workspace_dir() / project_name


def write_if_changed(path: Path, content: str) -> None:
    """Escribe un archivo solo si su contenido cambio (evita reconfigurar CMake)."""
    if path.is_file():
        try:
            if path.read_text(encoding="utf-8") == content:
                return
        except OSError:
            pass
    path.write_text(content, encoding="utf-8")


def _resolver_priv_requires_ligeros(files: list[dict]) -> tuple[bool, list[str]]:
    """Determina si el sketch puede compilar con MINIMAL_BUILD ON de ESP-IDF."""
    contenido_total = "\n".join(str(f.get("content") or "") for f in files)
    if _HEAVY_IDF_RE.search(contenido_total):
        return False, []

    _py, _script, env = _obtener_entorno_espressif()
    idf_path_raw = env.get("IDF_PATH", "").strip()
    if not idf_path_raw:
        return False, []
    comps_dir = Path(idf_path_raw) / "components"
    if not comps_dir.is_dir():
        return False, []

    reqs = [c for c in _LIGHT_COMPONENTS if (comps_dir / c).is_dir()]
    if not reqs:
        return False, []
    return True, reqs


def write_project(project_name: str, files: list[dict]) -> Path:
    """Genera/actualiza estructura CMake minima de un proyecto ESP-IDF."""
    root = project_dir(project_name)
    main_dir = root / "main"
    main_dir.mkdir(parents=True, exist_ok=True)

    nuevos = {f["name"] for f in files}
    for entry in main_dir.iterdir():
        if entry.is_file() and FILE_RE.match(entry.name) and entry.name not in nuevos:
            entry.unlink()

    for f in files:
        write_if_changed(main_dir / f["name"], f["content"])

    usar_minimo, reqs = _resolver_priv_requires_ligeros(files)
    fuentes = " ".join(f'"{f["name"]}"' for f in files if SOURCE_RE.search(f["name"]))
    linea_minimal = "idf_build_set_property(MINIMAL_BUILD ON)\n" if usar_minimo else ""
    bloque_req = (
        f'\n                       PRIV_REQUIRES {" ".join(reqs)}' if reqs else ""
    )

    write_if_changed(
        root / "CMakeLists.txt",
        (
            "# Generado por el IDE ESP32 - no editar a mano\n"
            "cmake_minimum_required(VERSION 3.16)\n"
            "include($ENV{IDF_PATH}/tools/cmake/project.cmake)\n"
            f"{linea_minimal}"
            f"project({project_name})\n"
        ),
    )
    write_if_changed(
        main_dir / "CMakeLists.txt",
        (
            "# Generado por el IDE ESP32 - no editar a mano\n"
            f"idf_component_register(SRCS {fuentes}\n"
            f'                       INCLUDE_DIRS "."{bloque_req})\n'
        ),
    )
    return root


def current_target(dir_path: Path) -> str | None:
    """Lee el target activo desde sdkconfig si el proyecto ya fue configurado."""
    sdkconfig = dir_path / "sdkconfig"
    if not sdkconfig.is_file():
        return None
    try:
        text = sdkconfig.read_text(encoding="utf-8", errors="ignore")
    except OSError:
        return None
    match = _TARGET_CFG_RE.search(text)
    return match.group(1) if match else None


def _infer_flash_offset(filename: str, target: str) -> str:
    lower = filename.lower()
    norm = (target or "esp32").lower().replace("-", "")
    if "bootloader" in lower:
        return (
            "0x0"
            if norm in {"esp32s3", "esp32c3", "esp32c6", "esp32h2", "esp32c2"}
            else "0x1000"
        )
    if "partition" in lower:
        return "0x8000"
    if "ota_data" in lower:
        return "0xd000"
    return "0x10000"


def collect_binaries(dir_path: Path, target: str) -> list[dict]:
    """Recopila metadatos de artefactos .bin generados en build/."""
    build_dir = dir_path / "build"
    if not build_dir.is_dir():
        return []
    resultados: list[dict] = []
    for path in sorted(build_dir.rglob("*.bin")):
        if "CMakeFiles" in path.parts or not path.is_file():
            continue
        rel = path.relative_to(dir_path).as_posix()
        resultados.append(
            {
                "filename": path.name,
                "relative_path": rel,
                "absolute_path": str(path.resolve()),
                "size_bytes": path.stat().st_size,
                "flash_offset": _infer_flash_offset(path.name, target),
            }
        )
    return resultados


def acquire_project(project_name: str) -> bool:
    """Reserva un proyecto para compilar o flashear de forma excluyente."""
    with _STATE_LOCK:
        if project_name in proyectos_ocupados:
            return False
        proyectos_ocupados.add(project_name)
        return True


def release_project(project_name: str) -> None:
    with _STATE_LOCK:
        proyectos_ocupados.discard(project_name)


def mark_compile_started(project_name: str) -> None:
    with _STATE_LOCK:
        proyectos_compilando.add(project_name)


def clear_compile_state(project_name: str) -> None:
    with _STATE_LOCK:
        proyectos_compilando.discard(project_name)
        _PROCESOS_COMPILACION.pop(project_name, None)


def is_project_compiling(project_name: str) -> bool:
    with _STATE_LOCK:
        return project_name in proyectos_compilando


def cancel_project_build(project_name: str) -> bool:
    """Cancela la compilacion activa del proyecto para evitar 409 tras timeout."""
    with _STATE_LOCK:
        proc = _PROCESOS_COMPILACION.get(project_name)
        en_compilacion = (
            project_name in proyectos_compilando or project_name in proyectos_ocupados
        )
        if proc is None:
            proyectos_compilando.discard(project_name)
            proyectos_ocupados.discard(project_name)
            _PROCESOS_COMPILACION.pop(project_name, None)
    if proc is not None:
        _terminar_proceso_arbol(proc)
        return True
    return en_compilacion


def acquire_port(port: str) -> bool:
    with _STATE_LOCK:
        if port in puertos_ocupados:
            return False
        puertos_ocupados.add(port)
        return True


def release_port(port: str) -> None:
    with _STATE_LOCK:
        puertos_ocupados.discard(port)


def registrar_ejecucion_bd(
    *,
    tipo: str,
    proyecto: str,
    target: str | None = None,
    puerto: str | None = None,
    exito: bool = False,
    resumen: str = "",
    errores: list[dict] | None = None,
) -> None:
    """Registra una ejecucion de compilacion o flasheo en SQLite de forma segura."""
    try:
        with conexion() as conn:
            conn.execute(
                """
                INSERT INTO compilador_ejecuciones
                    (tipo, proyecto, target, puerto, exito, resumen, errores_json)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    tipo,
                    proyecto,
                    target,
                    puerto,
                    1 if exito else 0,
                    resumen[:500],
                    json.dumps(errores or [], ensure_ascii=False),
                ),
            )
    except (ErrorConexion, sqlite3.Error) as exc:
        if "no such table" not in str(exc).lower():
            log_sistema.warning(
                "No se pudo registrar historial compilador en SQLite: %s", exc
            )
