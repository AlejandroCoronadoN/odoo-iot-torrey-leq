# uninstall.ps1 - Retira el driver Torrey L-EQ del IoT Virtual (con respaldo)
# Uso (PowerShell como ADMINISTRADOR): .\scripts\uninstall.ps1
#Requires -RunAsAdministrator
param([string]$OdooRoot = "C:\odoo")

$ErrorActionPreference = "Stop"
$handlers = Get-ChildItem -Path $OdooRoot -Recurse -Directory -Filter "iot_handlers" -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $handlers) { Write-Error "No se encontro iot_handlers bajo $OdooRoot." }

$driver = Join-Path $handlers.FullName "drivers\serial_scale_torrey_driver.py"
if (-not (Test-Path $driver)) {
    Write-Host "El driver no esta instalado ($driver). Nada que hacer."
    exit 0
}

# Respaldo antes de retirar (nunca borramos sin copia)
$backup = "$driver.removed.bak"
Copy-Item $driver $backup -Force
Remove-Item $driver -Force
Write-Host "Driver retirado. Respaldo en: $backup"

$svc = Get-Service -Name "odoo-iot" -ErrorAction SilentlyContinue
if ($svc) {
    Restart-Service $svc.Name
    Write-Host "Servicio $($svc.Name) reiniciado. La bascula volvera a verse como 'Unknown device (serial)'."
} else {
    Write-Warning "Reinicia el servicio del IoT a mano (services.msc)."
}
