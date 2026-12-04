# Archivo: modules/compilador/backend/pruebas/unitarias/test_compilador.py
"""Pruebas unitarias y de API para el modulo Compilador ESP-IDF integrado."""

import json
import os
import sys
import time
from types import SimpleNamespace

import pytest
from compilador_backend.modulo import NOMBRE_MODULO, registrar
from compilador_backend.utils.chip_info import (
    chip_to_target,
    diagnosticar_fallo,
    parse_chip_info,
)
from compilador_backend.utils.error_parser import (
    map_severity,
    parse_compiler_output,
    summarize_failure,
    to_editor_filename,
)
from compilador_backend.utils.idf_workspace import (
    acquire_port,
    acquire_project,
    collect_binaries,
    current_target,
    release_port,
    release_project,
    run_process,
    write_project,
)
from fastapi import FastAPI
from fastapi.testclient import TestClient


def _crear_app() -> FastAPI:
    app = FastAPI()
    registrar(app)
    return app


def test_error_parser_gcc_y_linker():
    raw = """
/tmp/ws/Blink/main/main.c:12:3: error: expected ';' before '}' token
/tmp/ws/Blink/main/main.c:12:3: error: expected ';' before '}' token
..\\main\\sensor.h:20:1: warning: unused variable 'x' [-Wunused-variable]
/tmp/ws/Blink/main/app.cpp:3:10: fatal error: missing.h: No such file or directory
/tmp/ws/Blink/main/main.c:5:1: note: declared here
ld: (.text+0x4): undefined reference to `app_main'
ld: (.text+0x8): undefined reference to `mi_funcion'
"""
    errores = parse_compiler_output(raw)
    assert len(errores) == 6
    assert errores[0] == {
        "file": "main.c",
        "line": 12,
        "column": 3,
        "severity": "error",
        "message": "expected ';' before '}' token",
    }
    assert errores[1]["file"] == "sensor.h"
    assert errores[1]["severity"] == "warning"
    assert errores[2]["severity"] == "error"
    assert errores[3]["severity"] == "info"
    assert "app_main()" in errores[4]["message"]
    assert "mi_funcion" in errores[5]["message"]

    assert to_editor_filename("a\\b\\c.c") == "c.c"
    assert map_severity("note") == "info"
    assert map_severity("fatal error") == "error"
    assert (
        summarize_failure(errores)
        == "Compilacion fallida: 4 error(es) y 1 advertencia(s)."
    )
    assert "no se pudo interpretar" in summarize_failure([])


def test_chip_info_v4_v5_y_fallos():
    assert chip_to_target("ESP32-S3 (QFN56) (revision v0.2)") == "esp32s3"
    assert chip_to_target("ESP32-C6 (revision v0.1)") == "esp32c6"
    assert chip_to_target("ESP32-D0WD-V3 (revision v3.1)") == "esp32"
    assert chip_to_target("ESP8266EX") is None

    v5_out = """
Chip type:          ESP32-S3 (QFN56) (revision v0.2)
Features:           WiFi, BLE, Embedded Flash 8MB
Crystal frequency:  40MHz
MAC:                AA:BB:CC:DD:EE:FF
"""
    info = parse_chip_info(v5_out, 0)
    assert info["connected"] is True
    assert info["target"] == "esp32s3"
    assert info["mac"] == "aa:bb:cc:dd:ee:ff"
    assert info["crystal"] == "40MHz"

    no_resp = parse_chip_info(
        "Failed to connect to ESP32: Timed out waiting for packet header", 2
    )
    assert no_resp["connected"] is False
    assert "BOOT" in no_resp["message"]

    assert "no respondio a tiempo" in diagnosticar_fallo("", timed_out=True)
    assert "ocupado" in diagnosticar_fallo("PermissionError: Access is denied")
    assert "No se encontro esptool" in diagnosticar_fallo("No se pudo ejecutar esptool")


def test_workspace_write_y_binarios(tmp_path, monkeypatch):
    monkeypatch.setenv("COMPILADOR_WORKSPACE_DIR", str(tmp_path))
    dir_proj = write_project(
        "blink_test",
        [
            {"name": "main.c", "content": "void app_main(void) {}\n"},
            {"name": "aux.h", "content": "#pragma once\n"},
        ],
    )
    assert (dir_proj / "CMakeLists.txt").is_file()
    assert (dir_proj / "main" / "CMakeLists.txt").is_file()
    assert current_target(dir_proj) is None

    (dir_proj / "sdkconfig").write_text(
        'CONFIG_IDF_TARGET="esp32s3"\n', encoding="utf-8"
    )
    assert current_target(dir_proj) == "esp32s3"

    build_dir = dir_proj / "build"
    (build_dir / "bootloader").mkdir(parents=True)
    (build_dir / "partition_table").mkdir(parents=True)
    (build_dir / "bootloader" / "bootloader.bin").write_bytes(b"\x01\x02")
    (build_dir / "partition_table" / "partition-table.bin").write_bytes(b"\x03\x04")
    (build_dir / "blink_test.bin").write_bytes(b"\x05" * 100)

    bins = collect_binaries(dir_proj, "esp32s3")
    offsets = {b["filename"]: b["flash_offset"] for b in bins}
    assert offsets["bootloader.bin"] == "0x0"
    assert offsets["partition-table.bin"] == "0x8000"
    assert offsets["blink_test.bin"] == "0x10000"


def test_endpoints_compilador_y_diagnosticos(tmp_path, monkeypatch):
    monkeypatch.setenv("COMPILADOR_WORKSPACE_DIR", str(tmp_path))
    monkeypatch.setattr(
        "compilador_backend.routes.run_idf",
        lambda args: {"code": 0, "output": "ESP-IDF v5.3.1\n", "spawn_error": False},
    )

    def fake_compile_idf(args, cwd=None, **kwargs):
        proj = cwd
        if args == ["set-target", "esp32s3"]:
            (proj / "sdkconfig").write_text(
                'CONFIG_IDF_TARGET="esp32s3"\n', encoding="utf-8"
            )
            return {"code": 0, "output": "Set target ok\n", "spawn_error": False}
        if args == ["build"]:
            main_c = (proj / "main" / "main.c").read_text(encoding="utf-8")
            if "ERROR_TRIGGER" in main_c:
                return {
                    "code": 1,
                    "output": "/ws/p/main/main.c:4:2: error: unknown type name 'ERROR_TRIGGER'\n",
                    "spawn_error": False,
                }
            bdir = proj / "build"
            bdir.mkdir(parents=True, exist_ok=True)
            (bdir / "mi_sketch.bin").write_bytes(b"\xaa" * 2048)
            return {
                "code": 0,
                "output": "Project build complete.\n",
                "spawn_error": False,
            }
        return {"code": 0, "output": "", "spawn_error": False}

    monkeypatch.setattr(
        "compilador_backend.controllers.compile_controller.run_idf", fake_compile_idf
    )

    client = TestClient(_crear_app())
    assert NOMBRE_MODULO == "compilador"

    health = client.get("/api/v1/compilador/health")
    assert health.status_code == 200
    assert health.json()["idf"] == "ESP-IDF v5.3.1"

    boards = client.get("/api/v1/compilador/boards")
    assert boards.status_code == 200
    assert any(b["id"] == "esp32s3" for b in boards.json()["boards"])

    bad_req = client.post(
        "/api/v1/compilador/compile",
        json={
            "projectName": "bad name!",
            "target": "esp32",
            "code": "void app_main(void){}",
        },
    )
    assert bad_req.status_code == 400

    fail_resp = client.post(
        "/api/v1/compilador/compile",
        json={
            "projectName": "mi_sketch",
            "target": "esp32s3",
            "code": "ERROR_TRIGGER\n",
        },
    )
    assert fail_resp.status_code == 200
    fail_json = fail_resp.json()
    assert fail_json["success"] is False
    assert fail_json["diagnostics"][0]["line"] == 4
    assert fail_json["diagnostics"][0]["file"] == "main.c"

    ok_resp = client.post(
        "/api/v1/compilador/compile",
        json={
            "projectName": "mi_sketch",
            "target": "esp32s3",
            "files": [{"name": "main.c", "content": "void app_main(void) {}\n"}],
        },
    )
    assert ok_resp.status_code == 200
    ok_json = ok_resp.json()
    assert ok_json["success"] is True
    assert ok_json["binaryPath"].endswith("mi_sketch.bin")

    projs = client.get("/api/v1/compilador/projects")
    assert projs.status_code == 200
    assert len(projs.json()["projects"]) == 1
    assert projs.json()["projects"][0]["name"] == "mi_sketch"


def test_endpoints_puertos_componentes_y_flasheo(tmp_path, monkeypatch):
    monkeypatch.setenv("COMPILADOR_WORKSPACE_DIR", str(tmp_path))
    monkeypatch.setattr(
        "compilador_backend.controllers.flash_controller.list_ports.comports",
        lambda: [
            SimpleNamespace(
                device="COM4",
                manufacturer="Espressif",
                serial_number="1234",
                vid=0x303A,
                pid=0x1001,
                description="USB JTAG/serial debug unit",
            )
        ],
    )
    monkeypatch.setattr(
        "compilador_backend.controllers.flash_controller.run_esptool",
        lambda args, timeout_s=20.0: {
            "code": 0,
            "output": "Chip is ESP32-S3 (revision v0.2)\nCrystal is 40MHz\nMAC: 11:22:33:44:55:66\n",
            "timed_out": False,
        },
    )

    client = TestClient(_crear_app())
    ports = client.get("/api/v1/compilador/ports")
    assert ports.status_code == 200
    assert ports.json()["ports"][0]["path"] == "COM4"

    chk = client.get("/api/v1/compilador/ports/check?port=COM4")
    assert chk.status_code == 200
    assert chk.json()["connected"] is True
    assert chk.json()["target"] == "esp32s3"

    # Preparar proyecto compilado para pruebas de flasheo HTTP + WS + componentes
    proj = write_project(
        "flash_proj", [{"name": "main.c", "content": "void app_main(void) {}"}]
    )
    bdir = proj / "build"
    bdir.mkdir(parents=True, exist_ok=True)
    (bdir / "flasher_args.json").write_text(
        json.dumps({"flash_files": {"0x0": "b.bin", "0x10000": "a.bin"}}),
        encoding="utf-8",
    )

    def fake_flash_idf(args, cwd=None, on_line=None, **kwargs):
        if on_line:
            on_line("Connecting...")
            on_line("Writing at 0x00010000... (50 %)")
            on_line("Wrote 1024 bytes")
            on_line("Hash of data verified.")
        return {
            "code": 0,
            "output": "Leaving...\nHard resetting via RTS pin...",
            "spawn_error": False,
        }

    monkeypatch.setattr(
        "compilador_backend.controllers.flash_controller.run_idf", fake_flash_idf
    )

    start = client.post(
        "/api/v1/compilador/flash",
        json={"port": "COM4", "projectName": "flash_proj", "baudrate": 460800},
    )
    assert start.status_code == 202
    job_id = start.json()["job_id"]

    estado = None
    for _ in range(25):
        r = client.get(f"/api/v1/compilador/flash/{job_id}")
        assert r.status_code == 200
        estado = r.json()
        if estado["done"]:
            break
        time.sleep(0.05)

    assert estado is not None
    assert estado["done"] is True
    assert estado["success"] is True
    assert estado["progress"] == 100

    # WebSocket /ws/flash
    with client.websocket_connect("/api/v1/compilador/ws/flash") as ws:
        hello = json.loads(ws.receive_text())
        assert hello["stage"] == "CONNECTED"
        ws.send_text(
            json.dumps(
                {
                    "action": "START_FLASH",
                    "payload": {"port": "COM4", "projectName": "flash_proj"},
                }
            )
        )
        ultimo = None
        for _ in range(10):
            evt = json.loads(ws.receive_text())
            ultimo = evt
            if evt["stage"] in {"DONE", "FAILED"}:
                break
        assert ultimo is not None
        assert ultimo["stage"] == "DONE"
        assert ultimo["progress"] == 100

    # Componentes add-dependency
    monkeypatch.setattr(
        "compilador_backend.controllers.components_controller.run_idf",
        lambda args, cwd=None: {"code": 0, "output": "Added dependency\n"},
    )
    add_res = client.post(
        "/api/v1/compilador/components/add",
        json={"projectName": "flash_proj", "component": "espressif/led_strip^2.5.0"},
    )
    assert add_res.status_code == 200
    assert add_res.json()["success"] is True

    bad_comp = client.post(
        "/api/v1/compilador/components/add",
        json={"projectName": "flash_proj", "component": "invalid component!!"},
    )
    assert bad_comp.status_code == 400
    assert os.environ.get("COMPILADOR_WORKSPACE_DIR") == str(tmp_path)


def test_concurrencia_locks_compilacion_puerto_y_liberacion_en_error(
    tmp_path, monkeypatch
):
    monkeypatch.setenv("COMPILADOR_WORKSPACE_DIR", str(tmp_path))
    client = TestClient(_crear_app())

    # 1. Bloqueo exclusivo de proyecto en /compile (409) y liberacion tras fallo
    assert acquire_project("busy_proj") is True
    try:
        r_busy = client.post(
            "/api/v1/compilador/compile",
            json={
                "projectName": "busy_proj",
                "target": "esp32s3",
                "code": "void app_main(void){}",
            },
        )
        assert r_busy.status_code == 409
    finally:
        release_project("busy_proj")

    def boom_idf(*args, **kwargs):
        raise RuntimeError("Fallo simulado de subproceso")

    monkeypatch.setattr(
        "compilador_backend.controllers.compile_controller.run_idf", boom_idf
    )
    with pytest.raises(RuntimeError):
        client.post(
            "/api/v1/compilador/compile",
            json={
                "projectName": "err_proj",
                "target": "esp32s3",
                "code": "void app_main(void){}",
            },
        )
    # Lock debe quedar libre despues de la excepcion
    assert acquire_project("err_proj") is True
    release_project("err_proj")

    # 2. Bloqueo exclusivo de puerto en /ports/check (409)
    assert acquire_port("COM9") is True
    try:
        r_port_busy = client.get("/api/v1/compilador/ports/check?port=COM9")
        assert r_port_busy.status_code == 409
    finally:
        release_port("COM9")

    # 3. Flasheo de proyecto no compilado falla limpiamente y libera locks
    r_uncompiled = client.post(
        "/api/v1/compilador/flash",
        json={"port": "COM9", "projectName": "no_existe_proj", "baudrate": 460800},
    )
    assert r_uncompiled.status_code == 202
    job_fail = r_uncompiled.json()["job_id"]
    estado_fail = None
    for _ in range(25):
        resp = client.get(f"/api/v1/compilador/flash/{job_fail}")
        estado_fail = resp.json()
        if estado_fail["done"]:
            break
        time.sleep(0.03)
    assert estado_fail is not None and estado_fail["done"] is True
    assert estado_fail["success"] is False
    assert acquire_project("no_existe_proj") is True
    release_project("no_existe_proj")

    # 4. Acotamiento del buffer de eventos HTTP flash (_MAX_JOB_EVENTS = 200)
    proj = write_project(
        "burst_proj", [{"name": "main.c", "content": "void app_main(void) {}"}]
    )
    bdir = proj / "build"
    bdir.mkdir(parents=True, exist_ok=True)
    (bdir / "flasher_args.json").write_text(
        json.dumps({"flash_files": {"0x0": "b.bin"}}),
        encoding="utf-8",
    )

    def burst_flash_idf(args, cwd=None, on_line=None, **kwargs):
        if on_line:
            for i in range(260):
                on_line(f"Writing at 0x00010000... ({i % 100} %)")
        return {"code": 0, "output": "OK", "spawn_error": False}

    monkeypatch.setattr(
        "compilador_backend.controllers.flash_controller.run_idf", burst_flash_idf
    )
    r_burst = client.post(
        "/api/v1/compilador/flash",
        json={"port": "COM9", "projectName": "burst_proj", "baudrate": 460800},
    )
    assert r_burst.status_code == 202
    job_burst = r_burst.json()["job_id"]
    estado_burst = None
    for _ in range(30):
        resp = client.get(f"/api/v1/compilador/flash/{job_burst}")
        estado_burst = resp.json()
        if estado_burst["done"]:
            break
        time.sleep(0.03)
    assert estado_burst is not None and estado_burst["done"] is True
    assert estado_burst["success"] is True
    assert len(estado_burst["events"]) <= 200


def test_run_process_timeout_corta_ejecucion():
    inicio = time.monotonic()
    res = run_process(
        [sys.executable, "-c", "import time; time.sleep(5)"],
        timeout_s=0.25,
        nombre="sleep_test",
    )
    duracion = time.monotonic() - inicio
    assert res["timed_out"] is True
    assert res["code"] != 0
    assert duracion < 4.0


def test_program_output_en_compilacion_y_sintaxis(tmp_path, monkeypatch):
    monkeypatch.setenv("COMPILADOR_WORKSPACE_DIR", str(tmp_path))
    monkeypatch.setattr(
        "compilador_backend.controllers.compile_controller.run_idf",
        lambda args, cwd=None, **kwargs: {
            "code": 1,
            "output": "",
            "spawn_error": True,
        },
    )

    client = TestClient(_crear_app())

    codigo_ok = """
#include <stdio.h>
#define META 3
void app_main(void) {
  int val = 10 + 5;
  printf("Hola ESP32 val=%d\\n", val);
  for (int i = 0; i < META; i++) {
    printf("Paso %d\\n", i);
  }
  ESP_LOGI("APP", "Listo=%s", "OK");
}
"""
    r_ok = client.post(
        "/api/v1/compilador/compile",
        json={"projectName": "out_ok", "target": "esp32s3", "code": codigo_ok},
    )
    assert r_ok.status_code == 200
    d_ok = r_ok.json()
    assert d_ok["success"] is True
    assert d_ok["simulated_build"] is True
    assert d_ok["program_output"] == [
        "Hola ESP32 val=15",
        "Paso 0",
        "Paso 1",
        "Paso 2",
        "I (APP): Listo=OK",
    ]

    codigo_err = """
void app_main(void) {
  printf("Falta punto y coma\\n")
}
"""
    r_err = client.post(
        "/api/v1/compilador/compile",
        json={"projectName": "out_err", "target": "esp32s3", "code": codigo_err},
    )
    assert r_err.status_code == 200
    d_err = r_err.json()
    assert d_err["success"] is False
    assert d_err["program_output"] == []
    assert any(d["line"] == 3 for d in d_err["diagnostics"])


def test_write_project_cmake_minimal_build_order(tmp_path, monkeypatch):
    monkeypatch.setenv("COMPILADOR_WORKSPACE_DIR", str(tmp_path))
    monkeypatch.setattr(
        "compilador_backend.utils.idf_workspace._resolver_priv_requires_ligeros",
        lambda files: (True, ["freertos", "driver", "spi_flash"]),
    )

    dir_proj = write_project(
        "minimal_order_test",
        [{"name": "main.c", "content": "void app_main(void) {}\n"}],
    )
    cmake_root = (dir_proj / "CMakeLists.txt").read_text(encoding="utf-8")
    cmake_main = (dir_proj / "main" / "CMakeLists.txt").read_text(encoding="utf-8")

    pos_include = cmake_root.index("include($ENV{IDF_PATH}/tools/cmake/project.cmake)")
    pos_minimal = cmake_root.index("idf_build_set_property(MINIMAL_BUILD ON)")
    pos_project = cmake_root.index("project(minimal_order_test)")
    assert pos_include < pos_minimal < pos_project
    assert "PRIV_REQUIRES freertos driver spi_flash" in cmake_main


def test_cancel_previous_compile_and_cancel_endpoint(tmp_path, monkeypatch):
    from compilador_backend.utils import idf_workspace

    monkeypatch.setenv("COMPILADOR_WORKSPACE_DIR", str(tmp_path))
    client = TestClient(_crear_app())

    # Simular proyecto bloqueado mientras otro request entra con cancelPrevious=False vs True
    assert idf_workspace.acquire_project("cancel_proj")
    idf_workspace.mark_compile_started("cancel_proj")
    try:
        resp_409 = client.post(
            "/api/v1/compilador/compile",
            json={
                "projectName": "cancel_proj",
                "target": "esp32s3",
                "code": "void app_main(void) {}\n",
                "cancelPrevious": False,
            },
        )
        assert resp_409.status_code == 409

        resp_cancel = client.post(
            "/api/v1/compilador/compile/cancel",
            json={"projectName": "cancel_proj"},
        )
        assert resp_cancel.status_code == 200
        assert resp_cancel.json()["success"] is True
        assert idf_workspace.is_project_compiling("cancel_proj") is False
    finally:
        idf_workspace.clear_compile_state("cancel_proj")
        idf_workspace.release_project("cancel_proj")
