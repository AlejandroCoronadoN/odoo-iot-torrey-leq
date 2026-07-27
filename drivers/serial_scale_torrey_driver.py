# Driver Torrey L-EQ para Odoo 19 Virtual IoT (Windows)
# Protocolo (confirmado con PuTTY y manual): la bascula NO transmite sola; se le
# envia 'P' (0x50) y responde una trama terminada en CR (0x0D) con estado opcional
# (NET/NEG/OVER/RANGE/OUT OF RANGE), el peso (ej. 0.144) y la unidad (kg/lb/oz).
# Puerto serial: 9600 baudios, 8 bits, sin paridad, 1 bit de parada. Resolucion 1 g.
# Escrito sobre el molde serial_scale_driver.py (Toledo 8217) de esta instalacion.

import logging
import re
import serial
import time

from odoo.addons.iot_drivers.event_manager import event_manager
from odoo.addons.iot_drivers.iot_handlers.drivers.serial_driver_base import SerialDriver, SerialProtocol, serial_connection

_logger = logging.getLogger(__name__)

TorreyProtocol = SerialProtocol(
    name='Torrey',
    baudrate=9600,
    bytesize=serial.EIGHTBITS,
    stopbits=serial.STOPBITS_ONE,
    parity=serial.PARITY_NONE,
    timeout=1,
    writeTimeout=1,
    measureRegexp=rb'([-+]?\d+(?:\.\d+)?)\s*(kg|lb|oz|g)',
    statusRegexp=rb'(NET|NEG|OVER|RANGE|OUT\s*OF\s*RANGE)',
    commandDelay=0.2,
    measureDelay=0.5,
    newMeasureDelay=0.2,
    commandTerminator=b'',
    measureCommand=b'P',
    emptyAnswerValid=False,
)

# Factores de conversion a kilogramos (el POS espera kg)
UNIT_FACTORS = {
    b'kg': 1.0,
    b'g': 0.001,
    b'lb': 0.45359237,
    b'oz': 0.028349523125,
}


class TorreyScaleDriver(SerialDriver):
    """Driver para la bascula serial Torrey L-EQ."""
    _protocol = TorreyProtocol
    priority = 1  # si la version soporta prioridades, sondear antes que Toledo
    last_sent_value = None

    def __init__(self, identifier: str, device: dict):
        super().__init__(identifier, device)
        self.device_type = "scale"
        self.device_manufacturer = "Torrey"
        self._set_name()  # recalcular ahora que device_type ya es 'scale'
        self._actions["read_once"] = self._read_once
        self.tare_mode = False

    @classmethod
    def supported(cls, device: dict) -> bool:
        """Sondeo: enviar 'P' y verificar que responda una trama peso+unidad con CR."""
        protocol = cls._protocol
        try:
            with serial_connection(device['identifier'], protocol, is_probing=True) as connection:
                connection.reset_input_buffer()
                connection.write(protocol.measureCommand + protocol.commandTerminator)
                time.sleep(protocol.commandDelay)
                answer = connection.read_until(b'\r')
                if re.search(protocol.measureRegexp, answer, re.IGNORECASE):
                    return True
        except serial.serialutil.SerialTimeoutException:
            pass
        except Exception:
            _logger.warning(
                "Error while probing %s with protocol %s",
                device, protocol.name, exc_info=True,
            )
        return False

    def _read_once(self, data: dict):
        """Lee el peso actual y lo entrega al frontend."""
        self.last_sent_value = self._read_weight()
        if data.get("detailed_response"):
            return {
                "weight": self.last_sent_value,
                "tare_mode": self.tare_mode,
            }
        return self.last_sent_value

    def _read_weight(self) -> float:
        """Envia 'P', lee hasta CR, extrae peso y unidad, y regresa kilogramos."""
        self._connection.reset_input_buffer()
        self._connection.write(self._protocol.measureCommand + self._protocol.commandTerminator)
        answer = self._connection.read_until(b'\r')
        match = re.search(self._protocol.measureRegexp, answer, re.IGNORECASE)
        if match:
            weight = float(match.group(1)) * UNIT_FACTORS.get(match.group(2).lower(), 1.0)
            upper_answer = answer.upper()
            if b'NEG' in upper_answer and weight > 0:
                weight = -weight  # la bascula reporta magnitud con bandera NEG
            self.tare_mode = b'NET' in upper_answer
            return weight
        return self._read_status(answer)

    def _read_status(self, answer: bytes) -> float:
        """La respuesta no trae un peso legible (OVER/OUT OF RANGE/vacia)."""
        if answer and re.search(self._protocol.statusRegexp, answer.upper()):
            _logger.debug("Torrey scale status answer: %s", answer)
            self.data.update({"status": "error", "result": 0})
            return 0.0
        return self.data.get("result", 0.0)

    def _take_measure(self):
        """Lee el peso y lo publica al frontend solo cuando cambia."""
        with self._device_lock:
            weight = self._read_weight()
            if weight != self.last_sent_value or self.data["status"] == "error":
                self.last_sent_value = weight
                self.data.update({"status": "success", "result": weight})
                event_manager.device_changed(self)
