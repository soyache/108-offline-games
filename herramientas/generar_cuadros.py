#!/usr/bin/env python3
"""Genera los muros de Rompecuadros: cuadros famosos (dominio público) hechos de ladrillos.

Cada cuadro se pinta aquí con figuras simples (óvalos, polígonos, degradados) a 10x,
se reduce a la cuadrícula del juego (36 x 44 ladrillos) y se deja en pocos colores.
El resultado es `Juegos108/Games/Rompecuadros/RompecuadrosCuadros.swift`
(sin imágenes ni red: el juego lleva solo letras y colores).

Uso:
    python3 herramientas/generar_cuadros.py            # escribe el .swift
    python3 herramientas/generar_cuadros.py --preview /tmp/cuadros   # además, PNG para revisar
"""
import math
import os
import random
import sys

from PIL import Image, ImageDraw

COLS, ROWS = 36, 44
S = 10  # pinta a 10x y luego reduce
W, H = COLS * S, ROWS * S
LETRAS = "0123456789abcdefghijklmnopqrstuvwxyz"
SALIDA = os.path.join(os.path.dirname(__file__), "..", "Juegos108", "Games", "Rompecuadros", "RompecuadrosCuadros.swift")


def hexrgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


class Lienzo:
    """Coordenadas en ladrillos (0…36, 0…44); se dibuja a 10x."""

    def __init__(self, fondo="#000000"):
        self.img = Image.new("RGB", (W, H), hexrgb(fondo))
        self.d = ImageDraw.Draw(self.img)

    def p(self, pts):
        return [(x * S, y * S) for x, y in pts]

    def degradado(self, y0, y1, c0, c1, x0=0, x1=COLS):
        a, b = hexrgb(c0), hexrgb(c1)
        for py in range(int(y0 * S), int(y1 * S)):
            t = (py - y0 * S) / max(1, (y1 - y0) * S)
            self.d.line([(x0 * S, py), (x1 * S, py)], fill=lerp(a, b, t))

    def ovalo(self, cx, cy, rx, ry, color):
        self.d.ellipse([(cx - rx) * S, (cy - ry) * S, (cx + rx) * S, (cy + ry) * S], fill=hexrgb(color))

    def rect(self, x0, y0, x1, y1, color):
        self.d.rectangle([x0 * S, y0 * S, x1 * S - 1, y1 * S - 1], fill=hexrgb(color))

    def poli(self, pts, color):
        self.d.polygon(self.p(pts), fill=hexrgb(color))

    def linea(self, pts, color, ancho):
        self.d.line(self.p(pts), fill=hexrgb(color), width=int(ancho * S), joint="curve")

    def arco(self, cx, cy, r, a0, a1, color, ancho):
        """Arco de a0 a a1 grados (0 = derecha, sentido horario)."""
        pts = []
        n = max(8, int(abs(a1 - a0) / 6))
        for k in range(n + 1):
            a = math.radians(a0 + (a1 - a0) * k / n)
            pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
        self.linea(pts, color, ancho)

    def espiral(self, cx, cy, r0, r1, vueltas, color, ancho, a0=0):
        pts = []
        n = int(80 * vueltas)
        for k in range(n + 1):
            t = k / n
            a = a0 + t * vueltas * 2 * math.pi
            r = r0 + (r1 - r0) * t
            pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r * 0.8))
        self.linea(pts, color, ancho)


# ---------------------------------------------------------------- cuadros

def mona_lisa():
    c = Lienzo()
    # Cielo brumoso y paisaje verdoso
    c.degradado(0, 14, "#a9b68e", "#7f8f62")
    c.degradado(14, 30, "#6f7a48", "#4a4a26")
    c.poli([(0, 15), (5, 13), (9, 16), (9, 22), (0, 24)], "#5b6a3c")
    c.poli([(27, 18), (31, 14), (36, 15), (36, 25), (27, 24)], "#5b6a3c")
    c.linea([(1, 22), (4, 20), (3, 18), (7, 17)], "#b09a62", 0.9)       # camino
    c.linea([(35, 22), (32, 21), (30, 19)], "#b09a62", 0.8)             # río
    c.degradado(30, 44, "#4a3f22", "#2e2614")
    # Pelo oscuro y velo
    c.ovalo(18, 15, 8.2, 10.5, "#2a1b10")
    c.poli([(10.2, 15), (25.8, 15), (28, 29), (8, 29)], "#2a1b10")
    # Cuerpo (vestido)
    c.poli([(7, 27), (13, 23.5), (23, 23.5), (29, 27), (33, 44), (3, 44)], "#3b2e18")
    c.poli([(9, 29), (14, 25), (16, 28), (10, 33)], "#4d3d1e")  # manga con pliegues
    c.poli([(27, 29), (22, 25), (20, 28), (26, 33)], "#4d3d1e")
    # Pecho y escote
    c.poli([(13.5, 22), (22.5, 22), (24, 27.5), (18, 29.5), (12, 27.5)], "#d1a061")
    c.arco(18, 22, 6.3, 20, 160, "#1e140a", 0.7)
    # Cara
    c.ovalo(18, 14.2, 5.3, 6.9, "#dcae6c")
    c.ovalo(18, 9.5, 4.6, 2.4, "#e3b877")  # frente con luz
    c.rect(16.6, 19, 19.4, 22.5, "#c99658")  # cuello
    # Ojos, nariz y la sonrisa
    c.ovalo(15.7, 13.1, 1.2, 0.6, "#3a2616")
    c.ovalo(20.3, 13.1, 1.2, 0.6, "#3a2616")
    c.linea([(18, 13.5), (18.6, 16.3)], "#b07e46", 0.5)
    c.linea([(16, 18), (17.2, 18.5), (18.8, 18.5), (20.1, 17.8)], "#7a4a2a", 0.55)
    # Manos cruzadas
    c.ovalo(15, 39.5, 5, 2.2, "#d9a868")
    c.ovalo(21, 38.2, 5.2, 2.3, "#e1b474")
    c.linea([(17, 38.2), (25, 38)], "#b9874c", 0.35)
    return c


def noche_estrellada():
    c = Lienzo()
    c.degradado(0, 30, "#1b3a8a", "#2c58a8")
    # Remolinos del cielo
    c.espiral(17, 13, 1, 8, 1.6, "#6f9bd8", 1.6, 0.5)
    c.espiral(17, 13, 0.5, 4, 1.2, "#b9d1e8", 1.0, 2.0)
    c.espiral(9, 7, 1, 4, 1.1, "#4d7cc4", 1.2)
    for y, off in ((20, 0), (23.5, 1.5), (5, 2.5)):
        pts = [(x, y + math.sin(x / 3 + off) * 1.4) for x in range(-1, 38)]
        c.linea(pts, "#5f8fd2", 1.1)
    # Estrellas con aureola
    for x, y, r in ((6, 4, 2.0), (12, 16, 1.6), (25, 10, 1.8), (21, 3, 1.4), (4, 14, 1.5), (31, 20, 1.5), (14, 2, 1.2)):
        c.ovalo(x, y, r + 1, r + 1, "#e6d77a")
        c.ovalo(x, y, r, r, "#fff2a8")
        c.ovalo(x, y, r * 0.45, r * 0.45, "#ffffff")
    # Luna
    c.ovalo(31, 5, 4.4, 4.4, "#f2c544")
    c.ovalo(31, 5, 3.2, 3.2, "#ffe46a")
    c.ovalo(32.3, 4.2, 2.4, 2.4, "#f2c544")
    # Colinas y pueblo
    c.poli([(0, 30), (8, 26), (16, 28), (26, 25), (36, 27), (36, 44), (0, 44)], "#2a4a8a")
    c.poli([(0, 33), (12, 31), (24, 32), (36, 30), (36, 44), (0, 44)], "#1d3366")
    for x, y, w, h, col in ((8, 35, 3, 2.5, "#4a6aa8"), (12, 34, 3, 3, "#3c5a96"), (16, 36, 4, 2.4, "#4a6aa8"),
                            (21, 35, 3, 3, "#33508a"), (25, 34.5, 3, 3, "#4a6aa8"), (29, 36, 3, 2.5, "#3c5a96"),
                            (11, 39, 4, 2.6, "#33508a"), (18, 39.5, 4, 2.5, "#4a6aa8"), (24, 39, 4, 2.6, "#3c5a96")):
        c.rect(x, y, x + w, y + h, col)
        c.poli([(x - 0.4, y), (x + w / 2, y - 1.4), (x + w + 0.4, y)], "#2a2a50")
        c.rect(x + 0.8, y + 0.9, x + 1.6, y + 1.7, "#f5d44e")
    c.rect(19.4, 30, 20.6, 35, "#33508a")  # campanario
    c.poli([(19.2, 30), (20, 25.5), (20.8, 30)], "#33508a")
    # Ciprés como llama negra
    c.poli([(3, 44), (2.5, 34), (4.5, 24), (5, 14), (7.2, 3), (8.5, 12), (10, 22), (11.5, 33), (12, 44)], "#14281a")
    c.linea([(6.5, 8), (7.5, 20), (8.6, 34)], "#2a4a24", 0.8)
    c.linea([(4.5, 30), (6, 22)], "#2a4a24", 0.6)
    return c


def joven_perla():
    c = Lienzo("#141210")
    # Saco amarillo-marrón y cuello blanco
    c.poli([(5, 44), (8, 33), (15, 29), (25, 31), (31, 37), (33, 44)], "#9c7330")
    c.poli([(8, 44), (10, 36), (15, 33), (13, 44)], "#c49a45")
    c.poli([(15, 31), (24, 31.5), (22, 34.5), (16, 34)], "#f0ead8")
    # Cuello y cara (de tres cuartos, mirando hacia nosotros)
    c.poli([(15, 24), (22, 24), (23, 31.5), (15, 31)], "#d6a77c")
    c.ovalo(17.5, 20, 6.4, 7.8, "#e5bf98")
    c.poli([(11.5, 17), (13.5, 26), (17, 28.4), (12.8, 22)], "#c08c66")  # mejilla en sombra
    c.ovalo(20.5, 18, 3.3, 4.4, "#f0d2ae")  # luz en la cara
    # Turbante azul y paño amarillo
    c.ovalo(18.3, 10.8, 7.9, 5.4, "#2b4f9e")
    c.poli([(10.6, 11), (14, 6), (24, 6), (26.2, 12), (24.8, 14), (12, 14.6)], "#2b4f9e")
    c.linea([(12, 10), (16, 8), (22, 7.6)], "#5b82c8", 0.9)
    c.linea([(12.6, 12.6), (24, 11.6)], "#1b3570", 0.9)
    c.poli([(23.4, 7), (28.6, 8.2), (29.4, 14), (30.6, 25), (27.4, 27), (25.8, 15)], "#e0bd55")
    c.poli([(26.2, 9), (28.2, 10.5), (28.8, 22), (27, 23)], "#f2d775")
    c.rect(11.2, 13.8, 25.6, 15, "#e0bd55")  # banda amarilla
    # Ojos (mirada de lado), nariz, boca roja
    c.ovalo(15.2, 18.8, 1.35, 1.0, "#f4ece0")
    c.ovalo(14.7, 18.9, 0.75, 0.8, "#3a2418")
    c.ovalo(21.6, 18.6, 1.4, 1.05, "#f4ece0")
    c.ovalo(21.1, 18.7, 0.8, 0.85, "#3a2418")
    c.linea([(13.8, 17.1), (16.6, 16.9)], "#8a5a3a", 0.4)
    c.linea([(20.2, 16.9), (23, 17.0)], "#8a5a3a", 0.4)
    c.linea([(18.3, 19.4), (17.5, 22.5), (18.6, 22.9)], "#b4805a", 0.5)
    c.ovalo(17.7, 25, 1.9, 0.9, "#c4524a")
    c.ovalo(17.7, 25.4, 1.1, 0.4, "#8a2e2e")
    # Oreja y la perla
    c.ovalo(23.6, 21, 1.1, 1.8, "#d1a07a")
    c.ovalo(23.6, 25.8, 1.6, 1.6, "#a8b0b8")
    c.ovalo(23.3, 25.4, 1.0, 1.0, "#ffffff")
    return c


def el_grito():
    c = Lienzo()
    # Cielo en franjas que ondulan
    c.degradado(0, 24, "#d8642a", "#e8a63a")
    cols = ["#e8a63a", "#d8642a", "#c43c28", "#e07a30", "#f0b444", "#d8642a", "#e8a63a", "#c95a30"]
    for i in range(14):
        y = i * 1.6 - 1
        pts = [(x, y + math.sin(x / 4.5 + i * 0.7) * 1.2) for x in range(-1, 38)]
        c.linea(pts, cols[i % len(cols)], 1.9)
    # Fiordo azul y tierra
    c.poli([(12, 21), (20, 18), (36, 17), (36, 30), (22, 31), (16, 27)], "#2f4f8a")
    c.espiral(26, 24, 1, 5, 1.3, "#4a6aa8", 0.9)
    c.poli([(0, 19), (8, 20), (14, 24), (20, 30), (22, 44), (0, 44)], "#5a4a2a")
    c.poli([(0, 24), (6, 25), (12, 29), (14, 36), (0, 40)], "#6e5a30")
    c.poli([(20, 30), (36, 29), (36, 44), (22, 44)], "#3a5a38")
    # Puente y barandal en diagonal
    c.poli([(0, 30), (36, 38), (36, 44), (0, 44)], "#a06a34")
    c.linea([(0, 28), (36, 35.5)], "#5a2a10", 1.3)
    c.linea([(0, 30.4), (36, 38)], "#6a3a1c", 0.7)
    for x in range(1, 36, 5):
        c.linea([(x, 28 + x * 0.21), (x, 30.4 + x * 0.21)], "#6a3a1c", 0.5)
    # Dos paseantes al fondo
    c.rect(3, 24.5, 4.4, 29, "#1a1a2a")
    c.ovalo(3.7, 24, 0.8, 0.9, "#1a1a2a")
    c.rect(5.6, 25, 7, 29.4, "#1a1a2a")
    c.ovalo(6.3, 24.4, 0.8, 0.9, "#1a1a2a")
    # El que grita: cuerpo oscuro ondulado
    c.poli([(13, 44), (14, 36), (15.5, 31), (17.4, 29), (20.6, 29), (22.5, 31), (23.5, 36), (24.8, 44)], "#1e2a3a")
    c.linea([(15, 33), (16, 38), (15.4, 44)], "#33435a", 0.8)
    # Brazos subiendo a la cara
    c.linea([(15.6, 33), (13.6, 27), (14.4, 21)], "#1e2a3a", 1.6)
    c.linea([(22.4, 33), (24.4, 27), (23.6, 21)], "#1e2a3a", 1.6)
    # Cabeza de calavera
    c.ovalo(19, 20, 4.2, 5.6, "#e6dcb4")
    c.ovalo(19, 23.5, 2.8, 3, "#cfc69a")
    c.ovalo(17.2, 18.5, 1.0, 1.3, "#2a2018")
    c.ovalo(20.8, 18.5, 1.0, 1.3, "#2a2018")
    c.ovalo(19, 23.6, 1.0, 1.6, "#2a2018")  # la boca en O
    # Manos en las mejillas
    c.ovalo(14.9, 20.5, 1.4, 2.3, "#cfc69a")
    c.ovalo(23.1, 20.5, 1.4, 2.3, "#cfc69a")
    return c


def ecce_homo():
    c = Lienzo("#1c120c")
    # Luz detrás de la cabeza
    c.ovalo(18, 15, 13, 13, "#3a2614")
    c.ovalo(18, 15, 11, 11, "#5a3c1c")
    c.ovalo(18, 15, 9.4, 9.4, "#9c7432")
    # Manto rojo y hombros
    c.poli([(2, 44), (5, 34), (12, 29), (24, 29), (31, 34), (34, 44)], "#9a1e1e")
    c.poli([(5, 44), (8, 36), (12, 32), (13, 44)], "#c43030")
    c.poli([(13, 29), (23, 29), (21, 36), (15, 36)], "#c89a74")  # pecho
    # Pelo largo, partido al medio
    c.ovalo(18, 15.2, 7.4, 9.2, "#3a2414")
    c.poli([(10.6, 15), (25.4, 15), (27, 31), (22, 31), (18, 24), (14, 31), (9, 31)], "#3a2414")
    c.linea([(11.6, 18), (11, 27)], "#5a3a20", 0.7)
    c.linea([(24.4, 18), (25, 27)], "#5a3a20", 0.7)
    # Cara alargada
    c.ovalo(18, 16.5, 4.8, 6.8, "#d4a982")
    c.poli([(14.4, 19), (21.6, 19), (20, 25), (18, 26.5), (16, 25)], "#d4a982")
    c.ovalo(19.2, 14, 2.2, 3, "#e4c09a")  # luz
    # Barba
    c.poli([(14, 20.5), (16, 22.5), (20, 22.5), (22, 20.5), (21.4, 25.5), (18, 28.6), (14.6, 25.5)], "#4a2c16")
    c.ovalo(18, 23, 1.5, 0.6, "#8a4a3a")  # boca
    # Ojos mirando hacia arriba
    c.ovalo(15.6, 15.4, 1.7, 1.1, "#f6eee2")
    c.ovalo(20.4, 15.4, 1.7, 1.1, "#f6eee2")
    c.ovalo(15.6, 14.8, 0.95, 0.9, "#24160c")
    c.ovalo(20.4, 14.8, 0.95, 0.9, "#24160c")
    c.linea([(14.4, 13.6), (17, 13.2)], "#6a4428", 0.45)
    c.linea([(19, 13.2), (21.6, 13.6)], "#6a4428", 0.45)
    c.linea([(18, 15.6), (18.4, 18.6), (17.6, 19.2)], "#a87c58", 0.45)
    # Corona de espinas
    c.linea([(10.4, 11.4), (14, 9.2), (18, 8.6), (22, 9.2), (25.6, 11.4)], "#6e6a30", 1.8)
    c.linea([(10.6, 10.0), (14, 11.0), (18, 10.4), (22, 11.0), (25.4, 10.0)], "#3e3c1a", 0.9)
    random.seed(7)
    for k in range(14):
        x = 10.8 + k * 1.1
        y = 10.4 - math.sin(k / 13 * math.pi) * 1.8
        ang = random.uniform(-1.0, 1.0)
        c.linea([(x, y), (x + math.sin(ang) * 2.0, y - math.cos(ang) * 2.0)], "#24240c", 0.7)
    # Gotas de sangre
    for x, y in ((14.6, 10.6), (21.6, 10.8)):
        c.linea([(x, y), (x + 0.1, y + 1.2)], "#b01818", 0.7)
    return c


def gran_ola():
    c = Lienzo()
    c.degradado(0, 30, "#e8dcbc", "#d8c8a0")
    # Fuji pequeño al fondo
    c.poli([(22, 31), (27, 25.5), (28.6, 25.5), (34, 31)], "#3a4a7a")
    c.poli([(25.6, 27), (27, 25.5), (28.6, 25.5), (30, 27), (28.4, 26.6), (27, 27.6)], "#f4f0e4")
    # Mar
    c.poli([(0, 31), (36, 30), (36, 44), (0, 44)], "#2c4a7c")
    c.poli([(24, 32), (30, 28), (36, 30), (36, 36)], "#3c6a9c")
    # La gran ola: cuerpo que sube desde la izquierda y se enrosca
    c.poli([(0, 44), (0, 22), (3, 14), (8, 8), (15, 5), (22, 5.5), (26, 8.5), (26.5, 12), (23, 10),
            (19, 10), (16, 13), (14.5, 18), (15, 26), (18, 32), (22, 36), (24, 44)], "#1e3a6e")
    c.poli([(3, 40), (2, 26), (5, 17), (9, 12), (12, 11), (10, 17), (9, 26), (11, 34), (14, 44)], "#3c6a9c")
    c.linea([(5, 36), (4, 26), (7, 18), (11, 14)], "#6a92c0", 0.7)
    # Espuma en garras
    c.linea([(8, 8), (15, 5), (22, 5.5), (26, 8.5), (26.5, 12)], "#f4f0e4", 1.4)
    random.seed(3)
    for k in range(13):
        t = k / 12
        x = 9 + t * 17.5
        y = 7.2 - math.sin(t * math.pi) * 2.2 + t * 3
        c.linea([(x, y), (x + 1.2, y + 1.4), (x + 0.6, y + 2.6)], "#f4f0e4", 0.55)
    c.espiral(21.5, 10.6, 3.5, 1, 0.9, "#f4f0e4", 0.6, 3.6)
    for x, y in ((13, 29), (6, 30), (30, 33.5), (34, 32.5)):
        c.ovalo(x, y, 1.1, 0.9, "#f4f0e4")
    # Barcas
    c.poli([(17, 34), (27, 31.5), (28, 32.6), (18, 35.4)], "#e0d2a8")
    c.poli([(4, 40.5), (14, 38), (14.6, 39), (4.4, 41.6)], "#e0d2a8")
    for x in range(19, 27, 2):
        c.ovalo(x, 32.8 - (x - 19) * 0.25, 0.45, 0.45, "#1e3a6e")
    return c


def van_gogh():
    c = Lienzo()
    # Fondo de remolinos azul claro
    c.degradado(0, 44, "#7aa0b8", "#5c84a0")
    for i in range(12):
        y = i * 4 - 2
        pts = [(x / 2, y + math.sin(x / 5 + i) * 1.4) for x in range(-2, 76)]
        c.linea(pts, "#9cc0d0" if i % 2 else "#4c7090", 0.8)
    # Saco azul
    c.poli([(3, 44), (6, 34), (12, 30), (24, 30), (30, 34), (33, 44)], "#2c4a6a")
    c.linea([(10, 44), (13, 33)], "#4a6a8a", 0.8)
    c.linea([(26, 44), (23, 33)], "#4a6a8a", 0.8)
    c.poli([(15, 30), (21, 30), (18, 37)], "#e8e0c8")  # camisa
    # Cabeza de tres cuartos
    c.ovalo(18.5, 16.5, 6.2, 8, "#d8a670")
    c.ovalo(20, 14.5, 3.4, 4.2, "#e8c08a")
    c.poli([(12.6, 13), (14.4, 7.6), (19, 6.6), (24, 8.2), (24.8, 12), (22, 10), (16, 10.2), (13.6, 14)], "#c8622a")
    c.linea([(14, 10), (17, 8), (22, 8.6)], "#e08a3a", 0.6)
    # Barba y bigote rojizos
    c.poli([(12.8, 18), (14.6, 24), (18.5, 26.8), (23.4, 23.6), (24.6, 18.5), (22.4, 21.6), (18.5, 22.4), (14.8, 21.2)], "#b8582a")
    c.linea([(16.4, 21.2), (18.6, 20.7), (21, 21.2)], "#a04a22", 0.6)
    c.ovalo(19, 22.2, 1.2, 0.45, "#a0503a")
    # Ojos verdes serios, cejas
    c.ovalo(16.2, 15.2, 1.2, 0.75, "#eae0c8")
    c.ovalo(21.6, 15, 1.2, 0.75, "#eae0c8")
    c.ovalo(16.5, 15.2, 0.6, 0.6, "#3a5a3a")
    c.ovalo(21.9, 15, 0.6, 0.6, "#3a5a3a")
    c.linea([(14.8, 13.6), (17.4, 13.4)], "#b8582a", 0.5)
    c.linea([(20.4, 13.4), (23, 13.5)], "#b8582a", 0.5)
    c.linea([(19.2, 15.8), (19.6, 18.6), (18.8, 19)], "#b0784a", 0.5)
    # Oreja
    c.ovalo(12.6, 16.6, 1.1, 2, "#c8905a")
    return c


CUADROS = [
    ("monaLisa", "La Gioconda", "Leonardo da Vinci", 16, mona_lisa),
    ("nocheEstrellada", "La noche estrellada", "Vincent van Gogh", 16, noche_estrellada),
    ("joven", "La joven de la perla", "Johannes Vermeer", 16, joven_perla),
    ("grito", "El grito", "Edvard Munch", 16, el_grito),
    ("ecceHomo", "Ecce Homo", "Guido Reni", 16, ecce_homo),
    ("granOla", "La gran ola", "Katsushika Hokusai", 16, gran_ola),
    ("vanGogh", "Autorretrato", "Vincent van Gogh", 16, van_gogh),
]


def reducir(lienzo, colores):
    # Cada ladrillo toma el color que más ocupa su cuadro (detalles finos se conservan nítidos).
    src = lienzo.img.load()
    peq = Image.new("RGB", (COLS, ROWS))
    for y in range(ROWS):
        for x in range(COLS):
            cuenta = {}
            for py in range(y * S + 1, y * S + S - 1):
                for px in range(x * S + 1, x * S + S - 1):
                    col = src[px, py]
                    cuenta[col] = cuenta.get(col, 0) + 1
            peq.putpixel((x, y), max(cuenta, key=cuenta.get))
    q = peq.quantize(colors=colores, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    pal = q.getpalette()[: colores * 3]
    paleta = [tuple(pal[i * 3: i * 3 + 3]) for i in range(colores)]
    # Que nada se pierda contra el fondo negro de la cancha
    viva = []
    for r, g, b in paleta:
        lum = 0.3 * r + 0.59 * g + 0.11 * b
        if lum < 38:
            k = 38 / max(lum, 1)
            r, g, b = (min(255, int(v * k + 6)) for v in (r, g, b))
        viva.append((r, g, b))
    idx = list(q.get_flattened_data())
    usados = sorted(set(idx))
    remap = {old: new for new, old in enumerate(usados)}
    paleta = [viva[u] for u in usados]
    filas = ["".join(LETRAS[remap[idx[y * COLS + x]]] for x in range(COLS)) for y in range(ROWS)]
    return paleta, filas


def swift(datos):
    out = [
        "import Foundation",
        "",
        "// Archivo generado por herramientas/generar_cuadros.py — no lo edites a mano.",
        "// Cuadros famosos de dominio público, pintados con figuras simples y reducidos a ladrillos.",
        "",
        "extension RompecuadrosCuadro {",
        f"    static let columnas = {COLS}",
        f"    static let filas = {ROWS}",
        "",
        "    static let todos: [RompecuadrosCuadro] = [",
    ]
    for (clave, titulo, autor, _, _), (paleta, filas) in datos:
        out.append(f"        RompecuadrosCuadro(")
        out.append(f"            id: \"{clave}\", titulo: \"{titulo}\", autor: \"{autor}\",")
        out.append("            paleta: [" + ", ".join(f"0x{r:02X}{g:02X}{b:02X}" for r, g, b in paleta) + "],")
        out.append("            filas: [")
        for f in filas:
            out.append(f"                \"{f}\",")
        out.append("            ]")
        out.append("        ),")
    out.append("    ]")
    out.append("}")
    return "\n".join(out) + "\n"


def main():
    preview = None
    if "--preview" in sys.argv:
        preview = sys.argv[sys.argv.index("--preview") + 1]
        os.makedirs(preview, exist_ok=True)
    datos = []
    for entrada in CUADROS:
        clave, _, _, colores, pinta = entrada
        lienzo = pinta()
        paleta, filas = reducir(lienzo, colores)
        datos.append((entrada, (paleta, filas)))
        if preview:
            lienzo.img.save(os.path.join(preview, f"{clave}-grande.png"))
            img = Image.new("RGB", (COLS, ROWS))
            img.putdata([paleta[LETRAS.index(ch)] for f in filas for ch in f])
            img.resize((COLS * 10, ROWS * 10), Image.NEAREST).save(os.path.join(preview, f"{clave}.png"))
    os.makedirs(os.path.dirname(SALIDA), exist_ok=True)
    with open(SALIDA, "w") as fh:
        fh.write(swift(datos))
    print("escrito", os.path.normpath(SALIDA))


if __name__ == "__main__":
    main()
