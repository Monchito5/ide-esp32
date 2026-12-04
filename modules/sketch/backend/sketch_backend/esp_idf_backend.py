"""Backend de compilacion ESP-IDF para el modulo Sketch."""

import argparse
import json
import os
import re
import shutil
import subprocess
import threading
import time
from pathlib import Path

# Ruta predeterminada de ESP-IDF 6.1.
# Si IDF_PATH existe en el entorno, se utiliza primero.
IDF_PATH_PREDETERMINADO = Path(r"C:\esp\v6.1.1\esp-idf")

_CACHE_ENTORNO_LOCK = threading.Lock()
_CACHE_ENTORNO: dict[
    tuple[str, str, str],
    tuple[float, tuple[str | None, Path | None, dict[str, str] | None, str | None]],
] = {}
_TTL_CACHE_ENTORNO_S = 600.0


def limpiar_cache_idf() -> None:
    """Invalida la cache en memoria del entorno ESP-IDF (util en pruebas)."""
    with _CACHE_ENTORNO_LOCK:
        _CACHE_ENTORNO.clear()


def _manifiestos_eim_candidatos() -> list[Path]:
    home = Path.home()
    rutas: list[Path] = []
    espressif_env = os.environ.get("ESPRESSIF_PATH")
    if espressif_env:
        base = Path(espressif_env).expanduser()
        rutas.extend([base / "eim_idf.json", base / "tools" / "eim_idf.json"])
    rutas.extend(
        [
            Path(r"C:\Espressif\tools\eim_idf.json"),
            Path(r"C:\Espressif\eim_idf.json"),
            home / ".espressif" / "tools" / "eim_idf.json",
            home / ".espressif" / "eim_idf.json",
            Path(r"E:\DATOS\PROGRAMAS\esp\.espressif\eim_idf.json"),
            Path(r"E:\Espressif\tools\eim_idf.json"),
        ]
    )
    vistos: set[str] = set()
    unicos: list[Path] = []
    for r in rutas:
        clave = str(r).lower()
        if clave not in vistos:
            vistos.add(clave)
            unicos.append(r)
    return unicos


def _leer_entradas_eim() -> list[dict]:
    """Lee instalaciones validas registradas en manifiestos oficiales eim_idf.json."""
    entradas: list[dict] = []
    unidad_sistema = os.environ.get("SystemDrive", "C:").rstrip("\\/").lower()

    for manifest in _manifiestos_eim_candidatos():
        if not manifest.is_file():
            continue
        try:
            data = json.loads(manifest.read_text(encoding="utf-8", errors="ignore"))
        except Exception:
            continue
        selected_id = str(data.get("idfSelectedId") or "")
        for item in data.get("idfInstalled") or []:
            if not isinstance(item, dict):
                continue
            idf_raw = str(item.get("path") or "").strip()
            if not idf_raw:
                continue
            idf_dir = Path(idf_raw)
            if not (idf_dir / "tools" / "idf.py").is_file():
                continue
            tools_raw = str(item.get("idfToolsPath") or "").strip()
            python_raw = str(item.get("python") or "").strip()
            en_ssd_sistema = (
                idf_dir.drive.lower() == unidad_sistema
                if os.name == "nt" and idf_dir.drive
                else True
            )
            tools_ok = bool(tools_raw and Path(tools_raw).is_dir())
            python_ok = bool(python_raw and Path(python_raw).is_file())
            seleccionado = bool(selected_id and item.get("id") == selected_id)
            score = (
                (100 if en_ssd_sistema else 0)
                + (20 if tools_ok else 0)
                + (20 if python_ok else 0)
                + (10 if seleccionado else 0)
            )
            entradas.append(
                {
                    "idf_path": idf_dir.resolve(),
                    "tools_path": Path(tools_raw).resolve() if tools_ok else None,
                    "python": Path(python_raw).resolve() if python_ok else None,
                    "score": score,
                }
            )

    entradas.sort(key=lambda e: e["score"], reverse=True)
    return entradas


def _raices_busqueda_espressif() -> list[Path]:
    """Genera directorios candidatos donde EIM o el instalador de Espressif ubican ESP-IDF."""
    candidatos: list[Path] = []

    for var in ("IDF_PATH", "ESP_IDF_PATH"):
        idf_path_env = os.environ.get(var)
        if idf_path_env:
            candidatos.append(Path(idf_path_env).expanduser())

    for entrada in _leer_entradas_eim():
        candidatos.append(entrada["idf_path"])

    espressif_env = os.environ.get("ESPRESSIF_PATH")
    raices_eim: list[Path] = []
    if espressif_env:
        raices_eim.append(Path(espressif_env).expanduser())

    home = Path.home()
    candidatos.extend(
        [
            IDF_PATH_PREDETERMINADO,
            Path(r"C:\esp\esp-idf"),
            home / "esp" / "esp-idf",
        ]
    )

    raices_eim.extend(
        [
            Path(r"C:\esp"),
            Path(r"C:\Espressif\frameworks"),
            Path(r"C:\Espressif"),
            Path(r"C:\espp"),
            home / ".espressif" / "frameworks",
            home / ".espressif",
            Path(r"E:\Espressif\frameworks"),
            Path(r"E:\esp\.espressif"),
            Path(r"D:\Espressif\frameworks"),
            Path(r"D:\esp\.espressif"),
            Path(r"E:\DATOS\PROGRAMAS\esp\.espressif"),
        ]
    )

    for base in raices_eim:
        if base.is_dir():
            if (base / "tools" / "idf.py").is_file():
                candidatos.append(base)
            for sub in sorted(base.glob("v*/esp-idf"), reverse=True):
                if sub.is_dir():
                    candidatos.append(sub)
            for sub in sorted(base.glob("*esp-idf*"), reverse=True):
                if sub.is_dir():
                    candidatos.append(sub)

    return candidatos


def _resolver_tools_y_python(idf_path: Path) -> tuple[Path | None, Path | None]:
    """Localiza IDF_TOOLS_PATH y python.exe de EIM asociados al `idf_path` dado."""
    idf_resolved = idf_path.resolve()
    for entrada in _leer_entradas_eim():
        if entrada["idf_path"] == idf_resolved:
            return entrada["tools_path"], entrada["python"]

    candidatos_tools = [
        idf_resolved.parent / "tools",
        Path(r"C:\Espressif\tools"),
        Path.home() / ".espressif" / "tools",
    ]
    tools_dir = next((p for p in candidatos_tools if p.is_dir()), None)
    if tools_dir is None:
        return None, None

    py_exe: Path | None = None
    carpeta_py = tools_dir / "python"
    if carpeta_py.is_dir():
        patrones = (
            ("*/venv/Scripts/python.exe", "*/venv/bin/python")
            if os.name == "nt"
            else ("*/venv/bin/python",)
        )
        for patron in patrones:
            encontrados = sorted(carpeta_py.glob(patron), reverse=True)
            if encontrados:
                py_exe = encontrados[0]
                break
    return tools_dir, py_exe


def _subdirectorios_herramientas(tools_dir: Path) -> list[Path]:
    """Recopila carpetas ejecutables del toolchain dentro de `IDF_TOOLS_PATH`."""
    rutas: list[Path] = []
    specs = (
        ("ccache", "*"),
        ("cmake", "*/bin"),
        ("ninja", "*"),
        ("idf-exe", "*"),
        ("dfu-util", "*"),
        ("xtensa-esp-elf", "*/xtensa-esp-elf/bin"),
        ("riscv32-esp-elf", "*/riscv32-esp-elf/bin"),
        ("esp32ulp-elf", "*/esp32ulp-elf/bin"),
        ("esp-clang", "*/esp-clang/bin"),
        ("openocd-esp32", "*/openocd-esp32/bin"),
        ("xtensa-esp-elf-gdb", "*/xtensa-esp-elf-gdb/bin"),
        ("riscv32-esp-elf-gdb", "*/riscv32-esp-elf-gdb/bin"),
    )
    for carpeta, patron in specs:
        base = tools_dir / carpeta
        if not base.is_dir():
            continue
        coincidencias = sorted(base.glob(patron), reverse=True)
        for cand in coincidencias:
            if not cand.is_dir():
                continue
            rutas.append(cand)
            if carpeta in ("ccache", "dfu-util"):
                for sub in sorted(cand.iterdir(), reverse=True):
                    if sub.is_dir():
                        rutas.append(sub)
    return rutas


def _leer_version_idf_cmake(idf_path: Path) -> tuple[str, str]:
    """Lee ESP_IDF_VERSION (major.minor) e IDF_VERSION (major.minor.patch) desde version.cmake."""
    version_cmake = idf_path / "tools" / "cmake" / "version.cmake"
    if version_cmake.is_file():
        try:
            texto = version_cmake.read_text(encoding="utf-8", errors="ignore")
            maj = re.search(r"set\(\s*IDF_VERSION_MAJOR\s+(\d+)", texto)
            min_v = re.search(r"set\(\s*IDF_VERSION_MINOR\s+(\d+)", texto)
            pat = re.search(r"set\(\s*IDF_VERSION_PATCH\s+(\d+)", texto)
            if maj and min_v:
                mm = f"{maj.group(1)}.{min_v.group(1)}"
                full = f"{mm}.{pat.group(1)}" if pat else mm
                return mm, full
        except OSError:
            pass
    for part in idf_path.parts:
        m = re.match(r"^v?(\d+)\.(\d+)(?:\.(\d+))?", part)
        if m:
            mm = f"{m.group(1)}.{m.group(2)}"
            full = f"{mm}.{m.group(3)}" if m.group(3) else mm
            return mm, full
    return "", ""


def _construir_entorno_eim_rapido(
    idf_path: Path, vars_base: dict[str, str]
) -> tuple[str, dict[str, str]] | None:
    """Construye el entorno ESP-IDF directamente sin invocar export.bat cuando es posible."""
    tools_dir, py_exe = _resolver_tools_y_python(idf_path)
    if tools_dir is None or py_exe is None or not py_exe.is_file():
        return None

    entorno = dict(vars_base)
    entorno["IDF_PATH"] = str(idf_path)
    entorno["IDF_TOOLS_PATH"] = str(tools_dir)
    entorno["IDF_PYTHON_ENV_PATH"] = str(py_exe.parent.parent)
    entorno.setdefault("IDF_CCACHE_ENABLE", "1")
    entorno.setdefault("IDF_COMPONENT_LOCAL_STORAGE_URL", f"file://{tools_dir}")
    ver_mm, ver_full = _leer_version_idf_cmake(idf_path)
    if ver_mm:
        entorno.setdefault("ESP_IDF_VERSION", ver_mm)
    if ver_full:
        entorno.setdefault("IDF_VERSION", ver_full)
    entorno["PYTHONUTF8"] = "1"
    entorno["PYTHONIOENCODING"] = "utf-8"

    rom_dir = tools_dir / "esp-rom-elfs"
    if rom_dir.is_dir():
        roms = sorted((p for p in rom_dir.iterdir() if p.is_dir()), reverse=True)
        if roms:
            entorno.setdefault("ESP_ROM_ELF_DIR", f"{roms[0]}{os.sep}")

    openocd_dir = tools_dir / "openocd-esp32"
    if openocd_dir.is_dir():
        scripts = sorted(
            openocd_dir.glob("*/openocd-esp32/share/openocd/scripts"), reverse=True
        )
        if scripts:
            entorno.setdefault("OPENOCD_SCRIPTS", str(scripts[0]))

    clang_libs = tools_dir / "esp-clang-libs"
    if clang_libs.is_dir():
        libs = sorted(clang_libs.glob("*/esp-clang/lib"), reverse=True)
        if libs:
            entorno.setdefault("ESP_CLANG_LIBS_PATH", str(libs[0]))

    prefijos_path: list[str] = [str(py_exe.parent)]
    for p in _subdirectorios_herramientas(tools_dir):
        prefijos_path.append(str(p))

    for comp_tool in (
        idf_path / "components" / "espcoredump",
        idf_path / "components" / "partition_table",
        idf_path / "components" / "app_update",
        idf_path / "tools",
    ):
        if comp_tool.is_dir():
            prefijos_path.append(str(comp_tool))

    path_nuevo = os.pathsep.join(prefijos_path + [entorno.get("PATH", "")])
    entorno["PATH"] = path_nuevo

    if not shutil.which("ninja", path=path_nuevo):
        return None
    if not shutil.which("cmake", path=path_nuevo):
        return None
    if not (
        shutil.which("xtensa-esp-elf-gcc", path=path_nuevo)
        or shutil.which("riscv32-esp-elf-gcc", path=path_nuevo)
    ):
        return None

    return str(py_exe), entorno


def localizar_idf():
    """Localiza la instalacion de Espressif ESP-IDF (incluyendo instalaciones EIM en C:/ y E:/)."""
    for candidato in _raices_busqueda_espressif():
        if os.name == "nt":
            if (candidato / "export.bat").is_file() or (
                candidato / "tools" / "idf.py"
            ).is_file():
                return candidato.resolve()
        else:
            if (candidato / "export.sh").is_file() or (
                candidato / "tools" / "idf.py"
            ).is_file():
                return candidato.resolve()

    return None


def _variables_eim_para_idf(idf_path: Path) -> dict[str, str]:
    """Detecta estructura de Espressif Installation Manager (EIM) junto a esp-idf."""
    extras: dict[str, str] = {"IDF_PATH": str(idf_path), "IDF_CCACHE_ENABLE": "1"}
    tools_dir, py_exe = _resolver_tools_y_python(idf_path)
    contenedor_version = tools_dir.parent if tools_dir else idf_path.parent
    carpeta_tools = tools_dir or (contenedor_version / "tools")

    if carpeta_tools.is_dir():
        if not os.environ.get("IDF_TOOLS_PATH"):
            extras["IDF_TOOLS_PATH"] = str(carpeta_tools)

        if not os.environ.get("IDF_PYTHON_ENV_PATH") and py_exe is not None:
            extras["IDF_PYTHON_ENV_PATH"] = str(py_exe.parent.parent)

        constraints_en_raiz = list(
            carpeta_tools.glob("espidf.constraints.*.txt")
        ) + list(contenedor_version.glob("espidf.constraints.*.txt"))
        if not constraints_en_raiz and not os.environ.get(
            "IDF_PYTHON_CHECK_CONSTRAINTS"
        ):
            extras["IDF_PYTHON_CHECK_CONSTRAINTS"] = "no"

    return extras


def _preparar_entorno_idf_sin_cache():
    """Resuelve python_exe, idf.py y diccionario de entorno sin leer cache."""
    idf_path = localizar_idf()

    if idf_path is None:
        idf_en_path = shutil.which("idf.py")
        python_activo = shutil.which("python")
        if idf_en_path and python_activo:
            entorno_activo = os.environ.copy()
            entorno_activo["PYTHONUTF8"] = "1"
            entorno_activo["PYTHONIOENCODING"] = "utf-8"
            entorno_activo.setdefault("IDF_CCACHE_ENABLE", "1")
            return python_activo, Path(idf_en_path), entorno_activo, None

        return (
            None,
            None,
            None,
            (
                "No se encontro Espressif ESP-IDF. Verifica la instalacion "
                "o configura la variable de entorno IDF_PATH."
            ),
        )

    idf_script = idf_path / "tools" / "idf.py"

    if not idf_script.is_file():
        return None, None, None, (f"No se encontro el archivo de ESP-IDF: {idf_script}")

    vars_base = os.environ.copy()
    vars_base.update(_variables_eim_para_idf(idf_path))
    vars_base["PYTHONUTF8"] = "1"
    vars_base["PYTHONIOENCODING"] = "utf-8"

    rapido = _construir_entorno_eim_rapido(idf_path, vars_base)
    if rapido is not None:
        py_rapido, entorno_rapido = rapido
        return py_rapido, idf_script, entorno_rapido, None

    # En sistemas Linux/macOS (incluyendo CI), activar export.sh o entorno directo
    if os.name != "nt":
        export_sh = idf_path / "export.sh"
        entorno = vars_base.copy()
        if export_sh.is_file():
            proc_posix = subprocess.run(
                ["bash", "-c", f'source "{export_sh}" >/dev/null 2>&1 && env'],
                env=entorno,
                capture_output=True,
                text=True,
                timeout=120,
                check=False,
            )
            if proc_posix.returncode == 0:
                for linea in proc_posix.stdout.splitlines():
                    if "=" in linea:
                        k, v = linea.split("=", 1)
                        entorno[k] = v
        python_exe = shutil.which("python3", path=entorno.get("PATH")) or shutil.which(
            "python", path=entorno.get("PATH")
        )
        if not python_exe:
            return None, None, None, "No se encontro interprete Python para ESP-IDF."
        return python_exe, idf_script, entorno, None

    export_bat = idf_path / "export.bat"
    if not export_bat.is_file():
        python_exe = shutil.which("python", path=vars_base.get("PATH"))
        if python_exe:
            return python_exe, idf_script, vars_base, None
        return None, None, None, f"No se encontro export.bat en {idf_path}"

    # Configurar UTF-8, activar ESP-IDF (con soporte EIM) y recuperar sus variables.
    comando_entorno = f"chcp 65001 >nul && " f'call "{export_bat}" >nul && ' f"set"

    proceso_entorno = subprocess.run(
        comando_entorno,
        shell=True,
        env=vars_base,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=120,
        creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
        check=False,
    )

    if proceso_entorno.returncode != 0:
        detalle = (
            proceso_entorno.stderr.strip()
            or proceso_entorno.stdout.strip()
            or "No se pudo activar el entorno ESP-IDF."
        )

        return None, None, None, detalle

    # Recuperar las variables del proceso cmd.exe.
    entorno = os.environ.copy()

    for linea in proceso_entorno.stdout.splitlines():
        if "=" in linea and not linea.startswith("="):
            clave, valor = linea.split("=", 1)

            if clave.lower() == "path":
                entorno["PATH"] = valor
            else:
                entorno[clave] = valor

    entorno["PYTHONUTF8"] = "1"
    entorno["PYTHONIOENCODING"] = "utf-8"
    entorno.setdefault("IDF_CCACHE_ENABLE", "1")

    python_exe = shutil.which(
        "python",
        path=entorno.get("PATH"),
    )

    if not python_exe:
        return (
            None,
            None,
            None,
            ("ESP-IDF se activo, pero no se encontro su Python virtual."),
        )

    return python_exe, idf_script, entorno, None


def preparar_entorno_idf():
    """Prepara y cachea las variables del entorno Espressif ESP-IDF (estandar y EIM)."""
    clave = (
        os.environ.get("IDF_PATH", ""),
        os.environ.get("ESP_IDF_PATH", ""),
        os.environ.get("ESPRESSIF_PATH", ""),
    )
    ahora = time.monotonic()
    with _CACHE_ENTORNO_LOCK:
        cacheado = _CACHE_ENTORNO.get(clave)
        if cacheado is not None and (ahora - cacheado[0]) < _TTL_CACHE_ENTORNO_S:
            py, script, env, err = cacheado[1]
            return py, script, (dict(env) if env is not None else None), err

    resultado = _preparar_entorno_idf_sin_cache()
    if resultado[0] is not None and resultado[3] is None:
        with _CACHE_ENTORNO_LOCK:
            _CACHE_ENTORNO[clave] = (time.monotonic(), resultado)
    py, script, env, err = resultado
    return py, script, (dict(env) if env is not None else None), err


def crear_resultado(
    success=False,
    returncode=None,
    stdout="",
    stderr="",
    command=None,
    proyecto=None,
    build=None,
    bin_files=None,
    error=None,
    target=None,
):
    """Devuelve un resultado con una estructura consistente."""
    resultado = {
        "success": success,
        "returncode": returncode,
        "stdout": stdout,
        "stderr": stderr,
        "command": command or [],
        "framework": "ESP-IDF",
        "project_path": str(proyecto) if proyecto else None,
        "build_path": str(build) if build else None,
        "artifacts_dir": str(build) if build else None,
        "bin_files": bin_files or [],
        "target": target,
    }

    if error:
        resultado["error"] = error

    return resultado


def compilar_proyecto(ruta_proyecto, timeout=1800, target=None):
    """Prepara ESP-IDF, compila el proyecto y devuelve un JSON normalizado."""
    proyecto = Path(ruta_proyecto).expanduser().resolve()
    build = proyecto / "build"

    if not proyecto.is_dir():
        return crear_resultado(
            error=f"No existe la carpeta del proyecto: {proyecto}",
            proyecto=proyecto,
            build=build,
            target=target,
        )

    if not (proyecto / "CMakeLists.txt").is_file():
        return crear_resultado(
            error="Falta CMakeLists.txt en la raiz del proyecto.",
            proyecto=proyecto,
            build=build,
            target=target,
        )

    if timeout <= 0:
        return crear_resultado(
            error="El tiempo maximo debe ser mayor que cero.",
            proyecto=proyecto,
            build=build,
            target=target,
        )

    comandos = []

    try:
        # Preparar automaticamente el entorno ESP-IDF.
        python_exe, idf_script, entorno, error_entorno = preparar_entorno_idf()

        if error_entorno:
            return crear_resultado(
                proyecto=proyecto,
                build=build,
                target=target,
                error=error_entorno,
            )

        # Configurar el objetivo si fue especificado.
        if target:
            comando_target = [
                python_exe,
                str(idf_script),
                "set-target",
                target,
            ]

            comandos.append(comando_target)

            run_kw = {}
            if os.name == "nt":
                run_kw["creationflags"] = getattr(subprocess, "CREATE_NO_WINDOW", 0)
            configuracion = subprocess.run(
                comando_target,
                cwd=str(proyecto),
                env=entorno,
                stdin=subprocess.DEVNULL,
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=timeout,
                check=False,
                **run_kw,
            )

            if configuracion.returncode != 0:
                detalle = (
                    configuracion.stderr.strip()
                    or configuracion.stdout.strip()
                    or "ESP-IDF no proporciono detalles adicionales."
                )

                return crear_resultado(
                    returncode=configuracion.returncode,
                    stdout=configuracion.stdout,
                    stderr=configuracion.stderr,
                    command=comandos,
                    proyecto=proyecto,
                    build=build,
                    target=target,
                    error=(
                        "No se pudo configurar el objetivo ESP-IDF. "
                        f"Detalle: {detalle}"
                    ),
                )

        # Ejecutar la compilacion.
        comando_build = [
            python_exe,
            str(idf_script),
            "build",
        ]

        comandos.append(comando_build)

        run_kw = {}
        if os.name == "nt":
            run_kw["creationflags"] = getattr(subprocess, "CREATE_NO_WINDOW", 0)
        proceso = subprocess.run(
            comando_build,
            cwd=str(proyecto),
            env=entorno,
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=timeout,
            check=False,
            **run_kw,
        )

        compilacion_ok = proceso.returncode == 0

        # Detectar los archivos BIN generados.
        bin_files = []

        if compilacion_ok and build.is_dir():
            bin_files = sorted(
                str(archivo.resolve())
                for archivo in build.rglob("*.bin")
                if archivo.is_file() and "CMakeFiles" not in archivo.parts
            )

        detalle_error = None

        if not compilacion_ok:
            detalle_error = (
                proceso.stderr.strip()
                or proceso.stdout.strip()
                or "La compilacion fallo sin proporcionar detalles."
            )

        return crear_resultado(
            success=compilacion_ok,
            returncode=proceso.returncode,
            stdout=proceso.stdout,
            stderr=proceso.stderr,
            command=comandos,
            proyecto=proyecto,
            build=build,
            bin_files=bin_files,
            target=target,
            error=detalle_error,
        )

    except subprocess.TimeoutExpired:
        return crear_resultado(
            command=comandos,
            proyecto=proyecto,
            build=build,
            target=target,
            error=f"Tiempo maximo excedido ({timeout} segundos).",
        )

    except OSError as exc:
        return crear_resultado(
            command=comandos,
            proyecto=proyecto,
            build=build,
            target=target,
            error=f"No se pudo ejecutar ESP-IDF: {exc}",
        )


def main():
    """Procesa los argumentos de la linea de comandos."""
    parser = argparse.ArgumentParser(
        description="Backend ESP-IDF para ESP32, sin Arduino CLI."
    )

    parser.add_argument(
        "project",
        help="Ruta de la carpeta raiz de un proyecto ESP-IDF.",
    )

    parser.add_argument(
        "--timeout",
        type=int,
        default=1800,
        help="Tiempo maximo por operacion, en segundos.",
    )

    parser.add_argument(
        "--target",
        help="Objetivo ESP-IDF, por ejemplo esp32 o esp32s3.",
    )

    args = parser.parse_args()

    resultado = compilar_proyecto(
        args.project,
        timeout=args.timeout,
        target=args.target,
    )

    print(json.dumps(resultado, ensure_ascii=False, indent=2))

    return 0 if resultado["success"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
