#!/usr/bin/env python3
"""Iconos del Profeta (25/12): se dibujan en vector (cairo) a 256 px y se
reducen a 64 px. Salida: assets/iconos-profeta/<ID>.png, un atlas y una hoja
de muestra. El juego los carga con EditableImage desde
ReplicatedStorage/Modules/IconosDatos (ver embeber.py)."""
import math, os, sys
import cairocffi as cairo
from PIL import Image, ImageFilter, ImageChops

S = 256
C = S / 2
ESCALA = 1.1
OUT = sys.argv[1] if len(sys.argv) > 1 else "../../assets/iconos-profeta"

def hexc(h):
    h = h.lstrip('#'); return tuple(int(h[i:i+2], 16) / 255 for i in (0, 2, 4))
def mix(a, b, t): return tuple(a[i] * (1 - t) + b[i] * t for i in range(3))
WHITE = (1, 1, 1); BLACK = (0, 0, 0)

# ---------------------------------------------------------------- formas
def rrect(ctx, x, y, w, h, r):
    ctx.new_sub_path()
    ctx.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    ctx.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    ctx.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    ctx.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
    ctx.close_path()

def poly(ctx, pts):
    ctx.move_to(*pts[0])
    for p in pts[1:]: ctx.line_to(*p)
    ctx.close_path()

def star_pts(n, r1, r2, rot=-math.pi / 2, cx=0, cy=0):
    pts = []
    for i in range(2 * n):
        r = r1 if i % 2 == 0 else r2
        a = rot + i * math.pi / n
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts

# Cada símbolo es una lista de partes: (función que arma el camino,
# 'fill'|('stroke', ancho), color opcional). Coordenadas centradas en 0,0.
def P_sword(ang=0, esc=1.0, dx=0, dy=0):
    def f(ctx):
        ctx.save(); ctx.translate(dx, dy); ctx.rotate(ang); ctx.scale(esc, esc)
        poly(ctx, [(0, -88), (13, -66), (13, 26), (-13, 26), (-13, -66)])
        rrect(ctx, -40, 24, 80, 14, 6)
        rrect(ctx, -7, 36, 14, 34, 4)
        ctx.new_sub_path(); ctx.arc(0, 78, 11, 0, 2 * math.pi)
        ctx.restore()
    return f
def P_shield(esc=1.0, dx=0, dy=0):
    def f(ctx):
        ctx.save(); ctx.translate(dx, dy); ctx.scale(esc, esc)
        ctx.move_to(0, -78)
        ctx.curve_to(26, -62, 48, -60, 66, -62)
        ctx.curve_to(68, 0, 50, 50, 0, 84)
        ctx.curve_to(-50, 50, -68, 0, -66, -62)
        ctx.curve_to(-48, -60, -26, -62, 0, -78)
        ctx.close_path(); ctx.restore()
    return f
def P_shield_inner(esc=1.0, dx=0, dy=0):
    def f(ctx):
        ctx.save(); ctx.translate(dx, dy); ctx.scale(esc * 0.62, esc * 0.62)
        P_shield()(ctx); ctx.restore()
    return f
def P_circle(r, cx=0, cy=0):
    def f(ctx): ctx.new_sub_path(); ctx.arc(cx, cy, r, 0, 2 * math.pi)
    return f
def P_ring(r, cx=0, cy=0):
    def f(ctx): ctx.new_sub_path(); ctx.arc(cx, cy, r, 0, 2 * math.pi)
    return f
def P_star(n, r1, r2, cx=0, cy=0, rot=-math.pi / 2):
    return lambda ctx: poly(ctx, star_pts(n, r1, r2, rot, cx, cy))
def P_heart(esc=1.0, dx=0, dy=0):
    def f(ctx):
        ctx.save(); ctx.translate(dx, dy); ctx.scale(esc, esc)
        ctx.move_to(0, 72)
        ctx.curve_to(-90, 10, -78, -70, -34, -70)
        ctx.curve_to(-14, -70, -2, -56, 0, -42)
        ctx.curve_to(2, -56, 14, -70, 34, -70)
        ctx.curve_to(78, -70, 90, 10, 0, 72)
        ctx.close_path(); ctx.restore()
    return f
def P_drop(esc=1.0, dx=0, dy=0):
    def f(ctx):
        ctx.save(); ctx.translate(dx, dy); ctx.scale(esc, esc)
        ctx.move_to(0, -84)
        ctx.curve_to(30, -36, 58, -4, 58, 30)
        ctx.curve_to(58, 64, 32, 82, 0, 82)
        ctx.curve_to(-32, 82, -58, 64, -58, 30)
        ctx.curve_to(-58, -4, -30, -36, 0, -84)
        ctx.close_path(); ctx.restore()
    return f
def P_bolt(esc=1.0, dx=0, dy=0):
    def f(ctx):
        ctx.save(); ctx.translate(dx, dy); ctx.scale(esc, esc)
        poly(ctx, [(18, -86), (-46, 8), (-6, 8), (-24, 86), (48, -16), (6, -16), (30, -86)])
        ctx.restore()
    return f
def P_flame(esc=1.0, dx=0, dy=0):
    def f(ctx):
        ctx.save(); ctx.translate(dx, dy); ctx.scale(esc, esc)
        ctx.move_to(0, 84)
        ctx.curve_to(-52, 82, -70, 40, -52, 0)
        ctx.curve_to(-42, 20, -30, 26, -24, 20)
        ctx.curve_to(-40, -20, -14, -60, 6, -88)
        ctx.curve_to(10, -50, 40, -40, 34, -6)
        ctx.curve_to(46, -16, 50, -30, 48, -44)
        ctx.curve_to(78, -6, 74, 82, 0, 84)
        ctx.close_path(); ctx.restore()
    return f
def P_flame_core(esc=1.0, dx=0, dy=0):
    def f(ctx):
        ctx.save(); ctx.translate(dx, dy + 30); ctx.scale(esc * 0.45, esc * 0.5)
        P_flame()(ctx); ctx.restore()
    return f
def P_wing(flip=1, esc=1.0, dx=0, dy=0):
    def f(ctx):
        ctx.save(); ctx.translate(dx, dy); ctx.scale(esc * flip, esc)
        # Hueso del ala y plumas largas en abanico.
        ctx.move_to(-56, 40); ctx.curve_to(-40, -10, 10, -60, 80, -78)
        ctx.curve_to(40, -40, 0, -10, -30, 52); ctx.close_path()
        for k, (l, a) in enumerate([(118, -0.80), (110, -0.55), (100, -0.32), (88, -0.10), (74, 0.12)]):
            ctx.save(); ctx.translate(-50, 46); ctx.rotate(a)
            ctx.move_to(0, -6)
            ctx.curve_to(l * 0.4, -20, l * 0.85, -18, l, -4)
            ctx.curve_to(l * 0.85, 12, l * 0.4, 16, 0, 8)
            ctx.close_path(); ctx.restore()
        ctx.restore()
    return f
def P_eye(esc=1.0):
    def f(ctx):
        ctx.save(); ctx.scale(esc, esc)
        ctx.move_to(-84, 0); ctx.curve_to(-40, -56, 40, -56, 84, 0)
        ctx.curve_to(40, 56, -40, 56, -84, 0); ctx.close_path()
        ctx.restore()
    return f
def P_crosshair_ring():
    def f(ctx):
        ctx.new_sub_path(); ctx.arc(0, 0, 62, 0, 2 * math.pi)
        for a in range(4):
            ctx.save(); ctx.rotate(a * math.pi / 2)
            ctx.move_to(0, -88); ctx.line_to(0, -40); ctx.restore()
    return f
def P_skull():
    def f(ctx):
        ctx.move_to(-56, 6); ctx.curve_to(-62, -70, 62, -70, 56, 6)
        ctx.curve_to(54, 26, 40, 34, 36, 40); ctx.line_to(36, 66); ctx.line_to(-36, 66)
        ctx.line_to(-36, 40); ctx.curve_to(-40, 34, -54, 26, -56, 6); ctx.close_path()
    return f
def P_skull_holes():
    def f(ctx):
        ctx.new_sub_path(); ctx.arc(-22, -4, 15, 0, 2 * math.pi)
        ctx.new_sub_path(); ctx.arc(22, -4, 15, 0, 2 * math.pi)
        poly(ctx, [(0, 14), (-8, 30), (8, 30)])
        for x in (-20, -7, 7, 20):
            rrect(ctx, x - 4, 46, 8, 18, 2)
    return f
def P_cross(esc=1.0, dx=0, dy=0):
    def f(ctx):
        ctx.save(); ctx.translate(dx, dy); ctx.scale(esc, esc)
        poly(ctx, [(-16, -76), (16, -76), (12, -14), (74, -18), (74, 18), (12, 14), (16, 76), (-16, 76),
                   (-12, 14), (-74, 18), (-74, -18), (-12, -14)])
        ctx.restore()
    return f
def P_plus(esc=1.0, dx=0, dy=0):
    def f(ctx):
        ctx.save(); ctx.translate(dx, dy); ctx.scale(esc, esc)
        rrect(ctx, -14, -46, 28, 92, 6); rrect(ctx, -46, -14, 92, 28, 6); ctx.restore()
    return f
def P_ankh():
    def f(ctx):
        ctx.new_sub_path(); ctx.save(); ctx.translate(0, -44); ctx.scale(1, 1.25)
        ctx.arc(0, 0, 30, 0, 2 * math.pi); ctx.restore()
        ctx.move_to(0, -4); ctx.line_to(0, 86)
        ctx.move_to(-58, 6); ctx.line_to(58, 6)
    return f
def P_crown(esc=1.0, dx=0, dy=0):
    def f(ctx):
        ctx.save(); ctx.translate(dx, dy); ctx.scale(esc, esc)
        poly(ctx, [(-72, 44), (-80, -40), (-40, 0), (0, -64), (40, 0), (80, -40), (72, 44)])
        rrect(ctx, -74, 46, 148, 22, 6)
        ctx.restore()
    return f
def P_crown_gems(esc=1.0, dx=0, dy=0):
    def f(ctx):
        ctx.save(); ctx.translate(dx, dy); ctx.scale(esc, esc)
        for x, y, r in ((-80, -46, 9), (0, -72, 10), (80, -46, 9), (0, 57, 7), (-40, 57, 6), (40, 57, 6)):
            ctx.new_sub_path(); ctx.arc(x, y, r, 0, 2 * math.pi)
        ctx.restore()
    return f
def P_crystal(esc=1.0, dx=0, dy=0):
    def f(ctx):
        ctx.save(); ctx.translate(dx, dy); ctx.scale(esc, esc)
        poly(ctx, [(0, -88), (44, -30), (30, 70), (0, 88), (-30, 70), (-44, -30)]); ctx.restore()
    return f
def P_crystal_facets(esc=1.0, dx=0, dy=0):
    def f(ctx):
        ctx.save(); ctx.translate(dx, dy); ctx.scale(esc, esc)
        ctx.move_to(0, -88); ctx.line_to(0, 88)
        ctx.move_to(-44, -30); ctx.line_to(0, -10); ctx.line_to(44, -30)
        ctx.move_to(-30, 70); ctx.line_to(0, -10); ctx.line_to(30, 70)
        ctx.restore()
    return f
def P_chevrons():
    def f(ctx):
        for dx in (-34, 22):
            poly(ctx, [(dx - 26, -64), (dx + 6, -64), (dx + 50, 0), (dx + 6, 64), (dx - 26, 64), (dx + 18, 0)])
    return f
def P_spiral(vueltas=2.4, r=70):
    def f(ctx):
        n = 120
        for i in range(n + 1):
            t = i / n
            a = t * vueltas * 2 * math.pi
            rr = 6 + t * r
            x, y = rr * math.cos(a), rr * math.sin(a)
            (ctx.move_to if i == 0 else ctx.line_to)(x, y)
    return f
def P_infinity():
    def f(ctx):
        n = 160
        for i in range(n + 1):
            t = i / n * 2 * math.pi
            d = 1 + math.sin(t) ** 2
            x = 78 * math.cos(t) / d; y = 78 * math.sin(t) * math.cos(t) / d
            (ctx.move_to if i == 0 else ctx.line_to)(x, y)
        ctx.close_path()
    return f
def P_hexagram():
    def f(ctx):
        poly(ctx, star_pts(3, 80, 80, -math.pi / 2)[::2])
        poly(ctx, star_pts(3, 80, 80, math.pi / 2)[::2])
    return f
def P_sunrays(n=12, r1=40, r2=88):
    def f(ctx):
        for i in range(n):
            a = i * 2 * math.pi / n
            w = math.pi / n * 0.45
            poly(ctx, [(r1 * math.cos(a - w), r1 * math.sin(a - w)), (r2 * math.cos(a), r2 * math.sin(a)),
                       (r1 * math.cos(a + w), r1 * math.sin(a + w))])
    return f
def P_petals(n=6, l=70, w=26, rot=0):
    def f(ctx):
        for i in range(n):
            ctx.save(); ctx.rotate(rot + i * 2 * math.pi / n)
            ctx.move_to(0, 0); ctx.curve_to(w, -l * 0.3, w, -l * 0.8, 0, -l)
            ctx.curve_to(-w, -l * 0.8, -w, -l * 0.3, 0, 0); ctx.close_path(); ctx.restore()
    return f
def P_leaf(ang=0, l=90, w=34, dx=0, dy=0):
    def f(ctx):
        ctx.save(); ctx.translate(dx, dy); ctx.rotate(ang)
        ctx.move_to(0, l / 2); ctx.curve_to(w, l * 0.2, w, -l * 0.3, 0, -l / 2)
        ctx.curve_to(-w, -l * 0.3, -w, l * 0.2, 0, l / 2); ctx.close_path(); ctx.restore()
    return f
def P_feather_spine(ang=0, l=90, dx=0, dy=0):
    def f(ctx):
        ctx.save(); ctx.translate(dx, dy); ctx.rotate(ang)
        ctx.move_to(0, l / 2 + 14); ctx.line_to(0, -l / 2 + 6); ctx.restore()
    return f
def P_flask():
    def f(ctx):
        rrect(ctx, -16, -84, 32, 14, 4)
        ctx.move_to(-12, -70); ctx.line_to(-12, -26)
        ctx.curve_to(-66, -6, -66, 80, 0, 80); ctx.curve_to(66, 80, 66, -6, 12, -26)
        ctx.line_to(12, -70); ctx.close_path()
    return f
def P_flask_liquid():
    def f(ctx):
        ctx.move_to(-50, 20); ctx.curve_to(-20, 8, 20, 32, 50, 20)
        ctx.curve_to(52, 60, 30, 72, 0, 72); ctx.curve_to(-30, 72, -52, 60, -50, 20); ctx.close_path()
    return f
def P_arch():
    def f(ctx):
        ctx.move_to(-64, 84); ctx.line_to(-64, -10); ctx.curve_to(-64, -96, 64, -96, 64, -10)
        ctx.line_to(64, 84); ctx.close_path()
    return f
def P_arch_inner():
    def f(ctx):
        ctx.move_to(-40, 84); ctx.line_to(-40, -6); ctx.curve_to(-40, -64, 40, -64, 40, -6)
        ctx.line_to(40, 84); ctx.close_path()
    return f
def P_swirl_wind():
    def f(ctx):
        for (y, l, r) in ((-40, 120, 26), (0, 150, 30), (40, 110, 22)):
            ctx.move_to(-l / 2, y); ctx.line_to(l / 2 - r, y)
            ctx.arc(l / 2 - r, y - r, r, math.pi / 2, math.pi / 2 + 1.6 * math.pi)
    return f
def P_rune():
    def f(ctx):
        ctx.move_to(-28, 84); ctx.line_to(-28, -84)
        ctx.line_to(30, -46); ctx.line_to(-28, -8); ctx.line_to(40, 84)
    return f
def P_counter():
    def f(ctx):
        ctx.new_sub_path(); ctx.arc(0, 0, 60, math.radians(200), math.radians(340))
        ctx.new_sub_path(); ctx.arc(0, 0, 60, math.radians(20), math.radians(160))
    return f
def P_counter_heads():
    def f(ctx):
        for ang in (math.radians(340), math.radians(160)):
            x, y = 60 * math.cos(ang), 60 * math.sin(ang)
            t = ang + math.pi / 2
            ctx.save(); ctx.translate(x, y); ctx.rotate(t)
            poly(ctx, [(0, -26), (24, 8), (-24, 8)]); ctx.restore()
    return f
def P_bubbles():
    def f(ctx):
        for x, y, r in ((-26, 30, 34), (34, -18, 24), (-6, -58, 16), (40, 50, 12)):
            ctx.new_sub_path(); ctx.arc(x, y, r, 0, 2 * math.pi)
    return f
def P_halo(cy=-62, rx=54, ry=16):
    def f(ctx):
        ctx.new_sub_path(); ctx.save(); ctx.translate(0, cy); ctx.scale(1, ry / rx)
        ctx.arc(0, 0, rx, 0, 2 * math.pi); ctx.restore()
    return f
def P_badge():
    return P_shield(0.34, 52, 50)

# ------------------------------------------------------------- render
def tema(base):
    b = hexc(base)
    return dict(base=b, claro=mix(b, WHITE, 0.72), medio=mix(b, WHITE, 0.25), oscuro=mix(b, BLACK, 0.82),
                glow=mix(b, WHITE, 0.35))

def capa():
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, S, S); return s, cairo.Context(s)

def a_pil(surf):
    buf = bytes(surf.get_data())
    im = Image.frombuffer("RGBA", (S, S), buf, "raw", "BGRA", 0, 1)
    return im.copy()

def grad_simbolo(t, color=None):
    c = tema(color) if color else t
    g = cairo.LinearGradient(0, -90, 0, 90)
    g.add_color_stop_rgb(0, *mix(c['claro'], WHITE, 0.3))
    g.add_color_stop_rgb(0.45, *c['claro'])
    g.add_color_stop_rgb(1, *c['base'])
    return g

def dibujar_partes(ctx, partes, t, contorno=True):
    for parte in partes:
        fn, modo = parte[0], parte[1]
        color = parte[2] if len(parte) > 2 else None
        ctx.save(); ctx.translate(C, C); ctx.scale(ESCALA, ESCALA)
        ctx.new_path(); fn(ctx)
        ctx.set_line_join(cairo.LINE_JOIN_ROUND); ctx.set_line_cap(cairo.LINE_CAP_ROUND)
        if modo == 'fill':
            ctx.set_fill_rule(cairo.FILL_RULE_EVEN_ODD)
            if contorno:
                ctx.set_source_rgba(0.04, 0.03, 0.05, 0.95); ctx.set_line_width(11); ctx.stroke_preserve()
            ctx.set_source(grad_simbolo(t, color)); ctx.fill_preserve()
            # Volumen: luz arriba a la izquierda, sombra abajo a la derecha.
            ctx.save(); ctx.clip_preserve()
            b = cairo.LinearGradient(-80, -80, 80, 80)
            b.add_color_stop_rgba(0, 1, 1, 1, 0.42); b.add_color_stop_rgba(0.45, 1, 1, 1, 0.0)
            b.add_color_stop_rgba(0.55, 0, 0, 0, 0.0); b.add_color_stop_rgba(1, 0, 0, 0, 0.42)
            ctx.set_source(b); ctx.paint(); ctx.restore()
            ctx.set_source_rgba(1, 1, 1, 0.5); ctx.set_line_width(2.5); ctx.stroke()
        elif modo == 'hole':
            ctx.set_source_rgba(0.05, 0.03, 0.06, 0.95); ctx.fill()
        elif modo == 'line':
            ctx.set_source_rgba(0.1, 0.06, 0.1, 0.55); ctx.set_line_width(4); ctx.stroke()
        else:
            w = modo[1]
            if contorno:
                ctx.set_source_rgba(0.04, 0.03, 0.05, 0.95); ctx.set_line_width(w + 11); ctx.stroke_preserve()
            ctx.set_source(grad_simbolo(t, color)); ctx.set_line_width(w); ctx.stroke()
        ctx.restore()

METALES = {
    1: ('#e8eef8', '#8a94a8', '#3a4050'),
    2: ('#d8ecff', '#5b8ed6', '#1d3360'),
    3: ('#f2dcff', '#9a5fd6', '#3e1d60'),
    4: ('#fff4c0', '#d9a430', '#5a3a00'),
    5: ('#e0fff8', '#3fb8b0', '#104a48'),
}

def icono(spec):
    t = tema(spec['color'])
    cat = spec['cat']
    # Fondo
    bg, ctx = capa()
    rrect(ctx, 6, 6, S - 12, S - 12, 34); ctx.clip()
    g = cairo.RadialGradient(C, C * 0.92, 10, C, C, S * 0.72)
    g.add_color_stop_rgb(0, *mix(t['base'], BLACK, 0.25))
    g.add_color_stop_rgb(0.55, *mix(t['base'], BLACK, 0.62))
    g.add_color_stop_rgb(1, *mix(t['base'], BLACK, 0.9))
    ctx.set_source(g); ctx.paint()
    # Anillo de runas
    ctx.save(); ctx.translate(C, C)
    ctx.set_source_rgba(*t['claro'], 0.16); ctx.set_line_width(3)
    ctx.arc(0, 0, 104, 0, 2 * math.pi); ctx.stroke()
    ctx.arc(0, 0, 92, 0, 2 * math.pi); ctx.stroke()
    for i in range(24):
        ctx.save(); ctx.rotate(i * math.pi / 12)
        ctx.move_to(0, -94); ctx.line_to(0, -102 if i % 2 else -100)
        if i % 3 == 0:
            ctx.move_to(-4, -97); ctx.line_to(4, -97)
        ctx.stroke(); ctx.restore()
    ctx.restore()
    # Rayos para auras y legendarias
    if cat >= 2 and cat != 5 or spec.get('rayos'):
        ctx.save(); ctx.translate(C, C)
        n = 16 if cat == 4 else 10
        for i in range(n):
            a = i * 2 * math.pi / n
            w = math.pi / n * 0.5
            g2 = cairo.RadialGradient(0, 0, 10, 0, 0, 120)
            g2.add_color_stop_rgba(0, *t['claro'], 0.38 if cat == 4 else 0.22)
            g2.add_color_stop_rgba(1, *t['claro'], 0)
            ctx.set_source(g2)
            poly(ctx, [(0, 0), (130 * math.cos(a - w), 130 * math.sin(a - w)), (130 * math.cos(a + w), 130 * math.sin(a + w))])
            ctx.fill()
        ctx.restore()
    fondo = a_pil(bg)
    # Símbolo
    sim, sctx = capa()
    dibujar_partes(sctx, spec['partes'], t)
    simbolo = a_pil(sim)
    # Brillo exterior
    a0 = simbolo.split()[3]
    alfa = a0.filter(ImageFilter.GaussianBlur(12))
    gl = Image.new("RGBA", (S, S), tuple(int(v * 255) for v in t['glow']) + (0,))
    gl.putalpha(alfa.point(lambda v: int(min(255, v * 1.6))))
    sombra = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sa = a0.filter(ImageFilter.GaussianBlur(6)).point(lambda v: int(v * 0.75))
    sombra.paste(Image.new("RGBA", (S, S), (0, 0, 0, 255)), (5, 8), sa)
    img = Image.alpha_composite(fondo, gl)
    img = Image.alpha_composite(img, sombra)
    img = Image.alpha_composite(img, simbolo)
    # Brillo de vidrio y marco
    fr, fctx = capa()
    fctx.save(); rrect(fctx, 16, 16, S - 32, S - 32, 26); fctx.clip()
    g3 = cairo.LinearGradient(0, 0, 0, S)
    g3.add_color_stop_rgba(0, 1, 1, 1, 0.22); g3.add_color_stop_rgba(0.42, 1, 1, 1, 0.04); g3.add_color_stop_rgba(0.43, 1, 1, 1, 0)
    fctx.set_source(g3); fctx.paint()
    v = cairo.RadialGradient(C, C, S * 0.35, C, C, S * 0.62)
    v.add_color_stop_rgba(0, 0, 0, 0, 0); v.add_color_stop_rgba(1, 0, 0, 0, 0.45)
    fctx.set_source(v); fctx.paint(); fctx.restore()
    claro, medio, oscuro = (hexc(x) for x in METALES[cat])
    m = cairo.LinearGradient(0, 0, S, S)
    m.add_color_stop_rgb(0, *claro); m.add_color_stop_rgb(0.35, *medio); m.add_color_stop_rgb(0.5, *claro)
    m.add_color_stop_rgb(0.7, *medio); m.add_color_stop_rgb(1, *oscuro)
    fctx.set_source_rgba(0, 0, 0, 0.9); fctx.set_line_width(16); rrect(fctx, 12, 12, S - 24, S - 24, 30); fctx.stroke()
    fctx.set_source(m); fctx.set_line_width(10); rrect(fctx, 12, 12, S - 24, S - 24, 30); fctx.stroke()
    fctx.set_source_rgba(1, 1, 1, 0.45); fctx.set_line_width(2); rrect(fctx, 8, 8, S - 16, S - 16, 34); fctx.stroke()
    fctx.set_source_rgba(0, 0, 0, 0.7); fctx.set_line_width(3); rrect(fctx, 19, 19, S - 38, S - 38, 24); fctx.stroke()
    # Remaches en las esquinas (legendarias: gemas)
    for x, y in ((24, 24), (S - 24, 24), (24, S - 24), (S - 24, S - 24)):
        r = 9 if cat == 4 else 6
        gg = cairo.RadialGradient(x - 2, y - 3, 1, x, y, r)
        if cat == 4:
            gg.add_color_stop_rgb(0, *mix(t['claro'], WHITE, 0.6)); gg.add_color_stop_rgb(1, *t['base'])
        else:
            gg.add_color_stop_rgb(0, *claro); gg.add_color_stop_rgb(1, *oscuro)
        fctx.set_source(gg); fctx.arc(x, y, r, 0, 2 * math.pi); fctx.fill()
        fctx.set_source_rgba(0, 0, 0, 0.8); fctx.set_line_width(2); fctx.arc(x, y, r, 0, 2 * math.pi); fctx.stroke()
    img = Image.alpha_composite(img, a_pil(fr))
    # Recorte redondeado final
    mk, mctx = capa(); rrect(mctx, 4, 4, S - 8, S - 8, 36); mctx.set_source_rgb(1, 1, 1); mctx.fill()
    mascara = a_pil(mk).split()[3]
    img.putalpha(ImageChops.multiply(img.split()[3], mascara))
    return img

if __name__ == "__main__":
    from catalogo import ICONOS
    os.makedirs(OUT, exist_ok=True)
    tam = 64
    hojas = []
    for spec in ICONOS:
        img = icono(spec)
        chico = img.resize((tam, tam), Image.LANCZOS)
        chico.save(os.path.join(OUT, f"{spec['id']}.png"))
        hojas.append((spec, img.resize((128, 128), Image.LANCZOS), chico))
    cols = 8
    filas = (len(hojas) + cols - 1) // cols
    atlas = Image.new("RGBA", (cols * tam, filas * tam), (0, 0, 0, 0))
    hoja = Image.new("RGBA", (cols * 140 + 10, filas * 140 + 10), (22, 22, 28, 255))
    for i, (spec, grande, chico) in enumerate(hojas):
        atlas.paste(chico, ((i % cols) * tam, (i // cols) * tam))
        hoja.alpha_composite(grande, (10 + (i % cols) * 140, 10 + (i // cols) * 140))
    atlas.save(os.path.join(OUT, "atlas-64.png"))
    hoja.save(os.path.join(OUT, "muestra.png"))
    print(len(hojas), "iconos")
