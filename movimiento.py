import pwm
from time import ticks_ms, ticks_diff

VEL_MIN, VEL_MAX = 25, 100
TIMEOUT_MS = 1500      # sin mensajes durante este tiempo -> se detiene todo
SOL_MAX_MS = 3000      # maximo de solenoide encendido seguido

# Calibracion FIJA para que el carro vaya recto (tambien vale para el celular).
# Si con la misma velocidad el motor B gira mas lento que el A, sube AJUSTE_B
# (por ejemplo 1.12). Dejar en 1.0 si no hace falta.
AJUSTE_A = 1.0
AJUSTE_B = 1.0

ultimo_msg = ticks_ms()
en_movimiento = False
sol_inicio = None      # momento en que se encendio el solenoide
sol_bloqueado = False  # apagado por tope: espera a que sueltes la tecla
ult_dir_a = 1          # ultimo sentido ordenado a cada motor (+1 / -1)
ult_dir_b = 1


def _limitar(v):
    return max(VEL_MIN, min(VEL_MAX, v))


def detener():
    global en_movimiento, sol_inicio, sol_bloqueado
    pwm.detener()
    en_movimiento = False
    sol_inicio = None
    sol_bloqueado = False


def procesar_movimiento(msg, vel_a, vel_b=None, pot=100):
    global ultimo_msg, en_movimiento, sol_inicio, sol_bloqueado
    global ult_dir_a, ult_dir_b
    ultimo_msg = ticks_ms()
    if vel_b is None:
        vel_b = vel_a

    # Solenoide (independiente de los motores)
    if msg == 'e':
        if sol_bloqueado:
            return
        if sol_inicio is None:
            sol_inicio = ticks_ms()
        pwm.solenoide(True, pot)
        return
    if msg == 'o':
        pwm.solenoide(False)
        sol_inicio = None
        sol_bloqueado = False
        return

    # Motores: sentido de cada uno segun la tecla
    if msg == 'w':
        sa, sb = 1, 1
    elif msg == 's':
        sa, sb = -1, -1
    elif msg == 'a':
        sa, sb = -1, 1
    elif msg == 'd':
        sa, sb = 1, -1
    elif msg == 'x':
        detener()
        return
    else:
        return

    va = min(VEL_MAX, _limitar(vel_a) * AJUSTE_A)
    vb = min(VEL_MAX, _limitar(vel_b) * AJUSTE_B)
    pwm.motor_a(sa * va)
    pwm.motor_b(sb * vb)
    ult_dir_a, ult_dir_b = sa, sb
    en_movimiento = True


def revisar_seguridad():
    """Llamar seguido desde main.py."""
    global sol_inicio, sol_bloqueado
    ahora = ticks_ms()
    activo = en_movimiento or sol_inicio is not None
    if activo and ticks_diff(ahora, ultimo_msg) > TIMEOUT_MS:
        detener()
        return
    if sol_inicio is not None and ticks_diff(ahora, sol_inicio) > SOL_MAX_MS:
        pwm.solenoide(False)
        sol_inicio = None
        sol_bloqueado = True
