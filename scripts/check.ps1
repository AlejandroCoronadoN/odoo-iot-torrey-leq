# check.ps1 - Diagnostico rapido del driver Torrey L-EQ + IoT Virtual de Odoo
# Uso: .\scripts\check.ps1   (no requiere administrador)
param([string]$OdooRoot = "C:\odoo")

Write-Host "== Diagnostico Torrey L-EQ / Odoo IoT Virtual ==" -ForegroundColor Cyan

# 1. Servicio
$svc = Get-Service -Name "odoo-iot" -ErrorAction SilentlyContinue
if ($svc) {
    Write-Host ("[{0}] Servicio odoo-iot: {1}" -f ($(if ($svc.Status -eq 'Running') {'OK'} else {'X '}), $svc.Status))
} else {
    Write-Host "[X ] No existe el servicio 'odoo-iot'. Esta instalado el IoT Virtual?" -ForegroundColor Red
}

# 2. Driver en su lugar
$handlers = Get-ChildItem -Path $OdooRoot -Recurse -Directory -Filter "iot_handlers" -ErrorAction SilentlyContinue | Select-Object -First 1
if ($handlers) {
    $driver = Join-Path $handlers.FullName "drivers\serial_scale_torrey_driver.py"
    if (Test-Path $driver) {
        $info = Get-Item $driver
        Write-Host ("[OK] Driver presente: {0} ({1} bytes, modificado {2})" -f $driver, $info.Length, $info.LastWriteTime)
    } else {
        Write-Host "[X ] El driver NO esta en $($handlers.FullName)\drivers." -ForegroundColor Red
        Write-Host "     Probable: una actualizacion de Odoo re-descargo los handlers y lo borro."
        Write-Host "     Remedio : correr .\scripts\install.ps1 de nuevo (como administrador)."
    }
} else {
    Write-Host "[X ] No se encontro iot_handlers bajo $OdooRoot." -ForegroundColor Red
}

# 3. Puertos COM visibles
$ports = [System.IO.Ports.SerialPort]::GetPortNames()
if ($ports) {
    Write-Host "[OK] Puertos COM detectados por Windows: $($ports -join ', ')"
} else {
    Write-Host "[X ] Windows no ve ningun puerto COM. Revisa el adaptador USB de la bascula." -ForegroundColor Red
}

# 4. Recordatorios de verificacion manual
Write-Host ""
Write-Host "Verificacion manual restante:"
Write-Host "  - http://localhost:8069 -> tarjeta 'Torrey Serial Scale' con peso en vivo en su ficha"
Write-Host "  - misma pagina -> direccion segura *.odoo-iot.com (certificado HTTPS)"
Write-Host "  - Odoo nube -> POS -> Ajustes -> IoT -> desplegable 'Bascula electronica'"
Write-Host "  - El puerto COM debe estar LIBRE (sin PuTTY) mientras el servicio corre"
