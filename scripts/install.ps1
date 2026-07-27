# install.ps1 - Instala el driver Torrey L-EQ en el IoT Virtual de Odoo (Windows)
# Uso (PowerShell como ADMINISTRADOR, desde la carpeta del repo):
#   Set-ExecutionPolicy -Scope Process Bypass -Force
#   .\scripts\install.ps1
# Parametros opcionales:
#   -OdooRoot "D:\odoo"   si el IoT Virtual no esta en C:\odoo
#   -NoRestart            copiar el driver sin reiniciar el servicio

#Requires -RunAsAdministrator
param(
    [string]$OdooRoot = "C:\odoo",
    [switch]$NoRestart
)

$ErrorActionPreference = "Stop"
Write-Host "== Instalador del driver Torrey L-EQ para Odoo IoT Virtual ==" -ForegroundColor Cyan

# 1. Localizar la carpeta de drivers
if (-not (Test-Path $OdooRoot)) {
    Write-Error "No existe $OdooRoot. Indica la ruta del IoT Virtual con -OdooRoot."
}
$handlers = Get-ChildItem -Path $OdooRoot -Recurse -Directory -Filter "iot_handlers" -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $handlers) {
    Write-Error "No se encontro la carpeta iot_handlers bajo $OdooRoot. Esta instalado el IoT Virtual de Odoo?"
}
$driversDir = Join-Path $handlers.FullName "drivers"
if (-not (Test-Path $driversDir)) {
    Write-Error "Existe $($handlers.FullName) pero no su subcarpeta 'drivers'."
}
Write-Host "Carpeta de drivers: $driversDir"

# 2. Leer el driver del repo y adaptar el import a la variante instalada
$src = Join-Path $PSScriptRoot "..\drivers\serial_scale_torrey_driver.py"
if (-not (Test-Path $src)) {
    Write-Error "No se encontro $src. Corre el script desde el repo completo."
}
$content = Get-Content $src -Raw

$hasDriverBase = Test-Path (Join-Path $driversDir "serial_driver_base.py")   # variante probada
$hasBaseDriver = Test-Path (Join-Path $driversDir "serial_base_driver.py")   # variante GitHub 19.0
if (-not $hasDriverBase -and $hasBaseDriver) {
    $content = $content -replace "serial_driver_base", "serial_base_driver"
    Write-Host "Import ajustado a 'serial_base_driver' (variante de esta instalacion)." -ForegroundColor Yellow
} elseif (-not $hasDriverBase -and -not $hasBaseDriver) {
    Write-Error "No se encontro ni serial_driver_base.py ni serial_base_driver.py en $driversDir. Version de Odoo no reconocida: revisa el README, seccion 'Compatibilidad de versiones'."
}

# 3. Respaldar version anterior del driver (si la hay) y copiar la nueva
$dst = Join-Path $driversDir "serial_scale_torrey_driver.py"
if (Test-Path $dst) {
    Copy-Item $dst "$dst.bak" -Force
    Write-Host "Version anterior respaldada como serial_scale_torrey_driver.py.bak"
}
Set-Content -Path $dst -Value $content -Encoding UTF8
Write-Host "Driver copiado a: $dst" -ForegroundColor Green

# 4. Reiniciar el servicio
if ($NoRestart) {
    Write-Host "Omitido el reinicio del servicio (-NoRestart). Reinicia 'odoo-iot' cuando estes listo."
    exit 0
}
$svc = Get-Service -Name "odoo-iot" -ErrorAction SilentlyContinue
if (-not $svc) {
    $svc = Get-Service | Where-Object { $_.Name -like "*odoo*" -and $_.Name -notlike "*postgres*" } | Select-Object -First 1
}
if (-not $svc) {
    Write-Warning "No se encontro el servicio del IoT (esperado: 'odoo-iot'). Reinicialo a mano en services.msc."
    exit 1
}

Write-Host ""
Write-Host "ANTES de reiniciar el servicio '$($svc.Name)':" -ForegroundColor Yellow
Write-Host "  1. Cierra PuTTY o cualquier programa que use el puerto COM de la bascula."
Write-Host "  2. Enciende la bascula y dejala estable (vacia esta bien)."
Read-Host "Presiona ENTER para reiniciar el servicio"

Restart-Service $svc.Name
Start-Sleep -Seconds 5
$estado = (Get-Service $svc.Name).Status
Write-Host "Servicio $($svc.Name): $estado" -ForegroundColor Green
Write-Host ""
Write-Host "Espera 30-60 segundos y abre http://localhost:8069 :"
Write-Host "la tarjeta del dispositivo COM debe decir 'Torrey Serial Scale'."
Write-Host "Diagnostico rapido: .\scripts\check.ps1"
