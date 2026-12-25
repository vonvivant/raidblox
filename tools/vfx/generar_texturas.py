#!/usr/bin/env python3
"""Genera el paquete de texturas de VFX (assets/vfx/*.png), docs/vfx.md.

Todas son blancas con transparencia: el color lo pone el juego (Color de cada
partícula, Color3 del Decal), así una misma textura sirve para los 8 elementos.
Los flipbooks son de 4×4 cuadros (Roblox: ParticleEmitter.FlipbookLayout
Grid4x4), 1024×1024 en total.

    python3 tools/vfx/generar_texturas.py

Determinista (semilla fija): correrlo de nuevo da los mismos archivos.
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

RAIZ = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SALIDA = os.path.join(RAIZ, "assets", "vfx")
rng = np.random.default_rng(1225)


def guardar(nombre, alfa):
    """alfa: array float 0..1 (alto, ancho). Blanco con esa transparencia."""
    a = np.clip(alfa, 0, 1)
    rgba = np.zeros((a.shape[0], a.shape[1], 4), dtype=np.uint8)
    rgba[..., :3] = 255
    rgba[..., 3] = (a * 255).astype(np.uint8)
    Image.fromarray(rgba, "RGBA").save(os.path.join(SALIDA, nombre))


def malla(n):
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    c = (n - 1) / 2
    return (x - c) / c, (y - c) / c


def ruido(n, escala, octavas=4, semilla=0):
    """Ruido de valor suave (sin dependencias), 0..1."""
    r = np.random.default_rng(semilla)
    total = np.zeros((n, n), dtype=np.float32)
    amp, peso = 1.0, 0.0
    for o in range(octavas):
        celdas = max(2, int(escala * 2**o))
        base = r.random((celdas + 1, celdas + 1)).astype(np.float32)
        img = Image.fromarray((base * 255).astype(np.uint8)).resize((n, n), Image.BICUBIC)
        total += np.asarray(img, dtype=np.float32) / 255 * amp
        peso += amp
        amp *= 0.5
    return total / peso


def lienzo(n, dibujar, desenfoque=0):
    img = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(img)
    dibujar(d)
    if desenfoque:
        img = img.filter(ImageFilter.GaussianBlur(desenfoque))
    return np.asarray(img, dtype=np.float32) / 255


def brillo(n=512):
    x, y = malla(n)
    r = np.sqrt(x * x + y * y)
    return np.exp(-(r**2) / 0.12) * 0.9 + np.exp(-(r**2) / 0.015) * 0.6


def anillo(n=512):
    x, y = malla(n)
    r = np.sqrt(x * x + y * y)
    a = np.exp(-((r - 0.82) ** 2) / 0.0012)
    a += np.exp(-((r - 0.78) ** 2) / 0.012) * 0.45
    return a * (r < 1)


def runa(n=1024):
    def dibujar(d):
        c = n / 2
        for radio, ancho in ((0.96, 6), (0.88, 3), (0.62, 4), (0.56, 2), (0.30, 3)):
            r = radio * c
            d.ellipse((c - r, c - r, c + r, c + r), outline=255, width=ancho)
        # Estrella de siete puntas entre los dos anillos interiores.
        pts = []
        for k in range(7):
            ang = -math.pi / 2 + k * 2 * math.pi * 3 / 7
            pts.append((c + math.cos(ang) * 0.6 * c, c + math.sin(ang) * 0.6 * c))
        d.line(pts + [pts[0]], fill=255, width=4)
        # Marcas y glifos en la corona exterior.
        for k in range(36):
            ang = k * 2 * math.pi / 36
            r1, r2 = (0.88 if k % 3 else 0.84) * c, 0.96 * c
            d.line(
                (c + math.cos(ang) * r1, c + math.sin(ang) * r1, c + math.cos(ang) * r2, c + math.sin(ang) * r2),
                fill=255,
                width=3,
            )
        for k in range(12):
            ang = k * 2 * math.pi / 12 + 0.13
            gx, gy = c + math.cos(ang) * 0.74 * c, c + math.sin(ang) * 0.74 * c
            s = 0.045 * c
            forma = k % 4
            if forma == 0:
                d.polygon([(gx, gy - s), (gx + s, gy + s), (gx - s, gy + s)], outline=255, width=3)
            elif forma == 1:
                d.rectangle((gx - s, gy - s, gx + s, gy + s), outline=255, width=3)
            elif forma == 2:
                d.ellipse((gx - s, gy - s, gx + s, gy + s), outline=255, width=3)
                d.line((gx - s, gy, gx + s, gy), fill=255, width=3)
            else:
                d.line((gx, gy - s, gx, gy + s), fill=255, width=3)
                d.line((gx - s, gy - s * 0.4, gx + s, gy - s * 0.4), fill=255, width=3)

    a = lienzo(n, dibujar)
    halo = lienzo(n, dibujar, 10)
    return np.maximum(a, halo * 0.8)


def grieta(n=1024):
    def dibujar(d):
        c = n / 2
        for k in range(9):
            ang = k * 2 * math.pi / 9 + rng.random() * 0.4
            x, y = c, c
            ancho = 10
            for _paso in range(14):
                ang += (rng.random() - 0.5) * 0.7
                largo = n * 0.035
                nx, ny = x + math.cos(ang) * largo, y + math.sin(ang) * largo
                d.line((x, y, nx, ny), fill=255, width=max(1, int(ancho)))
                if rng.random() < 0.25:
                    ra = ang + (rng.random() - 0.5) * 1.6
                    d.line((nx, ny, nx + math.cos(ra) * largo * 1.5, ny + math.sin(ra) * largo * 1.5), fill=200, width=max(1, int(ancho * 0.5)))
                x, y = nx, ny
                ancho *= 0.86

    a = lienzo(n, dibujar)
    return np.maximum(a, lienzo(n, dibujar, 6) * 0.5) * 0.95


def chispa(n=256):
    x, y = malla(n)
    return np.exp(-(x**2) / 0.004) * np.exp(-(y**2) / 0.35) + np.exp(-(x**2 + y**2) / 0.01) * 0.6


def gota(n=256):
    x, y = malla(n)
    # Lágrima: círculo abajo que se afina hacia arriba.
    r = np.sqrt(x * x + ((y - 0.25) / 1.0) ** 2)
    ancho = np.clip(0.45 * (1 - (0.25 - y) / 1.1), 0.02, 0.45)
    cuerpo = np.where(y > 0.25, r < 0.45, np.abs(x) < ancho * (y + 0.85) / 1.1)
    a = cuerpo.astype(np.float32)
    a = np.asarray(Image.fromarray((a * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(3)), dtype=np.float32) / 255
    brillo_ = np.exp(-(((x + 0.15) ** 2 + (y - 0.15) ** 2)) / 0.01)
    return a * 0.7 + brillo_ * 0.5


def hoja(n=256):
    def dibujar(d):
        pts = []
        for k in range(60):
            t = k / 59
            ang = t * math.pi
            r = math.sin(ang)
            pts.append((n / 2 + r * n * 0.32 * (1 - 0.3 * t), n * 0.06 + t * n * 0.88))
        for k in range(59, -1, -1):
            t = k / 59
            r = math.sin(t * math.pi)
            pts.append((n / 2 - r * n * 0.32 * (1 - 0.3 * t), n * 0.06 + t * n * 0.88))
        d.polygon(pts, fill=230)
        d.line((n / 2, n * 0.08, n / 2, n * 0.94), fill=120, width=4)
        for k in range(1, 6):
            yy = n * (0.15 + k * 0.13)
            d.line((n / 2, yy, n / 2 + n * 0.2, yy - n * 0.08), fill=150, width=2)
            d.line((n / 2, yy, n / 2 - n * 0.2, yy - n * 0.08), fill=150, width=2)

    return lienzo(n, dibujar, 1)


def burbuja(n=256):
    x, y = malla(n)
    r = np.sqrt(x * x + y * y)
    borde = np.exp(-((r - 0.85) ** 2) / 0.004)
    interior = (r < 0.85) * 0.12
    reflejo = np.exp(-(((x + 0.35) ** 2) / 0.02 + ((y + 0.35) ** 2) / 0.006))
    return borde + interior + reflejo * 0.9


def viento(n=512):
    def dibujar(d):
        c = n / 2
        for k in range(5):
            r = (0.35 + k * 0.13) * c
            inicio = rng.random() * 360
            d.arc((c - r, c - r, c + r, c + r), inicio, inicio + 120 + rng.random() * 80, fill=255, width=int(10 - k * 1.4))

    return lienzo(n, dibujar, 2) * 0.9


def espiritu(n=512):
    x, y = malla(n)
    cabeza = np.exp(-((x**2) / 0.08 + ((y + 0.35) ** 2) / 0.08))
    entra = 1 / (1 + np.exp(-(y + 0.35) * 14))  # la cola nace bajo la cabeza, sin corte
    cola = np.exp(-(x**2) / (0.06 * (1 - np.clip(y, -1, 1) * 0.6) + 0.01)) * np.clip(1 - (y + 0.3) / 1.3, 0, 1) * entra
    ojos = np.exp(-(((x - 0.12) ** 2 + (y + 0.38) ** 2)) / 0.002) + np.exp(-(((x + 0.12) ** 2 + (y + 0.38) ** 2)) / 0.002)
    n2 = ruido(n, 4, semilla=7)
    return np.clip(cabeza + cola * 0.8, 0, 1) * (0.7 + 0.3 * n2) - ojos * 0.9


def flipbook(nombre, cuadro, frames=16, tam=256):
    hoja_ = np.zeros((tam * 4, tam * 4), dtype=np.float32)
    for i in range(frames):
        f = cuadro(i / (frames - 1), tam, i)
        fy, fx = divmod(i, 4)
        hoja_[fy * tam : (fy + 1) * tam, fx * tam : (fx + 1) * tam] = f
    guardar(nombre, hoja_)


def cuadro_llama(t, n, i):
    x, y = malla(n)
    r = ruido(n, 3 + t * 2, semilla=100 + i)
    # Lengua de fuego: ancha abajo, se afina y sube; se disipa al final.
    ancho = 0.55 * (1 - t * 0.5) * np.clip((y + 1.1) / 2.1, 0, 1)
    forma = np.clip(1 - np.abs(x + (r - 0.5) * 0.5) / (ancho + 1e-3), 0, 1)
    alto = np.clip((y + 1 - t * 0.5) / 1.6, 0, 1)
    vida = math.sin(min(1, t * 0.85 + 0.1) * math.pi) ** 0.6
    return forma * alto * (0.5 + r) * vida


def cuadro_humo(t, n, i):
    x, y = malla(n)
    r = ruido(n, 4, semilla=200 + i)
    rad = 0.35 + t * 0.55
    d = np.sqrt(x * x + y * y) / rad
    nube = np.clip(1 - d + (r - 0.5) * 0.8, 0, 1)
    return nube * (1 - t) ** 0.8 * 0.85


def cuadro_rayo(t, n, i):
    def dibujar(d):
        r = np.random.default_rng(300 + i)
        x0, y0 = n * (0.4 + r.random() * 0.2), 0
        pts = [(x0, y0)]
        for k in range(1, 9):
            pts.append((pts[-1][0] + (r.random() - 0.5) * n * 0.22, k * n / 8))
        d.line(pts, fill=255, width=6)
        for _ in range(2):
            j = int(r.integers(2, 6))
            bx, by = pts[j]
            d.line((bx, by, bx + (r.random() - 0.5) * n * 0.4, by + n * 0.18), fill=200, width=3)

    a = lienzo(n, dibujar)
    return np.maximum(a, lienzo(n, dibujar, 6) * 0.7) * (1 - t * 0.6)


def principal():
    os.makedirs(SALIDA, exist_ok=True)
    guardar("glow.png", brillo())
    guardar("anillo.png", anillo())
    guardar("runa.png", runa())
    guardar("grieta.png", grieta())
    guardar("chispa.png", chispa())
    guardar("gota.png", gota())
    guardar("hoja.png", hoja())
    guardar("burbuja.png", burbuja())
    guardar("viento.png", viento())
    guardar("espiritu.png", espiritu())
    flipbook("llama-4x4.png", cuadro_llama)
    flipbook("humo-4x4.png", cuadro_humo)
    flipbook("rayo-4x4.png", cuadro_rayo)
    print("listo:", ", ".join(sorted(os.listdir(SALIDA))))


if __name__ == "__main__":
    principal()
