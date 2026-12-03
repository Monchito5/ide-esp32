# Archivo: modules/compilador/backend/conftest.py
"""Configuracion de pytest para el modulo Compilador (PEP 420 sin __init__.py)."""

import sys
from pathlib import Path

MONOREPO_ROOT = Path(__file__).resolve().parents[3]
BACKEND_DIR = Path(__file__).resolve().parent
CORE_BACKEND = MONOREPO_ROOT / "core" / "backend"
SKETCH_BACKEND = MONOREPO_ROOT / "modules" / "sketch" / "backend"
MENULOG_BACKEND = MONOREPO_ROOT / "modules" / "menu-log" / "backend"

for ruta in (MONOREPO_ROOT, CORE_BACKEND, SKETCH_BACKEND, MENULOG_BACKEND, BACKEND_DIR):
    if str(ruta) not in sys.path:
        sys.path.insert(0, str(ruta))
