# Archivo: modules/compilador/backend/compilador_backend/controllers/compile_controller.py
"""Controlador de compilacion ESP-IDF (idf.py set-target + idf.py build)."""

import time
from pathlib import Path

from compilador_backend.utils.error_parser import (
    parse_compiler_output,
    summarize_failure,
)
from compilador_backend.utils.idf_workspace import (
    FILE_RE,
    NAME_RE,
    SOURCE_RE,
    TARGET_IDS,
    acquire_project,
    cancel_project_build,
    clear_compile_state,
    collect_binaries,
    current_target,
    get_workspace_dir,
    is_project_compiling,
    mark_compile_started,
    project_dir,
    registrar_ejecucion_bd,
    release_project,
    run_idf,
    write_project,
)
from compilador_backend.utils.program_output import validate_and_evaluate_c
from fastapi.responses import JSONResponse


def _publicar_menu_log(mensaje: str, nivel: str = "INFO") -> None:
    try:
        from menu_log_backend.modulo import publish

        publish(mensaje, level=nivel, source="compilador")
    except Exception:
        pass


def leer_archivos(body: dict) -> list[dict] | None:
    """Normaliza la entrada aceptando {files: [...]} o el atajo {code, filename}."""
    raw_files = body.get("files")
    if isinstance(raw_files, list) and len(raw_files) > 0:
        return [item for item in raw_files if isinstance(item, dict)]
    if isinstance(body.get("code"), str):
        filename = str(body.get("filename") or "main.c").strip() or "main.c"
        return [{"name": filename, "content": body["code"]}]
    return None


def compilar_codigo(body: dict) -> JSONResponse:
    """Compila el proyecto indicado con idf.py build y devuelve diagnosticos."""
    target = str(body.get("target") or "esp32").strip().lower()
    project_name = (
        str(body.get("projectName") or "esp32_sketch").strip() or "esp32_sketch"
    )
    files = leer_archivos(body)

    if not NAME_RE.match(project_name):
        return JSONResponse(
            status_code=400,
            content={
                "success": False,
                "message": "Nombre de proyecto invalido (solo letras, numeros, _ y -).",
                "result_summary": "Nombre de proyecto invalido.",
                "errors": [],
                "diagnostics": [],
            },
        )
    if target not in TARGET_IDS:
        return JSONResponse(
            status_code=400,
            content={
                "success": False,
                "message": (
                    f"Target no soportado: {target}. "
                    f"Usa uno de: {', '.join(TARGET_IDS)}"
                ),
                "result_summary": f"Target no soportado: {target}.",
                "errors": [],
                "diagnostics": [],
            },
        )
    if not files or any(
        not FILE_RE.match(str(f.get("name") or ""))
        or not isinstance(f.get("content"), str)
        for f in files
    ):
        return JSONResponse(
            status_code=400,
            content={
                "success": False,
                "message": "Se requieren archivos .c/.cpp/.h/.hpp validos con contenido.",
                "result_summary": "Archivos de entrada invalidos.",
                "errors": [],
                "diagnostics": [],
            },
        )
    if not any(SOURCE_RE.search(str(f.get("name") or "")) for f in files):
        return JSONResponse(
            status_code=400,
            content={
                "success": False,
                "message": "El proyecto necesita al menos un archivo .c o .cpp.",
                "result_summary": "Falta archivo fuente (.c/.cpp).",
                "errors": [],
                "diagnostics": [],
            },
        )

    cancel_previous = bool(body.get("cancelPrevious"))
    if not acquire_project(project_name):
        adquirido = False
        if cancel_previous and is_project_compiling(project_name):
            cancel_project_build(project_name)
            deadline = time.monotonic() + 3.0
            while time.monotonic() < deadline:
                time.sleep(0.05)
                if acquire_project(project_name):
                    adquirido = True
                    break
        if not adquirido:
            return JSONResponse(
                status_code=409,
                content={
                    "success": False,
                    "message": "Este proyecto ya se esta compilando o flasheando.",
                    "result_summary": "Proyecto ocupado.",
                    "errors": [],
                    "diagnostics": [],
                },
            )

    mark_compile_started(project_name)
    try:
        timeout_cfg = float(body.get("timeoutSeconds") or 480.0)
        try:
            proj_dir = write_project(project_name, files)
        except Exception as exc:
            return JSONResponse(
                status_code=500,
                content={
                    "success": False,
                    "message": f"Error al escribir el proyecto en disco: {exc}",
                    "result_summary": "Error de escritura en workspace.",
                    "errors": [],
                    "diagnostics": [],
                },
            )

        log_total = ""
        if current_target(proj_dir) != target:
            st = run_idf(
                ["set-target", target],
                cwd=proj_dir,
                timeout_s=timeout_cfg,
                cancel_project=project_name,
            )
            log_total += st.get("output", "")
            if st.get("code") != 0:
                if st.get("spawn_error") and not body.get("requireIdf"):
                    return _responder_compilacion_local(
                        files=files,
                        project_name=project_name,
                        target=target,
                        proj_dir=proj_dir,
                    )
                msg = (
                    "No se encontro ESP-IDF (idf.py)."
                    if st.get("spawn_error")
                    else (
                        f"Tiempo agotado en idf.py set-target {target}."
                        if st.get("timed_out")
                        else f"Fallo idf.py set-target {target}."
                    )
                )
                registrar_ejecucion_bd(
                    tipo="compile",
                    proyecto=project_name,
                    target=target,
                    exito=False,
                    resumen=msg,
                )
                _publicar_menu_log(msg, "ERROR")
                return JSONResponse(
                    status_code=200,
                    content={
                        "success": False,
                        "message": msg,
                        "result_summary": msg,
                        "errors": [],
                        "diagnostics": [],
                        "program_output": [],
                        "log": log_total,
                        "stdout": log_total,
                        "stderr": msg,
                        "projectPath": str(proj_dir),
                        "binaryPath": None,
                        "binaries": [],
                        "target": target,
                    },
                )

        build = run_idf(
            ["build"],
            cwd=proj_dir,
            timeout_s=timeout_cfg,
            cancel_project=project_name,
        )
        log_total += build.get("output", "")
        parsed = parse_compiler_output(build.get("output", ""))

        if build.get("code") != 0:
            if build.get("spawn_error") and not body.get("requireIdf"):
                return _responder_compilacion_local(
                    files=files,
                    project_name=project_name,
                    target=target,
                    proj_dir=proj_dir,
                )
            msg = (
                "No se encontro ESP-IDF (idf.py)."
                if build.get("spawn_error")
                else (
                    f"Tiempo agotado compilando {project_name}."
                    if build.get("timed_out")
                    else summarize_failure(parsed)
                )
            )
            registrar_ejecucion_bd(
                tipo="compile",
                proyecto=project_name,
                target=target,
                exito=False,
                resumen=msg,
                errores=parsed,
            )
            _publicar_menu_log(f"[{project_name}] {msg}", "ERROR")
            return JSONResponse(
                status_code=200,
                content={
                    "success": False,
                    "message": msg,
                    "result_summary": msg,
                    "errors": parsed,
                    "diagnostics": parsed,
                    "program_output": [],
                    "log": log_total,
                    "stdout": log_total,
                    "stderr": build.get("output", ""),
                    "projectPath": str(proj_dir),
                    "binaryPath": None,
                    "binaries": [],
                    "target": target,
                },
            )

        binaries = collect_binaries(proj_dir, target)
        app_bin = proj_dir / "build" / f"{project_name}.bin"
        if not app_bin.is_file() and binaries:
            app_candidates = [
                Path(b["absolute_path"])
                for b in binaries
                if "bootloader" not in b["filename"].lower()
                and "partition" not in b["filename"].lower()
            ]
            if app_candidates:
                app_bin = app_candidates[0]

        binary_path_str = str(app_bin) if app_bin.is_file() else None
        size_kb = (app_bin.stat().st_size / 1024.0) if app_bin.is_file() else None
        msg = f"Compilado ({size_kb:.1f} KB)." if size_kb is not None else "Compilado."
        eval_res = validate_and_evaluate_c(files)
        registrar_ejecucion_bd(
            tipo="compile",
            proyecto=project_name,
            target=target,
            exito=True,
            resumen=msg,
            errores=parsed,
        )
        _publicar_menu_log(f"[{project_name}] {msg}", "SUCCESS")

        return JSONResponse(
            status_code=200,
            content={
                "success": True,
                "message": msg,
                "result_summary": msg,
                "errors": parsed,
                "diagnostics": parsed,
                "program_output": eval_res["program_output"],
                "log": log_total,
                "stdout": log_total,
                "stderr": "",
                "projectPath": str(proj_dir),
                "binaryPath": binary_path_str,
                "binaries": binaries,
                "target": target,
            },
        )
    finally:
        clear_compile_state(project_name)
        release_project(project_name)


def _responder_compilacion_local(
    *,
    files: list[dict],
    project_name: str,
    target: str,
    proj_dir: Path,
) -> JSONResponse:
    """Valida sintaxis y evalua stdout del programa cuando idf.py no esta disponible."""
    eval_res = validate_and_evaluate_c(files)
    diags = eval_res["diagnostics"]
    hay_error = any(d.get("severity") == "error" for d in diags)
    if hay_error:
        msg = summarize_failure(diags)
        registrar_ejecucion_bd(
            tipo="compile",
            proyecto=project_name,
            target=target,
            exito=False,
            resumen=msg,
            errores=diags,
        )
        _publicar_menu_log(f"[{project_name}] {msg}", "ERROR")
        return JSONResponse(
            status_code=200,
            content={
                "success": False,
                "message": msg,
                "result_summary": msg,
                "errors": diags,
                "diagnostics": diags,
                "program_output": [],
                "simulated_build": True,
                "log": "",
                "stdout": "",
                "stderr": msg,
                "projectPath": str(proj_dir),
                "binaryPath": None,
                "binaries": [],
                "target": target,
            },
        )

    msg = "Compilado."
    registrar_ejecucion_bd(
        tipo="compile",
        proyecto=project_name,
        target=target,
        exito=True,
        resumen=msg,
        errores=diags,
    )
    _publicar_menu_log(f"[{project_name}] {msg}", "SUCCESS")
    return JSONResponse(
        status_code=200,
        content={
            "success": True,
            "message": msg,
            "result_summary": msg,
            "errors": diags,
            "diagnostics": diags,
            "program_output": eval_res["program_output"],
            "simulated_build": True,
            "log": "",
            "stdout": "",
            "stderr": "",
            "projectPath": str(proj_dir),
            "binaryPath": None,
            "binaries": [],
            "target": target,
        },
    )


def listar_proyectos() -> dict:
    """Lista los proyectos almacenados en el workspace del compilador."""
    root = get_workspace_dir()
    proyectos: list[dict] = []
    for entry in sorted(root.iterdir(), key=lambda p: p.name.lower()):
        if not entry.is_dir():
            continue
        dir_path = project_dir(entry.name)
        main_dir = dir_path / "main"
        archivos: list[dict] = []
        if main_dir.is_dir():
            for file_entry in sorted(main_dir.iterdir(), key=lambda p: p.name.lower()):
                if file_entry.is_file() and FILE_RE.match(file_entry.name):
                    try:
                        content = file_entry.read_text(
                            encoding="utf-8", errors="replace"
                        )
                    except OSError:
                        content = ""
                    archivos.append({"name": file_entry.name, "content": content})
        proyectos.append(
            {
                "name": entry.name,
                "path": str(dir_path),
                "target": current_target(dir_path),
                "compiled": (dir_path / "build" / "flasher_args.json").is_file(),
                "files": archivos,
            }
        )
    return {"success": True, "projects": proyectos}
