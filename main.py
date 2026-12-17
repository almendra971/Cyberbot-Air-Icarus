import network
import socket
import select
from time import sleep
import movimiento
import encoder
from pagina import HTML

PUERTO_UDP = 5005      # app de MATLAB
PUERTO_HTTP = 80       # celular (navegador)

# ---------- WiFi (punto de acceso) ----------
ap = network.WLAN(network.AP_IF)
ap.config(essid="Pico2W", password="12345678")
ap.active(True)
while not ap.active():
    sleep(0.1)
print("AP activo:", ap.ifconfig())

# ---------- Sockets ----------
udp = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
udp.bind(("0.0.0.0", PUERTO_UDP))

http = socket.socket()
http.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
http.bind(("0.0.0.0", PUERTO_HTTP))
http.listen(3)

poll = select.poll()
poll.register(udp, select.POLLIN)
poll.register(http, select.POLLIN)
print("UDP", PUERTO_UDP, "| HTTP", PUERTO_HTTP)

vel_a = 50
vel_b = 50
cliente = None         # direccion de MATLAB, para enviarle las rpm y los eventos


def avisar(texto):
    """Manda un mensaje a MATLAB (si ya conocemos su direccion)."""
    if cliente:
        try:
            udp.sendto(texto.encode(), cliente)
        except Exception as e:
            print("Aviso:", e)


def manejar(texto, desde_http=False):
    """Mensajes: 'w,50' | 'w,50,60' (tecla,velA,velB) | 'x' | 'e' | 'e,75' | 'o'
    | 'g' (gol) | 'f' (falta).
    Lo que llega del celular (desde_http) tambien se le avisa a MATLAB:
      'c,g' gol | 'c,f' falta | 'c,s,75' disparo nuevo con ese nivel."""
    global vel_a, vel_b
    partes = texto.strip().lower().split(",")
    if partes[0] in ('g', 'f'):          # contadores: no tocan motores ni seguridad
        if desde_http:
            avisar("c," + partes[0])
        return
    if partes[0] == 'e':
        pot = int(partes[1]) if len(partes) > 1 else 100
        # disparo nuevo = el solenoide estaba apagado (y no bloqueado por tiempo)
        if desde_http and movimiento.sol_inicio is None and not movimiento.sol_bloqueado:
            avisar("c,s,%d" % pot)
        movimiento.procesar_movimiento('e', vel_a, vel_b, pot)
        return
    if len(partes) > 2:
        vel_a = int(partes[1])
        vel_b = int(partes[2])
    elif len(partes) > 1:
        vel_a = vel_b = int(partes[1])
    movimiento.procesar_movimiento(partes[0], vel_a, vel_b)


def atender_http():
    cl, _ = http.accept()
    try:
        cl.settimeout(1)
        try:
            req = cl.recv(512).decode()
        except OSError:
            return            # conexion vacia del navegador: se ignora
        if not req:
            return
        partes = req.split(" ")
        ruta = partes[1] if len(partes) > 1 else "/"
        if ruta.startswith("/c?"):
            manejar(ruta[3:], True)
            cl.send(b"HTTP/1.0 204 No Content\r\nConnection: close\r\n\r\n")
        elif ruta == "/":
            cl.send(b"HTTP/1.0 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nConnection: close\r\n\r\n")
            cl.sendall(HTML.encode())
        else:
            cl.send(b"HTTP/1.0 404 Not Found\r\nConnection: close\r\n\r\n")
    finally:
        cl.close()


while True:
    for obj, _ev in poll.poll(100):
        try:
            if obj is udp:
                data, addr = udp.recvfrom(32)
                cliente = addr
                if data.strip() != b'h':      # 'h' solo avisa la direccion de MATLAB
                    manejar(data.decode())
            else:
                atender_http()
        except Exception as e:
            print("Error:", e)
            movimiento.detener()
    movimiento.revisar_seguridad()

    # Cada ~200 ms: medir rpm y mandarlas a MATLAB como "r,rpmA,rpmB"
    if encoder.actualizar() and cliente:
        try:
            ra, rb = encoder.rpm()
            msg = "r,%.1f,%.1f" % (ra * movimiento.ult_dir_a, rb * movimiento.ult_dir_b)
            udp.sendto(msg.encode(), cliente)
        except Exception as e:
            print("Telemetria:", e)
