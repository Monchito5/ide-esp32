# Archivo: modules/compilador/backend/compilador_backend/utils/chip_info.py
"""Interpreta la salida de esptool read_mac para verificar conectividad ESP32."""

import re

_VARIANT_RE = re.compile(r"^ESP32-(S2|S3|C2|C3|C5|C6|C61|H2|P4)\b")
_CHIP_RE = re.compile(r"(?:Chip is|Chip type:)\s*(.+)")
_MAC_RE = re.compile(r"MAC:\s*([0-9a-f]{2}(?::[0-9a-f]{2}){5})", re.IGNORECASE)
_FEATURES_RE = re.compile(r"Features:\s*(.+)")
_CRYSTAL_RE = re.compile(r"(?:Crystal is|Crystal frequency:)\s*(\S+)")
_BUSY_RE = re.compile(
    r"could not open port|PermissionError|Access is denied|Acceso denegado|"
    r"port is busy|Resource busy",
    re.IGNORECASE,
)
_NO_RESP_RE = re.compile(
    r"Failed to connect|No serial data received|Wrong boot mode|"
    r"Timed out waiting for packet",
    re.IGNORECASE,
)


def _match_first(output: str, pattern: re.Pattern[str]) -> str | None:
    match = pattern.search(output or "")
    return match.group(1).strip() if match else None


def chip_to_target(chip: str | None) -> str | None:
    """Convierte el nombre de chip esptool al target ESP-IDF correspondiente."""
    if not chip:
        return None
    upper = chip.upper().strip()
    variant = _VARIANT_RE.match(upper)
    if variant:
        return "esp32" + variant.group(1).lower()
    if upper.startswith("ESP32"):
        return "esp32"
    return None


def diagnosticar_fallo(output: str, timed_out: bool = False) -> str:
    """Explica de forma legible por que fallo el handshake con la placa."""
    if timed_out:
        return (
            "La placa no respondio a tiempo. Manten presionado BOOT mientras "
            "se prueba la conexion."
        )
    if _BUSY_RE.search(output or ""):
        return (
            "El puerto esta ocupado o no existe. Cierra cualquier monitor serial "
            "(Monitor Serie, PuTTY, idf.py monitor) y vuelve a intentar."
        )
    if _NO_RESP_RE.search(output or ""):
        return (
            "Se detecta el cable/adaptador USB, pero el ESP32 no responde. "
            "Manten presionado BOOT, presiona EN/RST y vuelve a probar."
        )
    if "No se pudo ejecutar" in (output or ""):
        return "No se encontro esptool. Verifica la instalacion de Espressif ESP-IDF."
    return "No se pudo confirmar la conexion con el ESP32."


def parse_chip_info(output: str, code: int, timed_out: bool = False) -> dict:
    """Devuelve chip, target, MAC y diagnostico a partir de esptool read_mac."""
    chip = _match_first(output, _CHIP_RE)
    mac = _match_first(output, _MAC_RE)
    connected = code == 0 and bool(chip) and bool(mac)

    if not connected:
        return {
            "connected": False,
            "message": diagnosticar_fallo(output, timed_out=timed_out),
        }

    target = chip_to_target(chip)
    return {
        "connected": True,
        "chip": chip,
        "target": target,
        "mac": mac.lower() if mac else None,
        "features": _match_first(output, _FEATURES_RE),
        "crystal": _match_first(output, _CRYSTAL_RE),
        "message": (
            f"ESP32 conectado y respondiendo: {chip}"
            if target
            else f"La placa responde, pero no es un ESP32 compatible ({chip})."
        ),
    }
