# Manual de Instalación y Despliegue — IDE ESP32 (v1.0.0)

Elige tu ruta de instalación según cómo quieras usar el IDE:

| Opción | Cuándo usarla | Acceso a placa física (COM/USB) | Requisitos |
| :--- | :--- | :--- | :--- |
| **A. Ejecutable Windows (`IDE-ESP32.exe`)** | Uso directo en Windows con soporte completo de puertos USB y `COMx`. | Nativo directo (`COM3`, etc.) | Windows 10/11 x64 + Python 3.11+ + ESP-IDF v6.x (EIM) |
| **B. Contenedor Docker Portable** | Despliegue rápido sin instalar Flutter ni librerías Python en el sistema anfitrión. | Sí en Linux (`/dev/ttyUSB0`); en Windows requiere USBIPD-WSL | Docker Desktop o Docker Engine + Compose |
| **C. Instalación desde Código Fuente** | Desarrollo del monorepo, depuración y ejecución de pruebas. | Nativo directo | Python 3.11+, Flutter 3.x, ESP-IDF (opcional si solo usas Simulación) |

---

## Opción A — Ejecutable Windows (`IDE-ESP32.exe`)

Paquete autocontenido generado en `dist/IDE-ESP32-v1.0.0-win-x64/`.

### 1. Instalación rápida (usuario final)
1. Descomprime `IDE-ESP32-v1.0.0-win-x64.zip` en una carpeta sin espacios especiales (por ejemplo `C:\IDE-ESP32\`).
2. **Solo la primera vez**: ejecuta `Instalar-Dependencias-Backend.bat` para crear `backend\venv` e instalar FastAPI, Uvicorn y PySerial.
3. Abre **`IDE-ESP32.exe`**. El lanzador inicia automáticamente el servidor local en `http://127.0.0.1:8765`, abre la interfaz nativa (`app\ide_app.exe`) y detiene el servidor al cerrar la ventana.

### 2. Cómo generar el paquete desde el repositorio
Ejecuta desde PowerShell en la raíz del proyecto:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\empaquetar_release.ps1
```

Genera:
- Carpeta portable: `dist\IDE-ESP32-v1.0.0-win-x64\` (con `IDE-ESP32.exe`, `app\`, `backend\`, `sql\`, `shared\`).
- Archivo distribuible: `dist\IDE-ESP32-v1.0.0-win-x64.zip`.

---

## Opción B — Docker Portable (`docker compose`)

Sirve la interfaz web de Flutter Web (compilada en Release) junto con el backend FastAPI en el puerto `8765` con persistencia SQLite en volumen Docker (`ide_datos`).

### 1. Arrancar en un comando
```bash
docker compose up -d --build
```

Abre en tu navegador: `http://127.0.0.1:8765`

### 2. Verificar estado y detener
```bash
docker compose ps
docker compose logs -f ide-esp32
docker compose down
```

### 3. Conectar placa física dentro de Docker
- **Linux**: descomenta la sección `devices:` en `docker-compose.yml` (`- "/dev/ttyUSB0:/dev/ttyUSB0"` o `/dev/ttyACM0`) y vuelve a ejecutar `docker compose up -d`.
- **Windows**: Docker Desktop corre sobre WSL2 y no expone `COMx` directamente sin puente USBIPD. Si necesitas compilación ESP-IDF nativa y flasheo directo por `COM3`, usa la **Opción A** o la **Opción C**.

---

## Opción C — Instalación desde Código Fuente (Desarrollo)

### 1. Requisitos previos en Windows
1. **Python 3.11 – 3.14** (`python --version`).
2. **Flutter SDK** estable (`flutter doctor`).
3. **ESP-IDF Tools / EIM** (recomendado: `v6.1.1` en ruta rápida SSD `C:\esp\v6.1.1\esp-idf` + `C:\Espressif\tools`).
   - El IDE detecta automáticamente `C:\Espressif\tools\eim_idf.json` (y `$IDF_PATH`), prioriza el entorno completo con caché `ccache` y mantiene en memoria las variables durante 10 minutos para evitar retrasos de `export.bat`.
4. **Drivers USB-UART según tu placa**:
   - **CH343 / CH340 / CH9102** (VID `0x1A86`, PID `0x55D3` / `0x7523`, común en ESP32-S3 DevKitC con puerto UART doble): driver WCH CH343SER.
   - **CP2102 / CP2104** (VID `0x10C4`): driver Silicon Labs CP210x.
   - **ESP32-S3 USB JTAG nativo** (VID `0x303A`, PID `0x1001`): driver WinUSB/CDC integrado en Windows 10/11.

### 2. Entorno Python (monorepo PEP 420)
```powershell
python -m venv venv
.\venv\Scripts\Activate.ps1
pip install -r requirements-dev.txt
pip install --no-deps -e core/backend
Get-ChildItem modules -Directory | ForEach-Object { pip install --no-deps -e (Join-Path $_.FullName "backend") }
```

### 3. Arranque manual
- **Backend FastAPI**:
  ```powershell
  cd core/backend
  ..\..\venv\Scripts\python.exe -m ide_core.main
  ```
- **Frontend Flutter**:
  ```powershell
  cd apps/ide
  flutter pub get
  flutter run -d windows
  ```

---

## Solución de problemas frecuentes

| Síntoma | Causa habitual | Solución |
| :--- | :--- | :--- |
| **`PermissionError(13, 'Acceso denegado')` en `COM3`** | Otra terminal (PuTTY, Arduino Monitor, otro backend) tiene abierto el puerto serie. | Cierra monitores externos. El IDE libera automáticamente su propio Monitor Serie antes de `esptool`/`flash` y lo reconecta al finalizar. |
| **`POST /compile` devolvía `409 Conflict` o `TimeoutException`** | Compilación previa bloqueada o recarga automática durante `build/`. | Mantén `IDE_RELOAD=0` (predeterminado) y usa la cancelación automática (`cancelPrevious: true`) integrada en el IDE. |
| **No entra en modo bootloader al flashear** | Placa sin auto-reset RTS/DTR estable en el puente USB. | Mantén presionado el botón **BOOT**, pulsa y suelta **RST/EN**, y suelta **BOOT** al iniciar `Connecting...`. |
| **`Plotter Serie` en blanco** | Sin placa física o puerto sin líneas clave-valor (`canal:valor`). | Verifica en la placa física `printf("temp:26.5,volt:3.31\n");`. Si no hay placa, activa **Modo Simulación** e inicia la simulación para graficar telemetría en tiempo real. |
