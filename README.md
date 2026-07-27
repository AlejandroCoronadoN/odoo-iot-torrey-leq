# odoo-iot-torrey-leq

Driver a medida para que el **IoT Virtual de Odoo en Windows** reconozca la báscula
**Torrey L-EQ** (conexión serial/USB) y el peso llegue al Punto de Venta de Odoo.

Probado en producción el 2026-07-27 en el punto de venta de una dulcería en México:
Odoo 19 Online + IoT Virtual de Windows instalado en
`C:\odoo` + Torrey L-EQ en COM3. Resultado: el dispositivo pasó de
"Unknown device (serial)" a detectarse como báscula (**Torrey Serial Scale**).

## Cómo funciona

La Torrey L-EQ **no transmite el peso por sí sola**: hay que enviarle el carácter
`P` (0x50) por el puerto serial y responde una trama terminada en retorno de carro
(CR, 0x0D) con un estado opcional (`NET`, `NEG`, `OVER`, `RANGE`, `OUT OF RANGE`),
el peso (ej. `0.144`) y la unidad (`kg`/`lb`/`oz`). Parámetros del puerto:
**9600 baudios, 8 bits de datos, sin paridad, 1 bit de parada**. Resolución: 1 g.

El driver (`drivers/serial_scale_torrey_driver.py`) hace exactamente eso en ciclo:
sondea con `P`, lee hasta CR, extrae peso y unidad, convierte a **kilogramos**
(el POS espera kg) y publica el valor al frontend solo cuando cambia. El sondeo de
detección (`supported()`) manda una `P` y verifica que la respuesta tenga la forma
peso+unidad: así el IoT distingue la Torrey de cualquier otro aparato serial.

Está escrito sobre el molde oficial de Odoo (`serial_scale_driver.py`, el driver
de la Toledo 8217) y usa la misma infraestructura (`SerialDriver`,
`event_manager`), por lo que el POS lo trata como cualquier báscula soportada.

## Requisitos en la máquina nueva

1. Windows con el **IoT Virtual de Odoo 19** ya instalado (instalador "Virtual IoT"
   de odoo.com/download) — típicamente queda en `C:\odoo` — y **emparejado** con la
   base de datos (la caja debe aparecer en la app IoT de la nube).
2. La báscula Torrey L-EQ conectada (adaptador serial→USB) y visible en el
   Administrador de dispositivos como un puerto COM (anota cuál: COM3, COM4...).
3. El puerto COM **libre**: cierra PuTTY o cualquier programa que lo esté usando.
   Un puerto ocupado es la causa #1 de que la báscula no se detecte.
4. La báscula **encendida y estable** al momento de reiniciar el servicio
   (vacía está bien: `0.000 kg` también cuenta como respuesta válida).

## Instalación

Opción rápida — PowerShell **como administrador**, desde la carpeta del repo:

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
.\scripts\install.ps1
```

El script localiza la carpeta de drivers dentro de `C:\odoo` (parámetro
`-OdooRoot` si está en otra ruta), adapta el import del driver a la variante de la
instalación si hace falta (ver "Compatibilidad de versiones"), respalda cualquier
versión anterior del driver como `.bak`, copia el archivo y reinicia el servicio
`odoo-iot`. Nunca borra ni modifica archivos originales de Odoo.

Instalación manual, si prefieres verlo paso a paso:

1. Encuentra la carpeta de drivers:
   `Get-ChildItem C:\odoo -Recurse -Directory -Filter "iot_handlers" | Select -ExpandProperty FullName`
   (ruta típica: `C:\odoo\odoo\addons\iot_drivers\iot_handlers`).
2. Copia `drivers\serial_scale_torrey_driver.py` a la subcarpeta `drivers` de esa ruta.
3. Reinicia el servicio (PowerShell admin): `Restart-Service odoo-iot`
4. Espera 30–60 segundos con la báscula encendida y el COM libre.

## Verificación (con evidencia, en este orden)

1. `.\scripts\check.ps1` — confirma servicio corriendo, driver en su lugar y
   puertos COM presentes.
2. En esa PC abre `http://localhost:8069`: la tarjeta del dispositivo debe decir
   **Torrey Serial Scale** (ya no "Unknown device (serial)"). Entra a su ficha,
   pon un producto encima y verifica que el peso se actualice en vivo.
3. En `localhost:8069` revisa también que la caja tenga su **dirección segura**
   que termina en `.odoo-iot.com` (certificado HTTPS). Sin ese certificado, el POS
   —que corre en HTTPS en la nube— puede negarse a hablar con el IoT local.
   Si Odoo pide la **suscripción IoT** para emitirlo, detente y decide antes de
   pagar nada.
4. En Odoo (nube): POS → Ajustes → sección IoT → el desplegable de **Báscula
   electrónica** debe ofrecer la Torrey. Selecciónala y guarda (esto ya es un
   cambio en la nube: hazlo con intención).
5. Prueba final en el POS: abrir sesión, elegir un producto pesable y confirmar
   que la pantalla de pesaje lee la báscula.

## Riesgo conocido: actualizaciones pueden borrar el driver

Al arrancar, el servicio ejecuta `download_iot_handlers()` contra la base de la
nube. Si el servidor trae una versión nueva de los handlers (cambia el ETag),
**borra toda la carpeta local de handlers y la reemplaza** con el zip descargado —
incluido nuestro driver, que no está en el zip oficial. Si no hay novedad
(HTTP 304), no toca nada; por eso el driver sobrevive reinicios normales.

Síntoma: tras una actualización de Odoo, la báscula vuelve a aparecer como
"Unknown device (serial)". Remedio: volver a correr `.\scripts\install.ps1`.
Conserva este repo a la mano precisamente para eso.

## Compatibilidad de versiones

El nombre del módulo base serial ha variado entre builds de Odoo 19:

- Instalaciones como la probada traen `serial_driver_base.py` (el driver de este
  repo importa ese nombre tal cual).
- El código de GitHub (rama 19.0 actual) lo llama `serial_base_driver.py` y su API
  interna difiere un poco (maneja el estado con `_status`/`_set_actions`).

`install.ps1` detecta cuál existe en la instalación destino y ajusta la línea de
import automáticamente. Si la instalación destino trae la variante de GitHub y el
driver truena al cargar (revisar el log en `C:\odoo\...\odoo.log` o la sección de
drivers cargados en `localhost:8069`), compara su `serial_scale_driver.py` con el
de este repo y adapta los métodos `_take_measure`/`_read_once` al molde local:
el driver está deliberadamente escrito para que ese trasplante sea directo.

## Solución de problemas

- **Sigue como "Unknown device (serial)"**: puerto COM ocupado (cierra PuTTY),
  báscula apagada o en error al momento del sondeo, o el driver no cargó
  (revisa `localhost:8069` → lista de drivers cargados / log del servicio).
  Reinicia el servicio con todo en orden: `Restart-Service odoo-iot` (admin).
- **El dispositivo no aparece para nada**: verifica el COM en el Administrador de
  dispositivos y el cable/adaptador USB.
- **Peso congelado o a saltos**: otro programa está leyendo el COM a la vez, o el
  cable/adaptador hace falso contacto.
- **El POS no ofrece la báscula en el desplegable**: primero confirma el punto 2 de
  la verificación (detección local); luego el certificado (punto 3); al final
  refresca la página de ajustes del POS.
- **Probar el protocolo a mano** (con el servicio DETENIDO, para no pelear por el
  puerto): PuTTY en serial COM3 9600-8-N-1, tecla `P`, debe responder la trama de
  peso. Al terminar, cierra PuTTY y arranca el servicio de nuevo.

## Estructura del repo

- `drivers/serial_scale_torrey_driver.py` — el driver (copia exacta de la probada
  en producción; sintaxis validada y regex probado contra tramas reales).
- `scripts/install.ps1` — instalación/reinstalación automática.
- `scripts/check.ps1` — diagnóstico rápido post-instalación.
- `scripts/uninstall.ps1` — retira el driver (lo respalda antes) y reinicia el servicio.
- `docs/BITACORA-2026-07-27.md` — evidencia de la instalación original verificada
  (rutas exactas, servicio, pruebas), útil como referencia de "estado bueno conocido".

## Nota de servicio

El servicio de Windows se llama **`odoo-iot`**. En la misma máquina existe también
`PostgreSQL_For_Odoo` (base de datos local del IoT): **no tocarlo**.
