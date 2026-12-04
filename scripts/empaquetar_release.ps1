param(
    [string]$Version = "1.0.0",
    [switch]$OmitirFlutterBuild
)

$ErrorActionPreference = "Stop"
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$DistDir = Join-Path $RepoRoot "dist"
$PackageName = "IDE-ESP32-v$Version-win-x64"
$StageDir = Join-Path $DistDir $PackageName
$ZipPath = Join-Path $DistDir "$PackageName.zip"
$CscPath = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
$LauncherCs = Join-Path $RepoRoot "scripts\launcher\IdeEsp32Launcher.cs"

Write-Host "== Empaquetando $PackageName =="

if (-not $OmitirFlutterBuild) {
    Write-Host "[1/5] Compilando Flutter Windows Release..."
    Push-Location (Join-Path $RepoRoot "apps\ide")
    try {
        flutter build windows --release
        if ($LASTEXITCODE -ne 0) {
            throw "flutter build windows --release fallo con codigo $LASTEXITCODE"
        }
    } finally {
        Pop-Location
    }
}

$ReleaseRunnerDir = Join-Path $RepoRoot "apps\ide\build\windows\x64\runner\Release"
if (-not (Test-Path (Join-Path $ReleaseRunnerDir "ide_app.exe"))) {
    throw "No se encontro ide_app.exe en $ReleaseRunnerDir"
}

Write-Host "[2/5] Preparando carpeta de distribucion $StageDir..."
if (Test-Path $StageDir) {
    Remove-Item -Path $StageDir -Recurse -Force
}
New-Item -ItemType Directory -Path (Join-Path $StageDir "app") -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $StageDir "backend") -Force | Out-Null

Copy-Item -Path (Join-Path $ReleaseRunnerDir "*") -Destination (Join-Path $StageDir "app") -Recurse -Force

Write-Host "[3/5] Copiando backend FastAPI, SQL y contratos..."
$BackendStage = Join-Path $StageDir "backend"
Copy-Item -Path (Join-Path $RepoRoot "requirements.txt") -Destination (Join-Path $BackendStage "requirements.txt") -Force
$CoreBackendDest = Join-Path $BackendStage "core\backend"
New-Item -ItemType Directory -Path (Split-Path -Parent $CoreBackendDest) -Force | Out-Null
Copy-Item -Path (Join-Path $RepoRoot "core\backend") -Destination $CoreBackendDest -Recurse -Force
Copy-Item -Path (Join-Path $RepoRoot "sql") -Destination (Join-Path $BackendStage "sql") -Recurse -Force
Copy-Item -Path (Join-Path $RepoRoot "shared") -Destination (Join-Path $BackendStage "shared") -Recurse -Force

$ModulesDest = Join-Path $BackendStage "modules"
New-Item -ItemType Directory -Path $ModulesDest -Force | Out-Null
Get-ChildItem -Path (Join-Path $RepoRoot "modules") -Directory | ForEach-Object {
    $modBackendSrc = Join-Path $_.FullName "backend"
    if (Test-Path $modBackendSrc) {
        $modDest = Join-Path $ModulesDest $_.Name
        New-Item -ItemType Directory -Path $modDest -Force | Out-Null
        Copy-Item -Path $modBackendSrc -Destination (Join-Path $modDest "backend") -Recurse -Force
    }
}

# Limpiar caches y pruebas del paquete distribuible
Get-ChildItem -Path $BackendStage -Recurse -Directory -Include "__pycache__", ".pytest_cache", "*.egg-info", "pruebas" |
    Remove-Item -Recurse -Force -ErrorAction SilentlyContinue

Write-Host "[4/5] Compilando lanzador nativo IDE-ESP32.exe..."
if (-not (Test-Path $CscPath)) {
    throw "No se encontro csc.exe en $CscPath"
}
$LauncherExe = Join-Path $StageDir "IDE-ESP32.exe"
& $CscPath /nologo /optimize+ /target:winexe /r:System.Windows.Forms.dll /out:$LauncherExe $LauncherCs
if ($LASTEXITCODE -ne 0) {
    throw "csc.exe fallo al compilar IDE-ESP32.exe"
}

$BatLauncher = @'
@echo off
setlocal
cd /d "%~dp0"
set IDE_RELOAD=0
start "" "%~dp0IDE-ESP32.exe"
'@
Set-Content -Path (Join-Path $StageDir "Iniciar-IDE-ESP32.bat") -Value $BatLauncher -Encoding ASCII

$SetupBat = @'
@echo off
setlocal
cd /d "%~dp0backend"
python -m venv venv
if errorlevel 1 (
    echo [ERROR] Python 3.11+ no encontrado en PATH.
    pause
    exit /b 1
)
call venv\Scripts\activate.bat
pip install --upgrade pip
pip install -r requirements.txt
pip install --no-deps -e core\backend
for /d %%M in (modules\*) do (
    if exist "%%M\backend\pyproject.toml" pip install --no-deps -e "%%M\backend"
)
echo [OK] Dependencias del backend instaladas. Ya puedes abrir IDE-ESP32.exe.
pause
'@
Set-Content -Path (Join-Path $StageDir "Instalar-Dependencias-Backend.bat") -Value $SetupBat -Encoding ASCII

Write-Host "[5/5] Comprimiendo paquete $ZipPath..."
if (Test-Path $ZipPath) {
    Remove-Item -Path $ZipPath -Force
}
Compress-Archive -Path $StageDir -DestinationPath $ZipPath -CompressionLevel Optimal

Write-Host "[OK] Paquete generado:"
Write-Host "  Ejecutable: $LauncherExe"
Write-Host "  Archivo ZIP: $ZipPath"
