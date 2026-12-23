# Instalador / Desinstalador de PilotesGen.bundle en AutoCAD (Windows)
# Uso:
#   powershell -ExecutionPolicy Bypass -File install.ps1
#   powershell -ExecutionPolicy Bypass -File install.ps1 -Uninstall

param(
    [switch]$Uninstall
)

$ErrorActionPreference = "Stop"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$srcBundle = Join-Path $scriptDir "PilotesGen.bundle"
$pluginsDir = Join-Path $env:APPDATA "Autodesk\ApplicationPlugins"
$dstBundle = Join-Path $pluginsDir "PilotesGen.bundle"

if ($Uninstall) {
    if (Test-Path $dstBundle) {
        Remove-Item $dstBundle -Recurse -Force
        Write-Host "PilotesGen.bundle eliminado de: $dstBundle" -ForegroundColor Yellow
    } else {
        Write-Host "PilotesGen.bundle no estaba instalado en: $dstBundle"
    }
    exit 0
}

if (-not (Test-Path $srcBundle)) {
    throw "No se encontro la carpeta PilotesGen.bundle en $scriptDir"
}

if (-not (Test-Path $pluginsDir)) {
    New-Item -ItemType Directory -Path $pluginsDir -Force | Out-Null
}

if (Test-Path $dstBundle) {
    Remove-Item $dstBundle -Recurse -Force
}

Copy-Item -Path $srcBundle -Destination $dstBundle -Recurse -Force
Write-Host ""
Write-Host "Instalacion completada con exito." -ForegroundColor Green
Write-Host "Destino: $dstBundle"
Write-Host ""
Write-Host "Pasos siguientes en AutoCAD:"
Write-Host "  1. Reinicie AutoCAD (si esta abierto)."
Write-Host "  2. Ejecute el comando: PILOTES"
Write-Host "  3. (Opcional) Pulse 'Importar Presets (.pgd)...' y seleccione:"
Write-Host "     $dstBundle\Contents\presets\ejemplo_18201.pgd"
Write-Host ""
