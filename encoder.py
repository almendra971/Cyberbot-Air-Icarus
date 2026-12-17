# Lectura de los dos encoders de herradura (uno por motor).
#   Motor A (OUT1/OUT2)  -> D0 en GP14 (pin 19)
#   Motor B (OUT3/OUT4)  -> D0 en GP15 (pin 20)
# Alimentar los modulos a 3.3 V (pin 36), nunca a 5 V.
from machine import Pin, disable_irq, enable_irq
from time import ticks_ms, ticks_diff, ticks_us

PIN_ENC_A = 14
PIN_ENC_B = 15
RANURAS = 20        # ranuras del disco = pulsos por vuelta de la rueda (cuentalas)
FILTRO_US = 1000    # ignora pulsos separados menos de 1 ms (ruido)
VENTANA_MS = 200    # cada cuanto se actualiza la medicion
N_VENT = 4          # promedio de las ultimas 4 ventanas (~0.8 s)

_cuenta = [0, 0]
_ult_us = [0, 0]
_rpm = [0.0, 0.0]
_hist = []          # (ms, cuenta_a, cuenta_b)
_t0 = ticks_ms()


def _irq_a(pin):
    t = ticks_us()
    if ticks_diff(t, _ult_us[0]) > FILTRO_US:
        _cuenta[0] += 1
        _ult_us[0] = t


def _irq_b(pin):
    t = ticks_us()
    if ticks_diff(t, _ult_us[1]) > FILTRO_US:
        _cuenta[1] += 1
        _ult_us[1] = t


_enc_a = Pin(PIN_ENC_A, Pin.IN, Pin.PULL_UP)
_enc_b = Pin(PIN_ENC_B, Pin.IN, Pin.PULL_UP)
_enc_a.irq(trigger=Pin.IRQ_RISING, handler=_irq_a)
_enc_b.irq(trigger=Pin.IRQ_RISING, handler=_irq_b)


def actualizar():
    """Llamar seguido. Devuelve True cuando hay una medicion nueva."""
    global _t0
    ahora = ticks_ms()
    if ticks_diff(ahora, _t0) < VENTANA_MS:
        return False
    _t0 = ahora

    estado = disable_irq()
    ca, cb = _cuenta[0], _cuenta[1]
    enable_irq(estado)

    _hist.append((ahora, ca, cb))
    if len(_hist) > N_VENT + 1:
        _hist.pop(0)

    t_ini, a_ini, b_ini = _hist[0]
    dt = ticks_diff(ahora, t_ini)
    if dt > 0:
        _rpm[0] = (ca - a_ini) * 60000 / (RANURAS * dt)
        _rpm[1] = (cb - b_ini) * 60000 / (RANURAS * dt)
    return True


def rpm():
    """(rpm_a, rpm_b) sin signo: el encoder no detecta el sentido."""
    return _rpm[0], _rpm[1]
