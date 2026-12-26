"""Qué dibuja cada ícono del Profeta: color de tema, categoría y partes."""
import math
from render import *

ROJO = '#e0432f'; ORO = '#e8b13a'; AZUL = '#3b8fe8'; VIOLETA = '#9a55e6'; VERDE = '#3fc46a'
CIAN = '#2fc8d8'; GRIS = '#9aa4b8'; NARANJA = '#f07a22'; OSCURO = '#7a4fd0'; BLANCO = '#d8e2f0'
ROSA = '#e8558f'; AGUA = '#2f7fe8'; TIERRA = '#b0803a'

F = 'fill'
def S(w): return ('stroke', w)

def espadas_cruzadas(esc=0.95):
    return [(P_sword(-0.66, esc, -6, 4), F), (P_sword(0.66, esc, 6, 4), F)]
def badge():
    return [(P_shield(0.36, 52, 52), F, '#c8d0de')]

def i(id, color, cat, partes, **kw):
    d = dict(id=id, color=color, cat=cat, partes=partes); d.update(kw); return d

ICONOS = [
    i('PROFETA_001', AZUL, 1, [(P_rune(), S(16)), (P_star(4, 30, 8, 46, -56), F, '#bfe6ff')]),
    i('PROFETA_002', ROJO, 1, [(P_sword(0.0, 1.05), F)]),
    i('PROFETA_003', VIOLETA, 1, [(P_star(4, 84, 22), F), (P_star(4, 26, 7, 54, -54), F), (P_star(4, 20, 6, -56, 50), F)]),
    i('PROFETA_004', GRIS, 1, [(P_shield(), F), (P_shield_inner(), 'line')]),
    i('PROFETA_005', AZUL, 1, [(P_shield(), F), (P_star(6, 34, 14, 0, -2), F, '#d8b4ff')]),
    i('PROFETA_006', CIAN, 1, [(P_wing(1, 1.05, 0, 0), F)]),
    i('PROFETA_007', ORO, 1, [(P_crosshair_ring(), S(13)), (P_circle(12), F)]),
    i('PROFETA_008', VERDE, 1, [(P_heart(), F), (P_plus(0.42, 0, -4), F, '#e9ffe9')]),
    i('PROFETA_009', ORO, 2, [(P_ring(86), S(7)), (P_sword(0.0, 0.92), F, '#ff6a4a')]),
    i('PROFETA_010', ORO, 2, [(P_ring(86), S(7)), (P_shield(0.86), F, '#c8d0de')]),
    i('PROFETA_011', VIOLETA, 2, [(P_sunrays(12, 34, 86), F), (P_circle(30), F, '#ffe9a0')]),
    i('PROFETA_012', CIAN, 2, [(P_chevrons(), F)]),
    i('PROFETA_013', AZUL, 2, [(P_ring(80), S(7)), (P_crystal(0.78), F), (P_crystal_facets(0.78), 'line')]),
    i('PROFETA_014', CIAN, 2, [(P_circle(28, -40, -40), F, '#ff6a3a'), (P_circle(28, 40, -40), F, '#3a9aff'),
                               (P_circle(28, -40, 40), F, '#8be05a'), (P_circle(28, 40, 40), F, '#c8a060')]),
    i('PROFETA_015', ROJO, 2, espadas_cruzadas()),
    i('PROFETA_016', VIOLETA, 2, [(P_crystal(0.9), F), (P_crystal_facets(0.9), 'line'), (P_star(4, 24, 7, 58, -50), F, '#ffffff')]),
    i('PROFETA_017', ROJO, 3, espadas_cruzadas(0.8) + [(P_crown(0.48, 0, -66), F, ORO)]),
    i('PROFETA_018', VIOLETA, 3, [(P_crystal(0.74, 0, 14), F), (P_crystal_facets(0.74, 0, 14), 'line'), (P_crown(0.5, 0, -64), F, ORO)]),
    i('PROFETA_019', GRIS, 3, [(P_shield(1.02), F), (P_infinity(), S(9), ORO)]),
    i('PROFETA_020', VERDE, 3, [(P_petals(6, 80, 28), F), (P_circle(20), F, '#fff2a0')]),
    i('PROFETA_021', ORO, 3, [(P_sunrays(16, 46, 90), F), (P_drop(0.5, 0, 0), F, '#bfe8ff')]),
    i('PROFETA_022', ORO, 3, [(P_halo(-74, 50, 14), S(9), '#fff4b0'), (P_sword(0.0, 0.92, 0, 8), F, '#ffe6a0')]),
    i('PROFETA_023', VERDE, 3, [(P_ankh(), S(20))]),
    i('PROFETA_024', VIOLETA, 3, [(P_eye(), F, '#e9e0ff'), (P_circle(30), F), (P_circle(12), 'hole')]),
    i('PROFETA_025', ORO, 4, [(P_sunrays(20, 50, 96), F), (P_star(5, 54, 24), F, '#fff6c8')]),
    i('PROFETA_026', ROJO, 4, [(P_crown(0.95, 0, 4), F, ORO), (P_crown_gems(0.95, 0, 4), F, '#ff4a4a')]),
    i('PROFETA_027', GRIS, 4, [(P_wing(1, 0.9, 30, -6), F, '#f4f8ff'), (P_wing(-1, 0.9, -30, -6), F, '#f4f8ff'), (P_shield(0.62, 0, 10), F, ORO)]),
    i('PROFETA_028', AZUL, 4, [(P_sunrays(12, 44, 92), F, '#a0d8ff'), (P_crystal(0.6), F), (P_crystal_facets(0.6), 'line')]),
    i('PROFETA_029', VIOLETA, 4, [(P_infinity(), S(20))]),
    i('PROFETA_030', ORO, 4, [(P_halo(-80, 60, 14), S(8), '#fff4b0'), (P_crown(0.95, 0, 12), F), (P_crown_gems(0.95, 0, 12), F, '#5ad0ff')]),
    # V · Bendiciones de 10 min
    i('PROFETA_031', ROJO, 5, [(P_sword(0.0, 1.05), F), (P_flame_core(0.9, 0, 30), F, '#ffb040')]),
    i('PROFETA_032', GRIS, 5, [(P_shield(), F), (P_shield_inner(), 'line')]),
    i('PROFETA_033', CIAN, 5, [(P_wing(1, 0.95, -6, 0), F), (P_swirl_wind(), S(8), '#e0ffff')]),
    i('PROFETA_034', AZUL, 5, [(P_spiral(2.2, 72), S(12))]),
    i('PROFETA_035', ROJO, 5, [(P_crosshair_ring(), S(13)), (P_star(4, 20, 6), F, '#ffd0c0')]),
    i('PROFETA_036', VIOLETA, 5, [(P_shield(), F), (P_spiral(1.8, 40), S(8), '#f2e6ff')]),
    i('PROFETA_037', CIAN, 5, [(P_bubbles(), S(9))]),
    i('PROFETA_038', VERDE, 5, [(P_leaf(-0.5, 110, 42, -14, 6), F), (P_plus(0.5, 36, -40), F, '#e9ffe9')]),
    i('PROFETA_039', AGUA, 5, [(P_drop(0.92), F)] + badge()),
    i('PROFETA_040', VIOLETA, 5, [(P_star(8, 72, 26), F), (P_circle(18), F, '#ffffff')]),
    i('PROFETA_041', ORO, 5, [(P_bolt(1.0), F)]),
    i('PROFETA_042', OSCURO, 5, [(P_skull(), F, '#e8e0f0'), (P_skull_holes(), 'hole')]),
    i('PROFETA_043', ORO, 5, [(P_crosshair_ring(), S(10)), (P_star(4, 40, 10), F)]),
    i('PROFETA_044', ROJO, 5, [(P_heart(1.05), F)]),
    i('PROFETA_045', AZUL, 5, [(P_crystal(1.0), F), (P_crystal_facets(1.0), 'line')]),
    i('PROFETA_046', ROJO, 5, [(P_flame(1.0), F, NARANJA), (P_flame_core(1.0), F, '#ffe060')]),
    i('PROFETA_047', VIOLETA, 5, [(P_circle(74), F), (P_ring(50), S(5), '#f0e0ff'), (P_circle(18, -26, -28), F, '#ffffff')]),
    i('PROFETA_048', VERDE, 5, [(P_leaf(0.6, 150, 34), F), (P_feather_spine(0.6, 150), 'line')]),
    i('PROFETA_049', ROJO, 5, [(P_drop(0.9), F, '#d02a2a'), (P_plus(0.42, 0, 26), F, '#ffe0e0')]),
    i('PROFETA_050', VERDE, 5, [(P_cross(1.0), F), (P_circle(16), F, '#ffffff')]),
    i('PROFETA_051', ORO, 5, [(P_arch(), F), (P_arch_inner(), F, '#6ab8ff'), (P_spiral(1.6, 26), S(5), '#ffffff')]),
    i('PROFETA_052', NARANJA, 5, [(P_flame(0.92), F), (P_flame_core(0.92), F, '#ffe060')] + badge()),
    i('PROFETA_053', CIAN, 5, [(P_swirl_wind(), S(14))] + badge()),
    i('PROFETA_054', VERDE, 5, [(P_flask(), F, '#c8f0d0'), (P_flask_liquid(), F)] + badge()),
    i('PROFETA_055', GRIS, 5, [(P_bolt(0.92), F, '#ffe060')] + badge()),
    i('PROFETA_056', ORO, 5, [(P_halo(-74, 50, 14), S(9), '#fff4b0'), (P_sword(0.0, 0.92, 0, 8), F, '#fff4d0'), (P_cross(0.24, 0, 54), F, ORO)]),
    i('PROFETA_057', ORO, 5, [(P_sword(0.0, 1.05), F, '#ffd060'), (P_star(4, 22, 6, 52, -56), F, '#ffffff')], rayos=True),
    i('PROFETA_058', ORO, 5, [(P_shield(1.0), F, '#ffd060'), (P_shield_inner(), 'line')], rayos=True),
    i('PROFETA_059', CIAN, 5, [(P_ring(78), S(6)), (P_circle(24, 0, -52), F, '#ff6a3a'), (P_circle(24, 52, 0), F, '#3a9aff'),
                               (P_circle(24, 0, 52), F, '#c8a060'), (P_circle(24, -52, 0), F, '#8be0e0')]),
    i('PROFETA_060', VIOLETA, 5, [(P_hexagram(), S(10)), (P_circle(16), F, '#ffffff')]),
    i('PROFETA_061', ORO, 5, [(P_halo(-50, 62, 18), S(11), '#fff4b0'), (P_wing(1, 0.8, 26, 20), F, '#f4f8ff'), (P_wing(-1, 0.8, -26, 20), F, '#f4f8ff')]),
    i('PROFETA_062', ROJO, 5, [(P_counter(), S(14)), (P_counter_heads(), F), (P_star(4, 26, 8), F, '#ffe0a0')]),
]
