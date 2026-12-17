from machine import Pin, PWM

# ---------- PINES (si cambias el cableado, solo edita estos numeros) ----------
PIN_IN1, PIN_IN2, PIN_ENA = 2, 3, 4    # Motor A
PIN_IN3, PIN_IN4, PIN_ENB = 5, 6, 7    # Motor B
PIN_SOL_EN, PIN_SOL_IN1, PIN_SOL_IN2 = 10, 11, 12   # Solenoide


# ---------- Hardware ----------
in1 = Pin(PIN_IN1, Pin.OUT)
in2 = Pin(PIN_IN2, Pin.OUT)
ena = PWM(Pin(PIN_ENA))

in3 = Pin(PIN_IN3, Pin.OUT)
in4 = Pin(PIN_IN4, Pin.OUT)
enb = PWM(Pin(PIN_ENB))

sol_en  = PWM(Pin(PIN_SOL_EN))      # ahora PWM para dar niveles de potencia
sol_in1 = Pin(PIN_SOL_IN1, Pin.OUT, value=0)
sol_in2 = Pin(PIN_SOL_IN2, Pin.OUT, value=0)

ena.freq(1000)
enb.freq(1000)
sol_en.freq(20000)                  # 20 kHz: fuera de lo audible (a 1 kHz zumbaba)
sol_en.duty_u16(0)


def calcular_pwm(velocidad):
    velocidad = max(0, min(100, velocidad))
    pwm = int(velocidad * 65535 / 100)
    return pwm


def motor_a(vel):
    duty = calcular_pwm(abs(vel))
    if vel > 0:
        in1.value(1); in2.value(0)
    elif vel < 0:
        in1.value(0); in2.value(1)
    else:
        in1.value(0); in2.value(0)
    ena.duty_u16(duty)


def motor_b(vel):
    duty = calcular_pwm(abs(vel))
    if vel > 0:
        in3.value(1); in4.value(0)
    elif vel < 0:
        in3.value(0); in4.value(1)
    else:
        in3.value(0); in4.value(0)
    enb.duty_u16(duty)


def solenoide(on, potencia=100):
    """on=True enciende con 'potencia' (%); on=False apaga."""
    if on:
        sol_in1.value(1); sol_in2.value(0)
        sol_en.duty_u16(calcular_pwm(potencia))
    else:
        sol_in1.value(0); sol_in2.value(0)
        sol_en.duty_u16(0)


def parar():
    motor_a(0)
    motor_b(0)
    solenoide(False)


def avanzar(vel):
    motor_a(vel); motor_b(vel)


def retroceder(vel):
    motor_a(-vel); motor_b(-vel)


def izquierda(vel):
    motor_a(-vel); motor_b(vel)


def derecha(vel):
    motor_a(vel); motor_b(-vel)


def detener():
    parar()
