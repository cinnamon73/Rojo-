"""
The three classes that came after the first four: the Jester, the Blood Knight and the Zealot.

blender_classes.py builds them with the rest; there is nothing to run here. The Jester and the
Blood Knight are blocks, like the others. The Zealot is curved sheets of metal with the sun's
own head out of SunMeshData, built at his own size in joints of his own (TALL) and then brought
down to everyone else's height, with fewer triangles: see zealot() and light().
"""
import bpy, bmesh, math, os, re, base64, random
import numpy as np
from mathutils import Matrix
from mathutils.bvhtree import BVHTree
import blender_classes as bc, blender_goblin as g
from blender_classes import *
from blender_classes import on, at, upper, fore, hands, legs, boots, tuft, ringed, plate, pouch
T = Matrix.Translation
SRC = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "src", "server", "SunMeshData")

INK, INK_L, INK_D, ASH, ASH_L = rgb(40, 36, 66), rgb(70, 62, 108), rgb(24, 20, 42), rgb(84, 74, 112), rgb(124, 112, 156)
ROCK, ROCK_L, ROCK_D, EMBER = rgb(150, 26, 24), rgb(206, 48, 34), rgb(92, 16, 26), rgb(255, 128, 20)
MOON, MOON_L, MOON_D = rgb(206, 204, 220), rgb(246, 244, 250), rgb(146, 144, 172)
BLACK, BLACK_L, BLACK_D, CRIM, CRIM_L, CRIM_D = rgb(44, 42, 54), rgb(84, 82, 102), rgb(26, 24, 32), rgb(158, 22, 34), rgb(212, 46, 50), rgb(96, 12, 26)
PINK, PINK_L, PINK_D, PLUM, PLUM_L, PORC, PORC_D = rgb(206, 40, 112), rgb(244, 92, 156), rgb(140, 22, 80), rgb(46, 32, 62), rgb(80, 58, 104), rgb(250, 242, 232), rgb(206, 190, 186)
IVORY, IVORY_L, IVORY_D, TURQ, TURQ_L, BRONZE = rgb(226, 206, 168), rgb(250, 236, 204), rgb(176, 148, 112), rgb(28, 138, 146), rgb(70, 190, 186), rgb(176, 112, 44)
WINE, WINE_L, WINE_D, SILV, SILV_L = rgb(140, 18, 38), rgb(200, 44, 60), rgb(84, 10, 28), rgb(168, 170, 188), rgb(224, 226, 238)
IRON_, IRON_L, IRON_D, CLOTH, CLOTH_L = rgb(112, 112, 126), rgb(168, 168, 180), rgb(66, 64, 78), rgb(222, 214, 204), rgb(246, 240, 232)


def ragged(pts_top, pts_low, lows, col, top, thick=.1, y=-1):
    """A torn hanging cloth: points along the top and along the hem, and how low each strip ends."""
    for i in range(len(pts_top) - 1):
        a, b, c, d = V(pts_top[i]), V(pts_top[i + 1]), V(pts_low[i]), V(pts_low[i + 1]); e = V((0, thick, 0)); mid = (c + d) / 2
        hull([a, b, c, d, a + e, b + e, c + e, d + e, V((mid.x + (.07 if i % 2 else -.07), mid.y, lows[i])), V((mid.x + (.07 if i % 2 else -.07), mid.y + thick * .7, lows[i]))], col, .022, None, top)


def horn(path, col, tip):
    for i in range(len(path) - 1): (p, w), (q, w2) = path[i], path[i + 1]; bar(p, q, w, w, tip if i > len(path) - 3 else col, .03, (0, 1, 0), w2, w2)


def moon_faces():
    """The evil moon itself, from its own file, with eyes of fewer faces."""
    src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "blender_moon.py"), encoding="utf8").read(); cut = src.index("args = sys.argv"); src = src[:cut].replace("s, f = ball(6); f = f[s", "s, f = ball(5); f = f[s").replace("s, f = ball(5); t = s[f]; m", "s, f = ball(4); t = s[f]; m")
    ns = {"__name__": "moon"}; exec(compile(src, "moon", "exec"), ns); out = []
    for name, rows in ns["parts"].items():
        for tri, col in rows:
            for t, c in zip(tri, col):
                p = [V((float(x), float(y), float(z))) for x, y, z in t]; n = (p[1] - p[0]).cross(p[2] - p[0])
                if n.length > 1e-9: out.append((p, n.normalized(), [tuple(float(k) for k in q) for q in c]))
    return out


def bell(p, r=.17):
    m = T(p); stack([(-r, r * .5, r * .5, -r * .5, r * .2), (-r * .3, r, r, -r, r * .42), (r * .4, r, r, -r, r * .42), (r, r * .5, r * .5, -r * .5, r * .2)], GOLD, r * .16, m, GOLD_L); hull([m @ V((a * r * .9, y, z)) for a in (-1, 1) for y in (r * .6, r * 1.06) for z in (-r * .5, -r * .3)], DARK, 0)


def jester():
    two = {-1: (PINK, PINK_L), 1: (PLUM, PLUM_L)}                                                                              # each half of him the other way round
    for s, n in SIDES:
        c, t = two[s]; d, u = two[-s]; a, b, f = at(n + "UpperLeg"), at(n + "LowerLeg"), at(n + "Foot"); x = s * .47
        on(n + "UpperLeg"); bar(a + V((0, 0, .1)), b + V((0, 0, -.06)), .74, .8, c, .1, (0, 1, 0), .84, .9)
        for k in (-1, 0, 1): hull([(x + k * .3 + i * .1, .42 - abs(k) * .05 + y, z) for i in (-1, 1) for y in (0, .06) for z in (1.3, 1.84)], d, .02, None, u)                                            # slashes in the breeches
        box((x, 0, 1.12), (.78, .84, .13), GOLD, .035); 
        on(n + "LowerLeg"); bar(b + V((0, 0, .06)), f, .5, .54, d, .06, (0, 1, 0), .42, .46)
        for z in (.94, .72, .5): box((x, 0, z), (.55 - (1 - z) * .08, .59 - (1 - z) * .08, .1), c, .02)
        on(n + "Foot"); box((x, .14, .06), (.6, 1.1, .12), DARK, .03); hull([(x + i * .28, y, z) for i in (-1, 1) for y, z in ((-.34, .1), (-.3, .48), (.3, .46), (.64, .1), (.56, .3))], c, .07, None, t)
        hull([(x + i * w, y, z) for i in (-1, 1) for w, y, z in ((.2, .54, .1), (.2, .54, .32), (.14, .92, .16), (.13, .88, .36))], c, .04, None, t); hull([(x + i * w, y, z) for i in (-1, 1) for w, y, z in ((.13, .84, .16), (.13, .86, .34), (.07, 1.08, .46), (.07, .94, .52))], c, .03, None, t); bell((x, 1.02, .64), .13)
        q = [(x + math.sin(math.tau * i / 8) * .4, math.cos(math.tau * i / 8) * .42, .46) for i in range(8)]                                                                                                      # cuffs in points
        for i in range(8): j = (i + 1) % 8; hull([q[i], q[j], (q[i][0], q[i][1], .56), (q[j][0], q[j][1], .56), ((q[i][0] + q[j][0]) / 2 + (q[i][0] - x) * .2, (q[i][1] + q[j][1]) * .56, .3)], PORC, .01) if i not in (0, 7) else None
    on("LowerTorso")
    for s in (-1, 1): hull([(s * x, y, z) for x, y, z in ((.0, .64, 2.12), (.0, -.6, 2.12), (.9, .5, 2.12), (.9, -.48, 2.12), (.0, .66, 1.62), (.0, -.64, 1.62), (.88, .52, 1.62), (.88, -.5, 1.62))], two[-s][0], .05, None, two[-s][1])
    for i in range(8):                                                                                                       # a skirt of points, each with a bell
        a = math.radians(-157.5 + i * 45); e = math.radians(21); p = lambda q, r, z: (math.sin(q) * r, math.cos(q) * r * .78, z); c, t = two[-1 if i % 2 else 1]
        hull([p(a + k * e, r, z) for k in (-1, 1) for r, z in ((.94, 2.14), (.84, 2.14), (1.12, 1.74), (1.02, 1.74))] + [p(a, 1.26, 1.36), p(a, 1.18, 1.36)], c, .025, None, t); bell(p(a, 1.27, 1.3), .1)
    stack([(2.04, .97, .73, -.7, .32), (2.26, .97, .73, -.7, .32)], GOLD, .04, top=GOLD_L)
    on("UpperTorso")
    for s in (-1, 1): hull([(s * x, y, z) for x, y, z in ((0, .6, 2.14), (0, -.58, 2.14), (.8, .48, 2.14), (.8, -.46, 2.14), (0, .72, 2.7), (0, -.64, 2.7), (.94, .5, 2.72), (.94, -.48, 2.72), (0, .6, 3.2), (0, -.6, 3.2), (.9, .36, 3.22), (.9, -.38, 3.22), (.3, .36, 3.46), (.3, -.38, 3.46))], two[s][0], .05, None, two[s][1])
    for x, z, k in ((-.3, 2.98, 1), (.3, 2.98, -1), (-.3, 2.5, 1), (.3, 2.5, -1), (-.62, 2.74, 1), (.62, 2.74, -1)): y = .73 - abs(x) * .22 - (.05 if z > 2.9 else 0); hull([(x + a * .15, y + d, z + b * .22) for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1)) for d in (-.12, .05)], two[k][0] if abs(x) < .5 else PORC, .012, None, two[k][1] if abs(x) < .5 else None)
    for z in (2.42, 2.74, 3.02): bell((0, .76, z), .085)
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.3, -.6, 3.1), (.5, -.62, 2.3), (.26, -.74, 3.0), (.44, -.78, 2.36))], PLUM, .04, None, PLUM_L)
    n = 16; el = lambda i, r, z: (math.sin(math.tau * i / n) * r, math.cos(math.tau * i / n) * r * .86, z)                                                  # a ruff in two layers
    for r1, z0, z1, off in ((1.34, 3.4, 3.24, 0), (1.12, 3.58, 3.5, .5)):
        for i in range(n): a, b = i + off, i + 1 + off; w = .09 * (1 if i % 2 else -1); hull([el(a, .5, z0), el(b, .5, z0), el(a, .5, z0 - .1), el(b, .5, z0 - .1), el(a, r1, z1 + w), el(b, r1, z1 - w), el(a, r1, z1 + w - .09), el(b, r1, z1 - w - .09)], PORC if i % 2 else PORC_D, .012, None, WHITE)
    for s, n_ in SIDES:
        c, t = two[-s]; d, u = two[s]; a, b, h = at(n_ + "UpperArm"), at(n_ + "LowerArm"), at(n_ + "Hand")
        on(n_ + "UpperArm"); m = T(a.lerp(b, .36)); stack([(-.34, .32, .34, -.34, .14), (-.06, .5, .52, -.52, .22), (.22, .48, .5, -.5, .22), (.44, .26, .3, -.3, .12)], c, .05, m, t)
        for k in range(-1, 2): hull([m @ V((s * (.4 + .1 * (k == 0)) + i * .02, k * .24 + y, z)) for i in (-3, 3) for y in (-.06, .06) for z in (-.16, .28)], d, .02, None, u)
        bar(a.lerp(b, .72), b + V((0, 0, -.04)), .46, .5, c, .05); 
        on(n_ + "LowerArm"); bar(b + V((0, 0, .1)), h, .42, .44, d, .05, (0, 1, 0), .44, .46)
        for q in (.2, .5): box(b.lerp(h, q), (.5, .52, .1), c, .02)
        for i in range(8):
            e = [math.tau * (i + k) / 8 for k in (0, 1)]; w = .05 if i % 2 else -.05; hull([h + V((math.sin(q) * r, math.cos(q) * r, z)) for q, l in zip(e, (w, -w)) for r, z in ((.2, .18), (.2, .1), (.46, .1 + l), (.46, .03 + l))], PORC if i % 2 else PORC_D, .01, None, WHITE)
    hands(PORC_D, PORC)
    # the mask: porcelain, split down one side, with a smile painted far too wide
    on("Head", T((0, 0, .1)))
    stack([(3.42, .6, .3, -.6, .28), (3.8, .92, .4, -.84, .36), (4.6, .98, .4, -.9, .4), (5.0, .8, .4, -.76, .34)], INK_D, .06)
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.16, .98, 3.36), (.1, .7, 3.34), (.62, .8, 3.6), (.9, .5, 4.0), (.96, .44, 4.6), (.8, .5, 5.02), (.3, .82, 5.1), (.62, .86, 4.4), (.3, 1.0, 4.5), (.34, 1.02, 3.8), (.78, .3, 4.9), (.86, .3, 4.0))], PORC, .06, None, WHITE)
    eye = lambda s, k: T((s * .4, .93, 4.34)) @ R(6, 0, s * -14) @ Matrix.Scale(k, 4)
    for s, k in ((-1, 1.16), (1, .9)):
        m = eye(s, k); plate(m, .29, -.1, .03, PINK if s < 0 else PLUM, 10, .01, .96); plate(m, .23, -.08, .05, INK_D, 10, .005)
        hull([m @ V((a * .1, y, z)) for a in (-1, 1) for y in (-.08, .03) for z in (.2,)] + [m @ V((0, y, .62)) for y in (-.14, -.03)], PINK if s < 0 else PLUM, .01); hull([m @ V((a * .09, y, z)) for a in (-1, 1) for y in (-.08, .035) for z in (-.22,)] + [m @ V((0, y, -.64)) for y in (-.0, .09)], PINK if s < 0 else PLUM, .01)
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.07, .96, 4.34), (.15, .96, 4.0), (.1, 1.2, 4.04), (.13, 1.08, 3.98), (.03, 1.28, 4.12))], PORC, .03, None, WHITE)
    grin = [(-.7, .72, 4.06), (-.5, .93, 3.8), (-.22, 1.035, 3.68), (0, 1.06, 3.65), (.22, 1.035, 3.68), (.5, .93, 3.8), (.7, .72, 4.06)]
    for i in range(6): p, q = V(grin[i]), V(grin[i + 1]); w = (.06, .2, .27, .27, .2, .06); w2 = (.2, .27, .27, .27, .2, .06)[i]; w1 = (.05, .2, .27, .27, .27, .2)[i]; bar(p, q, w1, .12, INK_D, .01, (0, 1, 0), w2, .12)
    for i in range(1, 5):
        for t in (.12, .5, .88): p = V(grin[i]).lerp(V(grin[i + 1]), t); box(p + V((0, .045, .01)), (.1, .08, .15), BONE, .015, (0, 0, -p.x * 34), WHITE)
    # the cap: three horns, each a colour, each with a bell
    stack([(4.72, 1.08, .74, -.98, .4), (5.06, 1.04, .76, -.96, .4), (5.34, .7, .56, -.66, .28)], PLUM, .06, None, PLUM_L); [hull([(s * x, y, z) for x, y, z in ((0, -1.02, 4.9), (0, -1.14, 4.4), (0, -.98, 3.86), (0, -.7, 3.52), (.52, -1.0, 4.9), (.56, -1.06, 4.4), (.5, -.9, 3.86), (.44, -.64, 3.52), (1.02, -.5, 4.9), (1.08, -.5, 4.4), (.98, -.44, 3.86), (.76, -.34, 3.52), (1.06, .16, 4.9), (1.08, .2, 4.4), (.96, .16, 3.9), (.0, .0, 4.4))], two[s][0], .06, None, two[s][1]) for s in (-1, 1)]
    for i in range(7): x0, x1 = -1.06 + i * .303, -1.06 + (i + 1) * .303; yy = lambda x: .78 - .42 * abs(x) ** 2.2; hull([(x, yy(x) + d, z) for x in (x0, x1) for d in (0, .1) for z in (4.92, 5.1)] + [((x0 + x1) / 2, yy((x0 + x1) / 2) + d, 4.68) for d in (.03, .11)], GOLD, .015, None, GOLD_L)
    for s in (-1, 1):
        c, t = two[s]; path = [((s * .46, -.1, 5.06), .96), ((s * 1.06, -.1, 5.62), .74), ((s * 1.6, -.08, 5.62), .52), ((s * 1.94, -.04, 5.16), .3), ((s * 2.0, 0, 4.8), .12)]
        for (p, w), (q, w2) in zip(path, path[1:]): bar(p, q, w, w * .95, c, .06, (0, 1, 0), w2, w2 * .95)
        for (p, w) in path[1:3]: box(p, (w * .9, w * .88, w * .9), c, w * .2, (0, s * 30, 0), t)
        bell((s * 2.02, .02, 4.66), .2)
    path = [((0, -.3, 5.1), 1.0), ((.0, -.62, 5.84), .74), ((.06, -1.2, 6.06), .5), ((.1, -1.64, 5.72), .28), ((.12, -1.76, 5.4), .1)]
    for (p, w), (q, w2) in zip(path, path[1:]): bar(p, q, w, w * .95, PINK_D, .06, (1, 0, 0), w2, w2 * .95)
    bell((.12, -1.78, 5.26), .2)
    on("HeadGlow", T((0, 0, .1)))
    for s, k in ((-1, 1.16), (1, .9)): plate(eye(s, k) @ T((.02, 0, -.02)), .1, .03, .075, WHITE, 8, .01)
    crack = [(.62, .74, 5.02), (.5, .9, 4.84), (.66, .84, 4.7), (.56, .9, 4.56)]; low = [(.42, .965, 4.02), (.6, .87, 3.92), (.52, .87, 3.74), (.68, .745, 3.66)]
    for line in (crack,):
        for p, q in zip(line, line[1:]): bar(p, q, .05, .12, WHITE, .004, (.3, 1, 0))


def heart_tank(y=.0):
    """A glass heart on the chest, in an iron cage: how much blood he has left."""
    m = T((0, .8 + y, 2.86)); ringed(m, .32, .43, -.1, .14, SILV, 10, .02)
    for i in range(4): box(m @ (R(0, 45 + 90 * i, 0) @ V((0, .05, .42))), (.15, .24, .15), SILV_L, .03, (0, 45 + 90 * i, 0))
    for k in (-.13, .13): bar(m @ V((k, .16, -.36)), m @ V((k, .16, .36)), .055, .07, SILV, .012, (0, 1, 0))
    on("UpperTorsoGlow"); hull([m @ V((math.cos(math.tau * i / 10) * r, yy, math.sin(math.tau * i / 10) * r)) for i in range(10) for r, yy in ((.33, -.02), (.24, .13))], WHITE, .02); on("UpperTorso")


def pipe(pts, w, col, top):
    for p, q in zip(pts, pts[1:]): bar(p, q, w, w, col, w * .22, (0, 1, .2))
    for p in pts[1:-1]: box(p, (w * 1.12,) * 3, col, w * .3, (20, 20, 0), top)


def blood_lord():
    """A: an old vampire's own armour. Wine-red plate, silver edges, a helm with a bat's wings."""
    legs(BLACK_D, BLACK, .62); boots(WINE, WINE_L, SILV, sole=BLACK_D, toe=SILV, high=.98)
    for s, n in SIDES:
        x = s * .47; on(n + "LowerLeg"); hull([(x + k * q, y, z) for k in (-1, 1) for q, y, z in ((.3, .28, .5), (.34, .26, 1.0), (0, .56, .54), (0, .6, 1.02))], WINE, .035, None, WINE_L); bar((x, .6, .54), (x, .64, 1.02), .08, .07, SILV, .015, (0, 1, 0))
        hull([(x + k * q, y, z) for k in (-1, 1) for q, y, z in ((.3, .26, 1.0), (.36, .22, 1.3), (.1, .56, 1.0))] + [(x, .72, 1.18), (x, .56, 1.5)], SILV, .03, None, SILV_L)
        on(n + "UpperLeg")
        for z, k in ((1.88, 1.0), (1.64, 1.04), (1.42, 1.0)): hull([(s * q * k, y, zz) for q, y, zz in ((.3, .5, z + .16), (.92, .42, z + .16), (.98, -.4, z + .16), (.28, .62, z - .1), (.98, .54, z - .1), (1.06, -.42, z - .1))], WINE, .03, None, WINE_L); bar((s * .3 * k, .63, z - .1), (s * .99 * k, .55, z - .1), .07, .07, SILV, .012, (0, 1, 0))
    on("LowerTorso")
    stack([(1.6, .84, .6, -.58, .26), (2.1, .9, .66, -.62, .28)], BLACK_D, .05); stack([(1.98, .98, .74, -.7, .32), (2.24, .96, .74, -.7, .32)], BLACK, .04, top=BLACK_L)
    for s in (-1, 1): hull([(s * x, y, z) for x, z in ((0, 2.24), (.12, 2.18), (.46, 2.34), (.4, 2.1), (.26, 2.14), (.16, 2.0), (0, 1.94)) for y in (.77, .9)], SILV, .018, None, SILV_L)
    hull([(x, y, z) for x, z in ((-.24, 1.98), (.24, 1.98), (-.28, 1.3), (.28, 1.3), (0, 1.02)) for y in (.7, .8)], BLACK, .025, None, BLACK_L); plate(T((0, .8, 1.5)), .12, 0, .07, WINE_L, 4, .01)
    on("UpperTorso")
    stack([(2.12, .76, .56, -.54, .26), (2.5, .84, .66, -.6, .3), (3.06, 1.0, .72, -.66, .32), (3.4, .64, .46, -.48, .24)], WINE, .06, top=WINE_L)
    for s in (-1, 1):
        for z, w in ((2.24, .66), (2.42, .72)): hull([(s * x, y, zz) for x, y, zz in ((.0, .76, z + .1), (w, .56, z + .1), (.0, .82, z - .08), (w + .06, .62, z - .06))], BLACK, .025, None, BLACK_L)
        bar((s * .44, .84, 3.0), (s * .92, .58, 3.24), .09, .08, SILV, .015, (0, 1, 0)); bar((s * .4, .83, 2.66), (s * .9, .62, 2.5), .09, .08, SILV, .015, (0, 1, 0))
    heart_tank()
    pipe([(.36, .9, 3.08), (.6, .84, 3.3), (.9, .5, 3.52)], .13, WINE_D, WINE); pipe([(-.36, .9, 3.08), (-.6, .84, 3.3), (-.9, .5, 3.52)], .13, WINE_D, WINE)
    for s in (-1, 1):                                                                                                      # the collar stands up round the back of his head
        hull([(s * x, y, z) for x, y, z in ((.5, .3, 3.36), (.84, .2, 3.36), (.8, -.7, 3.3), (1.14, .34, 4.1), (1.24, .24, 4.1), (1.3, -.64, 4.46), (1.22, -.76, 4.46), (.72, -.84, 3.3))], BLACK, .03, None, BLACK_L); hull([(s * x, y, z) for x, y, z in ((.5, .28, 3.44), (.7, -.66, 3.42), (1.1, .3, 4.02), (1.18, -.62, 4.36), (.56, .24, 3.44), (1.14, .22, 4.02))], WINE_L, .01)
        hull([(s * x, y, z) for x, y, z in ((0, -.74, 3.3), (.78, -.7, 3.3), (0, -.9, 3.3), (.8, -.82, 3.3), (0, -1.0, 4.3), (1.2, -.76, 4.44), (0, -.9, 4.3), (1.14, -.68, 4.4))], BLACK, .03, None, BLACK_L)
    xs = (-1.0, -.66, -.33, 0, .33, .66, 1.0)
    for i in range(6): x0, x1 = xs[i], xs[i + 1]; k = 1.46; hull([(x0, -.84, 3.3), (x1, -.84, 3.3), (x0, -.72, 3.3), (x1, -.72, 3.3), (x0 * k, -1.3 - .1 * (i % 2), .78), (x1 * k, -1.3 - .1 * ((i + 1) % 2), .78), (x0 * k, -1.2, .78), (x1 * k, -1.2, .78), (x0 * k, -1.3, .66), (x1 * k, -1.3, .66), ((x0 + x1) / 2 * k, -1.24, .72), ((x0 + x1) / 2 * k, -1.3, (.3, .12, .26)[min(i, 5 - i)])], (BLACK, BLACK_D)[i % 2], .025, None, BLACK_L)     # a cape cut like a wing
    upper(BLACK_D, BLACK, .48, .52)
    for s, n in SIDES:
        on(n + "UpperArm"); m = T(at(n + "UpperArm") + V((s * .1, 0, .12))) @ R(0, s * 20, 0)
        for z, r, h, c, t in ((-.44, .48, .24, BLACK, BLACK_L), (-.24, .56, .26, WINE, WINE_L), (-.02, .64, .36, WINE, WINE_L)): stack([(z, r, r, -r, .22), (z + h * .6, r * .94, r * .94, -r * .94, .22), (z + h, r * .5, r * .6, -r * .6, .16)], c, .04, m, t); stack([(z - .02, r + .025, r + .025, -r - .025, .22), (z + .06, r + .02, r + .02, -r - .02, .22)], SILV, .015, m, SILV_L)
        on(n + "LowerArm"); a, b = at(n + "LowerArm"), at(n + "Hand"); bar(a + V((0, 0, .12)), b, .44, .46, BLACK_D, .05, (0, 1, 0)); bar(a.lerp(b, .12), b, .52, .54, WINE, .05, (0, 1, 0), .72, .74); bar(a.lerp(b, .84), a.lerp(b, .99), .78, .8, SILV, .03, (0, 1, 0))
        hull([a.lerp(b, .3) + V((s * x, y, z)) for x, y, z in ((.24, .1, 0), (.24, -.1, 0), (.28, .0, -.3), (.34, -.3, .5))], SILV, .015, None, SILV_L)
    hands(BLACK, BLACK_L)
    on("Head", T((0, 0, .1)))
    stack([(3.44, .54, .6, -.56, .24), (3.8, .84, .84, -.78, .36), (4.5, .94, .88, -.88, .42), (4.96, .78, .7, -.74, .38), (5.22, .38, .36, -.4, .18)], WINE, .07, top=WINE_L)
    for s in (-1, 1):
        hull([(s * x, y, z) for x, y, z in ((.05, .9, 3.5), (.05, 1.02, 4.3), (.84, .7, 4.5), (.9, .5, 4.0), (.5, .74, 3.5), (.5, 1.0, 4.3), (.3, 1.04, 3.9))], BLACK_D, .03, None, BLACK)                                 # dark inside the visor
        hull([(s * x, y, z) for x, y, z in ((.0, 1.2, 4.3), (.0, .84, 4.42), (.44, 1.1, 4.52), (.98, .68, 4.86), (1.04, .34, 4.8), (.0, 1.1, 4.66), (.5, .96, 4.84), (.98, .44, 4.96), (.0, .7, 4.9))], SILV, .03, None, SILV_L)
        hull([(s * x, y, z) for x, y, z in ((.62, .96, 4.26), (.98, .56, 4.44), (1.02, .2, 4.4), (.46, 1.06, 3.98), (.56, .96, 3.5), (.34, 1.0, 3.34), (.86, .6, 3.6), (.96, .2, 3.7), (.7, .5, 3.7))], WINE, .035, None, WINE_L)                                        # cheek plates, open in the middle
        hull([(s * x, y, z) for x, y, z in ((.16, 1.08, 3.96), (.34, 1.05, 3.96), (.16, .96, 3.96), (.34, .94, 3.96), (.24, 1.1, 3.52))], BONE, .018, None, WHITE)
        # a wing: an arm of bone, three fingers, skin between
        root, top, tips = V((s * .86, -.1, 4.5)), V((s * 1.46, -.34, 5.86)), [V((s * 2.14, -.5, 5.62)), V((s * 2.06, -.44, 4.98)), V((s * 1.6, -.34, 4.5))]; lowin = V((s * .96, -.2, 4.3))
        for p, q in ((tips[0], tips[1]), (tips[1], tips[2]), (tips[2], lowin)): mid = (p + q) / 2; mid = mid.lerp(top if q != lowin else root, .26); [hull([top.lerp(root, .3 if q == lowin else 0) + V((0, e, 0)), a_ + V((0, e, 0)), b_ + V((0, e, 0)), top.lerp(root, .3 if q == lowin else 0) + V((0, e - .07, 0)), a_ + V((0, e - .07, 0)), b_ + V((0, e - .07, 0))], BLACK, .008, None, BLACK_L) for e in (.02,) for a_, b_ in ((p, mid), (mid, q))]
        hull([root + V((0, e, 0)) for e in (-.06, .02)] + [lowin + V((0, e, 0)) for e in (-.06, .02)] + [top + V((0, e, 0)) for e in (-.06, .02)] + [tips[2].lerp(top, .4) + V((0, e, 0)) for e in (-.06, .02)], BLACK, .008, None, BLACK_L)
        bar(root, top, .26, .24, SILV, .04, (0, 1, 0), .15, .15); hull([top + V((k * .07, e, -.06)) for k in (-1, 1) for e in (-.07, .07)] + [top + V((-s * .04, 0, .36))], SILV_L, .01)
        for t in tips: bar(top, t, .12, .12, SILV, .02, (0, 1, 0), .03, .04)
    bar((0, 1.16, 4.6), (0, .5, 5.26), .14, .12, SILV, .03, (0, 0, 1)); bar((0, .52, 5.22), (0, -.7, 5.1), .14, .14, SILV, .03, (0, 0, 1))
    on("HeadGlow", T((0, 0, .1)))
    for s in (-1, 1): hull([(s * x, y, z) for x, y, z in ((.17, 1.09, 4.14), (.22, 1.1, 4.27), (.66, .95, 4.47), (.62, .97, 4.27), (.38, 1.06, 4.13), (.36, .8, 4.2))], WHITE, .01)


def sun_faces():
    """The sun in the sky, out of the game's own files: its face, eyes and rays."""
    idx = open(os.path.join(SRC, "Index.luau"), encoding="utf8").read(); k = int(re.search(r"Chunks = (\d+)", idx).group(1))
    b = "".join(re.search(r'"(.*)"', open(os.path.join(SRC, "Blob%02d.luau" % (i + 1))).read()).group(1) for i in range(k)); blob = base64.b64decode(b + "=" * (-len(b) % 4)); out = []
    for m in re.finditer(r'Name = "(\w+)".*?At = (\d+), Vertices = (\d+), Triangles = (\d+), Unit = ([\d.]+).*?Middle = V\(([^)]*)\)', idx):
        name, at_, nv, nt, u, mid = m.group(1), int(m.group(2)), int(m.group(3)), int(m.group(4)), float(m.group(5)), [float(x) for x in m.group(6).split(",")]
        raw = np.frombuffer(blob, dtype=[("p", "<i2", 3), ("n", "i1", 3), ("c", "u1", 3)], count=nv, offset=at_); p = raw["p"] * u + np.array(mid); tri = np.frombuffer(blob, "<u2", nt * 3, at_ + nv * 12).reshape(-1, 3)
        q = np.stack([p[:, 0], -p[:, 2], p[:, 1]], -1); rays = name.startswith("Rays")
        if not rays: q[:, 1] *= 2.7                                                                                         # the sky's is pressed flat; a head is round
        else: q[:, 1] *= 1.6; r = np.hypot(q[:, 0], q[:, 2]); q[:, [0, 2]] *= (np.where(r > .9, .9 + (r - .9) * .92, r) / np.maximum(r, 1e-6))[:, None]
        col = raw["c"] / 255.
        for t in tri:
            a = [V(q[i].tolist()) for i in t]; n = (a[1] - a[0]).cross(a[2] - a[0])
            if n.length > 1e-10: out.append((a, n.normalized(), [tuple(col[i]) for i in t], name))
    return out


def eyes_out(faces):
    """Brings the eyes of sun_faces forward. Making the face round left them deep in the head, where
    the lids hide them from anyone who is not straight ahead. They go just behind the lids, curved with the face."""
    skin = [p for t, n, c, name in faces if name.startswith("Face") for p in t]; tree = BVHTree.FromPolygons(skin, [(i, i + 1, i + 2) for i in range(0, len(skin), 3)])
    x0, z0, d = -1.0, -.24, .02; nx, nz = 101, 41; A = np.zeros((nx, nz)); hole = np.zeros((nx, nz), bool)
    for i in range(nx):
        for j in range(nz):
            h = tree.ray_cast(V((x0 + i * d, 3, z0 + j * d)), V((0, -1, 0)))[0]; hole[i, j] = h is None; A[i, j] = .55 if h is None else h.y
    for _ in range(1500): A[1:-1, 1:-1] = np.where(hole[1:-1, 1:-1], (A[2:, 1:-1] + A[:-2, 1:-1] + A[1:-1, 2:] + A[1:-1, :-2]) / 4, A[1:-1, 1:-1])      # the openings, skinned over
    def depth(x, z):
        u, w = min(max((x - x0) / d, 0), nx - 1.001), min(max((z - z0) / d, 0), nz - 1.001); i, j = int(u), int(w); u -= i; w -= j
        return (A[i, j] * (1 - u) + A[i + 1, j] * u) * (1 - w) + (A[i, j + 1] * (1 - u) + A[i + 1, j + 1] * u) * w - .11
    # Pupils slide (ClassBody.Gaze). Wherever they may go they must clear the white, but never come through a lid.
    def ahead(x, z):
        over = [(x + a, z + b) for a in (-.107, -.05, 0, .05, .107) for b in (-.036, 0, .036)]; lids = [h.y for h in (tree.ray_cast(V((u, 3, w)), V((0, -1, 0)))[0] for u, w in over) if h]
        return min([max(depth(*q) for q in over) + .016] + [y - .012 for y in lids])
    return [(t, n, c, name) if not name.startswith(("Eye", "Pupil")) else ([V((p.x, (ahead if name[0] == "P" else depth)(p.x, p.z), p.z)) for p in t], n, c, name) for t, n, c, name in faces]


W = "Zealot"
TALL = {"LowerTorso": (None, (0, 0, 2.95)), "UpperTorso": ("LowerTorso", (0, 0, 3.4)), "Head": ("UpperTorso", (0, 0, 5.1))}
for s, n in SIDES: TALL.update({n + "UpperArm": ("UpperTorso", (s * 1.15, -.02, 4.66)), n + "LowerArm": (n + "UpperArm", (s * 1.42, -.04, 3.66)), n + "Hand": (n + "LowerArm", (s * 1.57, .06, 2.78)),
    n + "UpperLeg": ("LowerTorso", (s * .42, 0, 2.9)), n + "LowerLeg": (n + "UpperLeg", (s * .5, .04, 1.62)), n + "Foot": (n + "LowerLeg", (s * .55, -.02, .36))})
DOWN = .69                                                                                                            # his size in the game, next to TALL's
STL, STL_L, STL_D = rgb(62, 98, 104), rgb(120, 166, 162), rgb(34, 54, 64); UND, UND_L = rgb(30, 33, 44), rgb(52, 57, 72); MAIL, MAIL_L = rgb(44, 58, 68), rgb(92, 116, 124)
TRIM, TRIM_L, HIDE, HIDE_L = rgb(178, 126, 58), rgb(238, 190, 104), rgb(74, 48, 42), rgb(116, 78, 60)
HOT, LAVA = rgb(255, 196, 70), rgb(255, 104, 20)
pi, tau = math.pi, math.tau
ga = lambda x, c, w: math.exp(-((x - c) / w) ** 2)
def ss(a, b, x): t = min(max((x - a) / (b - a), 0), 1); return t * t * (3 - 2 * t)




def cr(rows, t):
    """A smooth line through rows of (t, a, b, ...)."""
    i = 0
    while i < len(rows) - 2 and t > rows[i + 1][0]: i += 1
    p0, p1, p2, p3 = rows[max(i - 1, 0)], rows[i], rows[i + 1], rows[min(i + 2, len(rows) - 1)]; h = p2[0] - p1[0]; x = min(max((t - p1[0]) / h, 0), 1); out = []
    for k in range(1, len(p1)):
        m1 = (p2[k] - p0[k]) / max(p2[0] - p0[0], 1e-6) * h; m2 = (p3[k] - p1[k]) / max(p3[0] - p1[0], 1e-6) * h
        out.append((2 * x**3 - 3 * x * x + 1) * p1[k] + (x**3 - 2 * x * x + x) * m1 + (3 * x * x - 2 * x**3) * p2[k] + (x**3 - x * x) * m2)
    return out


def surf(f, nu, nv, th, col, top=None, closed=False, m=None):
    """A sheet of metal: f(u, v) for u and v from 0 to 1, th thick, its rim caught by the light."""
    P = [[V(f(i / nu, j / nv)) for j in range(nv + 1)] for i in range(nu if closed else nu + 1)]; nI = len(P); N = []
    for i in range(nI):
        row = []
        for j in range(nv + 1):
            a = P[(i + 1) % nI if closed else min(i + 1, nI - 1)][j] - P[(i - 1) % nI if closed else max(i - 1, 0)][j]; b = P[i][min(j + 1, nv)] - P[i][max(j - 1, 0)]; n = a.cross(b); row.append(n.normalized() if n.length > 1e-9 else V((0, 0, 1)))
        N.append(row)
    flat = [p for r in P for p in r]; c = sum(flat, V((0, 0, 0))) / len(flat); sign = 1 if sum((p - c).dot(n) for r, q in zip(P, N) for p, n in zip(r, q)) >= 0 else -1
    bm = bmesh.new(); lay = bm.faces.layers.int.new("edge"); A = [[bm.verts.new(p) for p in r] for r in P]; B = [[bm.verts.new(p - n * th * sign) for p, n in zip(r, q)] for r, q in zip(P, N)]
    def quad(a, b, c, d, e=0):
        if len({a, b, c, d}) == 4:
            try: bm.faces.new((a, b, c, d))[lay] = e
            except ValueError: pass
    for i in range(nI if closed else nI - 1):
        k = (i + 1) % nI
        for j in range(nv): quad(A[i][j], A[k][j], A[k][j + 1], A[i][j + 1]); nu * nv > 1500 or quad(B[i][j + 1], B[k][j + 1], B[k][j], B[i][j])
        quad(A[i][0], B[i][0], B[k][0], A[k][0], 1); quad(A[i][nv], A[k][nv], B[k][nv], B[i][nv], 1)
    if not closed:
        for j in range(nv): quad(A[0][j], A[0][j + 1], B[0][j + 1], B[0][j], 1); quad(A[-1][j], B[-1][j], B[-1][j + 1], A[-1][j + 1], 1)
    bm.transform(g.place @ (m or Matrix.Identity(4))); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); g.pieces.append((g.bone, col, top, bm))


def bead(pts, r, col=TRIM, top=TRIM_L, closed=False, n=6, m=None, taper=False):
    """A rolled edge, or any cord."""
    pts = [V(p) for p in pts]; k = len(pts); bm = bmesh.new(); bm.faces.layers.int.new("edge"); R_ = []; side = None
    for i, p in enumerate(pts):
        d = (pts[(i + 1) % k if closed else min(i + 1, k - 1)] - pts[(i - 1) % k if closed else max(i - 1, 0)]).normalized(); side = (side - d * side.dot(d)).normalized() if side else d.orthogonal().normalized(); up = d.cross(side); w = r * (1 - .85 * i / (k - 1)) if taper else r
        R_.append([bm.verts.new(p + side * math.cos(tau * q / n) * w + up * math.sin(tau * q / n) * w) for q in range(n)])
    for i in range(k if closed else k - 1):
        for q in range(n): a, b = R_[i], R_[(i + 1) % k]; bm.faces.new((a[q], a[(q + 1) % n], b[(q + 1) % n], b[q]))
    if not closed: bm.faces.new(R_[0][::-1]); bm.faces.new(R_[-1])
    bm.transform(g.place @ (m or Matrix.Identity(4))); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); g.pieces.append((g.bone, col, top, bm))


def oval(a, rx, yf, yb, p=2.4):
    """Round a body at angle a: 0 is the front, a quarter turn his left or right."""
    s, c = math.sin(a), math.cos(a); q = lambda v: math.copysign(abs(v) ** (2 / p), v); return q(s) * rx, q(c) * (yf if c > 0 else yb)


def along(a, b, s=1):
    """Down a limb: z runs from 0 at a to -1 at b, x is away from his body, y forward."""
    a, b = V(a), V(b); d = (a - b); z = d.normalized(); y = (V((0, 1, 0)) - z * z.y).normalized(); x = y.cross(z); return Matrix(((x.x * s, y.x, d.x, a.x), (x.y * s, y.y, d.y, a.y), (x.z * s, y.z, d.z, a.z), (0, 0, 0, 1)))


def sleeve(a, b, rows, col, top=None, nu=18, nv=8, s=1, span=None, th=.05, dent=None, p=2.3, low=None, mid=0):
    """Plate round a limb. rows: (how far down, across, forward, back). span: how much of the way round, about mid."""
    m = along(a, b, s); t0, t1 = rows[0][0], rows[-1][0]
    def f(u, v):
        an = tau * u if span is None else mid + (u - .5) * span; t = t0 + (t1 - t0) * v; rx, yf, yb = cr(rows, t); x, y = oval(an, rx, yf, yb, p); k = 1 + (dent(an, t) if dent else 0)
        return x * k, y * k, -(t + (low(an) * ss(.3, 1, v) if low else 0))
    surf(f, nu, nv, th, col, top, span is None, m); return lambda u, v, g_=1.0: m @ V((lambda q: (q[0] * g_, q[1] * g_, q[2]))(f(u, v)))


def edge(fn, v, r=.032, n=20, closed=False, col=TRIM, top=TRIM_L, k=1.0): bead([fn(i / n, v, k) for i in range(n if closed else n + 1)], r, col, top, closed)


def rivet(p, r=.045, col=TRIM_L): box(p, (r * 1.7,) * 3, col, r * .6, (30, 30, 0))


CHEST = [(3.42, .6, .46, .4), (3.62, .65, .5, .44), (3.95, .92, .66, .56), (4.3, 1.12, .73, .64), (4.58, 1.06, .62, .6), (4.8, .8, .5, .5), (4.94, .56, .42, .44)]


def chest(u, v, k=1.0):
    a = tau * u; z = 3.42 + 1.52 * v; rx, yf, yb = cr(CHEST, z); x, y = oval(a, rx, yf, yb, 2.5)
    if y > 0:
        ax = abs(x); crease = 3.94 + .15 * ss(.0, .5, ax) - .1 * ss(.5, .95, ax)
        y += .15 * ss(.0, .16, ax) * ss(1.02, .6, ax) * ss(3.9, 4.1, z) * ss(4.78, 4.3, z)                                            # the two halves of the chest
        y += .085 * ga(ax, 0, .05) * ss(3.5, 3.75, z) * ss(4.85, 4.6, z)                              # a keel down the middle
        y -= .07 * ga(z, crease - .03, .05) * ss(1.0, .8, ax) * ss(.03, .12, ax) * (y > .1)                # cut in under them
        y += .045 * ga(ax, .2, .1) * ga(z, 3.72, .15)
    else: y -= .05 * ga(abs(x), .42, .26) * ga(z, 4.35, .3); y += .06 * ga(x, 0, .08) * ss(3.5, 3.8, z)
    return x * k, y * k, z


def body():
    on("UpperTorso"); surf(chest, 104, 46, .05, STL, STL_L, True)
    ring = lambda fn, v, r, n=48, k=1.0, **q: bead([fn(i / n, v, k) for i in range(n)], r, closed=True, **q)
    for s in (-1, 1):                                                                                  # an engraved line following each side of the breast, and straps over the shoulder
        surf(lambda u, v: (s * (.5 + .2 * v + .04 * math.sin(pi * u)), .6 - 1.2 * u, 4.72 + .2 * math.sin(pi * u) - .1 * v), 10, 2, .05, HIDE, HIDE_L)
        rivet((s * .6, .56, 4.72), .06)
    # the gorget, two collars with a point in front
    for z0, h, r0, r1, dip, c in ((4.72, .2, .82, .6, .26, STL), (4.9, .32, .58, .5, .14, STL_D)):
        f = lambda u, v, k=1.0, z0=z0, h=h, r0=r0, r1=r1, dip=dip: (lambda a, r: (math.sin(a) * r * k, (math.cos(a) * r * .84 + .15 * max(math.cos(a), 0) ** 3 * (1 - v)) * k, z0 + h * v - dip * max(math.cos(a), 0) ** 3 * (1 - v) + .03 * math.cos(a * 2)))(tau * u, r0 + (r1 - r0) * v ** .7)
        surf(f, 44, 6, .05, c, STL_L, True); ring(f, 0, .03); ring(f, 1, .03, col=STL, top=STL_L)
    stack([(4.8, .4, .36, -.38, .18), (5.3, .36, .32, -.34, .16)], UND, .03, top=UND_L)
    # bands round the waist, each over the next
    for i, (z, part) in enumerate(((3.66, "UpperTorso"), (3.47, "UpperTorso"), (3.28, "LowerTorso"))):
        on(part); q = .03 * i
        f = lambda u, v, k=1.0, z=z, q=q: (lambda a, r, o: (o[0] * k, o[1] * k, z + .07 - .27 * v - .09 * max(math.cos(a), 0) ** 6 + .05 * abs(math.sin(a)) ** 4))(tau * u, 0, oval(tau * u, .66 + q + .05 * v, .55 + q + .04 * v + .03 * max(math.cos(tau * u), 0) ** 12, .47 + q + .04 * v, 2.6))
        surf(f, 48, 5, .05, STL if i % 2 else STL, STL_L, True); ring(f, 1, .022, col=STL_L, top=None)
        for s in (-1, 1): rivet(f(.25 * s % 1, .5, 1.02), .04)
    on("LowerTorso"); stack([(2.5, .62, .46, -.46, .2), (3.2, .68, .5, -.48, .22)], UND, .05)
    belt = lambda u, v, k=1.0: (lambda a, o: (o[0] * k, o[1] * k, 3.12 - .2 * v + .05 * math.sin(a) - .03))(tau * u, oval(tau * u, .84, .7, .62, 2.6)); surf(belt, 44, 2, .06, HIDE, HIDE_L, True); ring(belt, 0, .016, col=HIDE_L, top=None); ring(belt, 1, .016, col=HIDE_L, top=None)
    # the buckle is the sun, the end of the belt hangs from it
    m = T((0, .74, 2.98)); 
    for i in range(12): hull([m @ (R(0, 30 * i, 0) @ V(p)) for p in ((-.045, 0, .15), (.045, 0, .15), (-.04, .07, .15), (.04, .07, .15), (0, .02, .3 if i % 2 else .245))], TRIM, .008, None, TRIM_L)
    plate(m, .18, -.03, .1, TRIM, 14, .025, .84, TRIM_L); on("LowerTorsoGlow"); plate(m, .1, .08, .135, WHITE, 12, .02, .7); on("LowerTorso")
    surf(lambda u, v: (.3 + .17 * u + .06 * v, .7 - .06 * u + .1 * v - .03 * math.cos(u * pi) ** 2, 2.98 - .78 * v - (.07 if .2 < u < .8 else 0) * ss(.8, 1, v)), 5, 8, .035, HIDE, HIDE_L); box((.44, .79, 2.28), (.17, .06, .09), TRIM, .015, (6, 4, 0), TRIM_L)
    # mail: a short skirt, its top with the hips and its lower half split between the legs
    def mail(f, nu, nv, closed=False):
        h = lambda u, v: .035 * ((round(u * nu) + round(v * nv)) % 2) * (0 < round(v * nv) < nv); surf(lambda u, v: f(u, v, 1 + h(u, v)), nu, nv, .05, MAIL, MAIL_L, closed)
    sk = lambda a, z, k: (lambda o: (o[0] * k, o[1] * k, z))(oval(a, .8 + .2 * ss(3.0, 2.0, z), .62 + .2 * ss(3.0, 2.0, z), .58 + .2 * ss(3.0, 2.0, z), 2.5))
    mail(lambda u, v, k: sk(tau * u, 3.0 - .5 * v, k * .99), 56, 9, True)
    for s, n in SIDES:
        on(n + "UpperLeg"); hem = lambda u: 1.98 + .07 * math.cos(u * tau) + .05 * abs(math.sin(u * tau * 4.5)); mail(lambda u, v, k: sk(s * (.03 + (pi - .06) * u), 2.6 + (hem(u) - 2.6) * v, k * 1.02), 30, 11)
        bead([sk(s * (.03 + (pi - .06) * i / 36), hem(i / 36), 1.05) for i in range(37)], .035, TRIM, TRIM_L)


def chest_y(x, z):
    """How far forward the breastplate is there."""
    lo, hi = 0., .25
    for _ in range(18):
        m = (lo + hi) / 2; v = (z - 3.42) / 1.52
        if chest(m, v)[0] < x: lo = m
        else: hi = m
    return chest(lo, (z - 3.42) / 1.52)[1]


def leg(s, n):
    a, b, c = at(n + "UpperLeg"), at(n + "LowerLeg"), at(n + "Foot")
    on(n + "UpperLeg"); sleeve(a, b, [(-.02, .36, .38, .4), (.3, .38, .4, .42), (.7, .31, .33, .34), (1.04, .26, .27, .28)], UND, UND_L, 16, 7, s)
    keel = lambda an, t: .05 * ga(an, 0, .16)
    f = sleeve(a, b, [(.34, .44, .47, .46), (.55, .43, .46, .45), (.84, .36, .39, .38)], STL, STL_L, 22, 9, s, 4.3, .05, keel, 2.3, lambda an: -.06 * ga(an, 0, .5)); edge(f, 0, .026, 22, col=STL_L, top=None); edge(f, 1, .03, 22)
    for k in (.18, .82): edge(lambda u, v, q, k=k: f(k, u, q), 0, .014, 8, col=STL_L, top=None, k=1.02)
    on(n + "LowerLeg"); sleeve(b, c, [(-.06, .25, .26, .28), (.5, .27, .25, .32), (1, .2, .2, .22)], UND, UND_L, 14, 6, s)
    f = sleeve(b, c, [(.17, .32, .33, .34), (.4, .345, .33, .42), (.7, .285, .27, .34), (.98, .275, .28, .3)], STL, STL_L, 26, 12, s, None, .045, lambda an, t: .1 * ga(an, 0, .14) + .1 * ga(an, tau, .14), 2.3); edge(f, 0, .026, 26, True, STL_L, None); edge(f, 1, .03, 26, True)
    for k in (.2, .8): edge(lambda u, v, q, k=k: f(k, .06 + .88 * u, q), 0, .014, 10, col=STL_L, top=None, k=1.02)
    for t in (.3, .75): edge(f, t, .024, 26, True, HIDE, HIDE_L, 1.03)
    # the knee: a cap with a wing to the outside, a plate over and under it
    m = T(b + V((0, .1, .02)))
    surf(lambda u, v: (lambda p, q: (math.sin(p) * .35 * math.cos(q), .1 + math.cos(p) * (.34 + .07 * ga(p, 0, .2)) * math.cos(q), .31 * math.sin(q)))((u - .5) * 3.3, (v - .5) * 2.5), 18, 12, .05, STL, STL_L, False, m)
    for z0, z1, r in ((.36, .2, .36), (-.2, -.36, .35)): surf(lambda u, v: (lambda p: (math.sin(p) * r, .02 + math.cos(p) * r * (1 + .07 * ga(p, 0, .2)), z0 + (z1 - z0) * v + .04 * math.cos(p)))((u - .5) * 2.9), 16, 3, .045, STL_D, STL, False, m)
    surf(lambda u, v: (s * (.34 + .07 * math.sin(pi * v) + .05 * v), .14 - .44 * v, (u - .5) * (.3 + .28 * math.sin(pi * (v * .8 + .1)) ) + .03), 8, 8, .045, STL, STL_L, False, m); bead([m @ V((s * (.35 + .07 * math.sin(pi * v) + .05 * v), .14 - .44 * v, e * .5 * (.3 + .28 * math.sin(pi * (v * .8 + .1))) + .03)) for e, vs in ((-1, range(9)), (1, range(8, -1, -1))) for v in [q / 8 for q in vs]], .024); rivet(m @ V((s * .42, -.03, .03)), .06)
    bead([m @ V((math.sin((u - .5) * 3.3) * .35, .1 + math.cos((u - .5) * 3.3) * .345, 0)) for u in [i / 16 for i in range(17)]], .012, STL_L, None)
    # a foot in overlapping plates, narrowing to a point
    on(n + "Foot"); x = c.x; half = lambda y: cr([(-.4, .2), (-.2, .25), (.2, .27), (.55, .25), (.85, .13), (.99, .02)], y)[0]; high = lambda y: cr([(-.4, .3), (-.2, .46), (.1, .44), (.4, .28), (.75, .17), (.99, .09)], y)[0]
    surf(lambda u, v: (x + (u * 2 - 1) * (half(-.4 + 1.39 * v) + .025), -.4 + 1.39 * v, .075), 8, 14, .075, rgb(40, 30, 34)); surf(lambda u, v: (x + math.cos(pi * u) * half(-.38 + 1.34 * v) * .95, -.38 + 1.34 * v, .06 + math.sin(pi * u) * high(-.38 + 1.34 * v) * .9), 10, 12, .05, UND, UND_L)
    for i, (y0, y1) in enumerate(((.7, .985), (.5, .8), (.32, .6), (.14, .42), (-.04, .24), (-.4, .06))):
        k = 1 + .025 * i; surf(lambda u, v: (lambda y, h: (x + math.copysign(abs(math.cos(pi * u)) ** .8, math.cos(pi * u)) * half(y) * k * 1.06, y + .05 * math.sin(pi * u) * (v if i else 0), .07 + math.sin(pi * u) ** .8 * h + .02 * ga(u, .5, .07)))(y0 + (y1 - y0) * v, high(y0 + (y1 - y0) * v) * k), 16, 4, .04, STL, STL_L)
    surf(lambda u, v: (lambda an: (x + math.sin(an) * .29, -.02 + math.cos(an) * .3, .32 + .22 * v))(tau * u), 22, 3, .05, STL_D, STL, True)
    surf(lambda u, v: (lambda an: (x - math.sin(an) * (.235 + .02 * v), -.2 - math.cos(an) * (.24 - .03 * v), .09 + .42 * v))((u - .5) * 3.5), 16, 5, .05, STL, STL_L)
    bead([(x + e * .08, -.43 - .14 * q, .2 + .03 * q) for e, qs in ((-1, (0, 1, 2)), (1, (2, 1, 0))) for q in qs], .026); [hull([V((x, -.73, .27)) + (R(60 * i, 0, 0) @ V(p)) for p in ((-.02, -.03, .05), (.02, .03, .05), (-.02, .03, .05), (.02, -.03, .05), (0, 0, .15))], TRIM, .004, None, TRIM_L) for i in range(6)]


def arm(s, n):
    a, b, c = at(n + "UpperArm"), at(n + "LowerArm"), at(n + "Hand")
    on(n + "UpperArm"); sleeve(a, b, [(-.05, .3, .32, .32), (.35, .3, .33, .32), (1.02, .23, .24, .25)], UND, UND_L, 16, 7, s)
    f = sleeve(a, b, [(.56, .33, .35, .35), (.8, .33, .35, .34), (.94, .31, .32, .31)], STL, STL_L, 20, 5, s, None, .045); edge(f, 0, .022, 22, True, STL_L, None); edge(f, 1, .026, 22, True)
    # the shoulder: six plates, one under another, coming to a point on the outside, as in the picture
    top = T(a + V((s * .06, 0, .2))) @ R(0, s * 21, 0)
    for i in range(6):
        t = i / 5; r0, r1 = (.03, .46, .53, .56, .55, .52)[i], (.5, .56, .585, .58, .56, .52)[i]; z0, z1 = .26 - .145 * i + (.05 if i == 0 else 0), .12 - .165 * i; wide = 3.9 - .16 * i; drop = .1 + .03 * i; up = .09 * (1 - t)
        f = lambda u, v, k=1.0: (lambda q, r: (s * (math.cos(q) * r * .96 * k - .06), math.sin(q) * r * 1.16 * k, z0 + (z1 - z0) * v - drop * max(math.cos(q), 0) ** 5 * v - .04 * math.sin(q) ** 2 + up * v * 0))((u - .5) * wide, r0 + (r1 - r0) * math.sin(v * pi / 2) + .035 * ga((u - .5) * wide, 0, .2) * v)
        surf(f, 26, 4, .045, STL if i % 2 == 0 else STL, STL_L, False, top); bead([top @ V(f(j / 30, 1)) for j in range(31)], .027 if i in (0, 5) else .02, *( (TRIM, TRIM_L) if i in (0, 2, 5) else (STL_L, None)))
        for q in (.12, .88): rivet(top @ V(f(q, .6, 1.02)), .036)
    surf(lambda u, v: (s * (-.16 + .1 * math.sin(pi * u)), (u - .5) * .92, .2 + .27 * v + .1 * math.sin(pi * u)), 14, 4, .05, STL, STL_L, False, top @ R(0, s * -16, 0)); bead([top @ R(0, s * -16, 0) @ V((s * (-.16 + .1 * math.sin(pi * u)), (u - .5) * .92, .48 + .1 * math.sin(pi * u))) for u in [j / 14 for j in range(15)]], .03)      # a guard for the neck
    # elbow
    on(n + "LowerArm"); m = T(b) ; surf(lambda u, v: (lambda p, q: (math.sin(p) * .31 * math.cos(q), -.02 - math.cos(p) * (.32 + .1 * ga(p, 0, .3) * ga(q, 0, .4)) * math.cos(q), .28 * math.sin(q)))((u - .5) * 3.6, (v - .5) * 2.4), 16, 10, .045, STL, STL_L, False, m)
    surf(lambda u, v: (s * (.3 + .05 * math.sin(pi * v)), -.26 + .46 * v, (u - .5) * (.14 + .3 * math.sin(pi * (.12 + .76 * v)))), 6, 7, .04, STL, STL_L, False, m); rivet(b + V((s * .36, -.02, 0)), .055)
    sleeve(b, c, [(-.06, .22, .23, .24), (.5, .22, .22, .23), (1, .17, .16, .17)], UND, UND_L, 14, 6, s)
    # the gauntlet: tight at the wrist, flaring to a wide cuff with a point
    f = sleeve(b, c, [(.2, .44, .45, .44), (.36, .38, .39, .385), (.62, .29, .3, .3), (.86, .235, .235, .24), (1.0, .25, .25, .25)], STL, STL_L, 26, 12, s, None, .045, lambda an, t: .05 * ga(abs(math.sin(an)), 1, .25) * ss(.8, .2, t), 2.9); edge(f, 0, .036, 30, True); edge(f, .14, .018, 30, True, STL_L, None, 1.015)
    for k in (.14, .25, .36): edge(lambda u, v, q, k=k: f(k, .18 + .74 * u, q), 0, .016, 10, col=STL_L, top=None, k=1.02)
    on(n + "Hand"); h = c                                                                              # a fist, plates over the knuckles
    surf(lambda u, v: (lambda p, r: (h.x + math.cos(p) * r[0], h.y + math.sin(p) * r[1], h.z + .05 - .4 * v))(tau * u, cr([(0, .2, .2), (.3, .235, .25), (.7, .25, .28), (1, .22, .26)], v)), 18, 6, .1, UND, UND_L, True)
    for i in range(3): surf(lambda u, v: (h.x + s * (.19 + .09 * math.sin(pi * u) + .012 * (2 - i)), h.y + (u - .5) * (.42 + .05 * i), h.z + .02 - .13 * i - .17 * v), 8, 3, .035, STL, STL_L)
    for i in range(4):
        y = h.y + .215 - i * .143; r = .078
        for (x0, z0), (x1, z1), c_ in (((.2, -.3), (.2, -.47), STL), ((.19, -.47), (-.02, -.54), STL), ((-.02, -.53), (-.16, -.42), UND_L)): bar((h.x + s * x0, y, h.z + z0), (h.x + s * x1, y, h.z + z1), .135, .15, c_, .035, (0, 1, 0))
        rivet((h.x + s * .255, y, h.z - .36), .042, STL_L)
    bar((h.x - s * .12, h.y + .2, h.z - .1), (h.x - s * .1, h.y + .31, h.z - .33), .14, .15, STL, .04, (1, 0, 0)); bar((h.x - s * .1, h.y + .31, h.z - .31), (h.x + s * .06, h.y + .31, h.z - .44), .13, .14, STL, .04, (1, 0, 0))


def axe():
    """The sun, half risen out of its own handle."""
    g.on("Weapon"); bead([(0, 0, -3.1), (0, 0, 3.55)], .1, UND, UND_L, n=10)
    for i in range(16): z = -.62 + i * .085; bead([(math.cos(q) * .115, math.sin(q) * .115, z + .085 * q / tau) for q in [tau * j / 10 for j in range(11)]], .03, HIDE, HIDE_L, n=5)
    for z in (-3.05, -2.9, -1.5, -.72, .78, 1.55): bead([(math.cos(q) * .12, math.sin(q) * .12, z) for q in [tau * j / 14 for j in range(14)]], .045, TRIM, TRIM_L, True)
    hull([(a * .09, b * .09, -3.05) for a in (-1, 1) for b in (-1, 1)] + [(0, 0, -3.6)], STL_L, .02); o = V((.02, 0, 2.55)); pt = lambda q, r, y: o + V((math.cos(q) * r, y, math.sin(q) * r))
    surf(lambda u, v: pt(math.radians(-104 + 208 * u), .42 + .44 * v, .17 - .1 * v), 28, 5, .0, STL_D, STL) if False else None
    n = 36
    for i in range(n): q = [tau * k / n for k in (i, i + 1)]; hull([pt(a, r, y) for a in q for r, h in ((.36, .17), (.62, .17), (.88, .08)) for y in (-h, h)], STL_D, .0, None, STL)
    for r, y, w in ((.62, .18, .03), (.88, .07, .035), (.38, .185, .035)):
        for e in (-1, 1): bead([pt(tau * i / 36, r, e * y) for i in range(36)], w, TRIM, TRIM_L, True)
    for i in range(7):                                                                                 # seven blades, hollow ground, each with a hot core
        q = math.radians(-87 + 29 * i); L = 1.86 if i % 2 else 1.5
        side = V((-math.sin(q), 0, math.cos(q)))
        for k in (-1, 1): hull([pt(q, x, 0) + side * k * w + V((0, y, 0)) for x, w, y in ((.8, .0, .09), (.8, .0, -.09), (.8, .15, .0), (1.06, .215, .0), (1.06, .0, .1), (1.06, .0, -.1), (1.2, .2, .0), (L * .86, .0, .05), (L * .86, .0, -.05), (L, .0, 0))], STL_L if k > 0 else STL, .0, None, rgb(206, 232, 226))
    for i in range(5): q = math.radians(132 + 24 * i); side = V((-math.sin(q), 0, math.cos(q))); L = 1.12 if i % 2 == 0 else 1.02; hull([pt(q, x, 0) + side * w + V((0, y, 0)) for x, w, y in ((.82, .12, 0), (.82, -.12, 0), (.82, 0, .08), (.82, 0, -.08), (L, 0, 0))], TRIM, .0, None, TRIM_L)
    hull([(a * .12, b * .1, 3.4) for a in (-1, 1) for b in (-1, 1)] + [(a * .17, 0, 3.7) for a in (-1, 1)] + [(0, b * .09, 3.7) for b in (-1, 1)] + [(0, 0, 4.25)], STL_L, .015, None, rgb(222, 244, 236))
    g.on("WeaponGlow")
    for e in (-1, 1): hull([o + V((math.cos(tau * i / 16) * r, y, math.sin(tau * i / 16) * r)) for i in range(16) for r, y in ((.33, e * .15), (.2, e * .25))], WHITE, .0)
    for i in range(7): q = math.radians(-87 + 29 * i); L = 1.86 if i % 2 else 1.5; [hull([pt(q + b, r, e * y) + V((-math.sin(q), 0, math.cos(q))) * w * k for r, b, w, y in ((.9, 0, .03, .112), (1.16, 0, .026, .108), (L * .82, 0, .004, .066)) for k in (-1, 1)] + [pt(q, .95, e * .06)], WHITE, 0) for e in (-1, 1)]


def melt():
    """Molten metal off his head, running down over whatever is there."""
    tr = []
    for b, col, top, bm in g.pieces:
        if not b.startswith(W) or b.endswith("Glow"): continue
        bm.normal_update(); k = len(tr); tr.append((b, bm))
    vs, fs, own = [], [], []
    for b, bm in tr:
        bm.verts.index_update(); k = len(vs); vs += [v.co.copy() for v in bm.verts]
        for f in bm.faces: fs.append([k + v.index for v in f.verts]); own.append(b)
    tree = BVHTree.FromPolygons(vs, fs); rnd = random.Random(12)
    def run(x, z, end, w, face=1, drift=0.0, sway=.03):
        """One stream from (x, z) down to end, seen from in front (face 1) or behind (-1)."""
        pts, ph, z0 = [], rnd.uniform(0, 9), z
        while z > end:
            pts.append((x, z)); z -= .035; x += drift * .035 + sway * .32 * math.sin(z * 9 + ph) * (1 if math.sin(z * 4 + ph * 2) > -.2 else .15)
        rows = []
        for i, (px, pz) in enumerate(pts):
            t = i / len(pts); ww = w * (.35 + .65 * ss(0, .12, t)) * (1 - .55 * t) * (1 + .22 * math.sin(pz * 13 + ph)); ww *= 1 + .9 * ga(t, .965, .02); hit = []
            for k, lift in ((-1, .004), (-.42, .03), (.42, .03), (1, .004)): p, n_, j, d = tree.ray_cast(V((px + k * ww, face * 6, pz)), V((0, -face, 0))); hit.append((p + n_ * lift, own[j]) if p else None)
            rows.append(hit if all(hit) and len({h[1] for h in hit}) == 1 and max(h[0].y for h in hit) - min(h[0].y for h in hit) < .2 else None)
        for r0, r1 in zip(rows, rows[1:]):
            if not r0 or not r1 or r0[0][1] != r1[0][1] or abs(r0[1][0].y - r1[1][0].y) > .12: continue
            g.on(r0[0][1] + "Glow")
            for k in range(3):
                q = []
                a, b, c, d = r0[k][0], r0[k + 1][0], r1[k + 1][0], r1[k][0]; q += [(a, b, c), (a, c, d)] if ((b - a).cross(c - a)).y * face > 0 else [(a, c, b), (a, d, c)]
                g.poly(q, HOT if k == 1 else LAVA)
    for s in (-1, 1):
        for x, z, end, w, dr in ((.17, 5.3, 4.66, .028, .1), (.36, 4.86, 4.1, .022, .16), (.47, 4.84, 3.15, .03, .1), (.57, 4.84, 2.0, .034, .07), (.68, 4.78, 3.75, .02, .12), (.5, 2.5, .5, .03, .05), (.64, 2.3, 1.1, .022, .0)): run(s * (x + rnd.uniform(-.02, .02)), z + rnd.uniform(-.04, .04), end + rnd.uniform(-.1, .1), w, 1, s * dr)
        for x, z, end, w, dr in ((.14, 5.3, 3.8, .032, .05), (.3, 4.9, 3.3, .024, .1), (.4, 4.9, 2.1, .036, .08), (.52, 4.8, 3.5, .02, .1), (.62, 4.8, 2.6, .028, .05), (.46, 2.5, .6, .03, .03), (.6, 2.4, 1.4, .02, .03)): run(s * (x + rnd.uniform(-.03, .03)), z, end + rnd.uniform(-.15, .15), w, -1, s * dr)
        for x, z, end, w in ((1.04, 5.0, 4.5, .022), (1.16, 5.0, 4.2, .032), (1.3, 4.95, 4.0, .024), (1.42, 4.85, 4.3, .018), (1.5, 3.5, 2.9, .028), (1.62, 3.45, 3.1, .018)): run(s * x, z, end, w, 1, s * .12); run(s * x, z, end + .1, w, -1, s * .12)


def light(faces, ratio, smooth=True):
    """The same shape in `ratio` as many triangles. Colours are looked up on the old one, and
    a corner sharper than 38 degrees stays one: the rest share their normals."""
    pts = [p for f in faces for p in f[0]]; old = BVHTree.FromPolygons(pts, [(i, i + 1, i + 2) for i in range(0, len(pts), 3)])
    me = bpy.data.meshes.new("light"); me.from_pydata([tuple(p) for p in pts], [], [(i, i + 1, i + 2) for i in range(0, len(pts), 3)]); bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.0004); bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new("light", me); bpy.context.scene.collection.objects.link(ob)
    if ratio < 1: m = ob.modifiers.new("less", "DECIMATE"); m.ratio = ratio
    me2 = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get())); bm = bmesh.new(); bm.from_mesh(me2); bmesh.ops.triangulate(bm, faces=bm.faces); bm.normal_update(); out = []
    for f in bm.faces:
        if f.calc_area() < 2e-7: continue
        c = f.calc_center_median(); q = [v.co.copy() for v in f.verts]; ns, cs = [], []
        for v in f.verts:
            n = V((0, 0, 0))
            for k in v.link_faces:
                if k is f or smooth and k.normal.dot(f.normal) > .788: n += k.normal * k.calc_area()
            ns.append(n.normalized() if n.length > 1e-12 else f.normal.copy()); p = v.co.lerp(c, .2); _, _, i, _ = old.find_nearest(p); a, b, d = faces[i][0]; col = faces[i][2]
            w = [1 / max((p - x).length, 1e-4) for x in (a, b, d)]; cs.append(tuple(sum(x[j] * y for x, y in zip(col, w)) / sum(w) for j in range(3)))
        out.append((q, ns, cs))
    bpy.data.objects.remove(ob); bm.free(); return out


def zealot():
    """{limb: faces} at everyone's height, {"Pupils": faces} that slide on their own, and the axe's {"Paint", "Glow"}."""
    keep, parts = dict(bc.LIMBS), list(g.pieces); who, spot = bc.who, dict(bc.SPOT); g.pieces.clear(); bc.LIMBS.clear(); bc.LIMBS.update(TALL); bc.who = W; bc.SPOT[W] = 0
    try:
        body()
        for s, n in SIDES: leg(s, n); arm(s, n)
        melt(); axe(); g.BRIGHT |= {WHITE, HOT, LAVA}
        g.pieces[:] = [(b, LAVA if c == WHITE and b.endswith("Glow") else c, None if b.endswith("Glow") else t, bm) for b, c, t, bm in g.pieces if bm.verts]; g.GLOWS, g.PLAIN = set(), {p[0] for p in g.pieces}; data = g.finish()
    finally: bc.LIMBS.clear(); bc.LIMBS.update(keep); bc.who = who; bc.SPOT.clear(); bc.SPOT.update(spot); g.pieces[:] = parts
    k, o = 1.02, V((0, .12, 6.2)); key = V((-.45, .6, .66)).normalized()
    for name, faces in data.items():                                                                    # lit from above, and by his own head
        if name.endswith("Glow"): continue
        for i, (p, n, cs) in enumerate(faces):
            d = o - (p[0] + p[1] + p[2]) / 3; near = 0 if name == "Weapon" else max(0, n.dot(d.normalized())) * math.exp(-max(d.length - 1.0, 0) / .95); k0 = .84 + .34 * max(0, n.dot(key)) + .06 * n.z
            faces[i] = (p, n, [tuple(min(1, x * k0 + near * w * (.35 + x)) for x, w in zip(q, (1.0, .36, .06))) for q in cs])
    head, pupils = [], []
    for t, n, c, name in eyes_out(sun_faces()): (pupils if name.startswith("Pupil") else head).append(([p * k + o for p in t], n, c))
    back = [([p * k * .95 + o for p in t], n, c) for t, n, c in moon_faces() if max(p.y for p in t) < .1]
    size = lambda faces: [([p * DOWN for p in t], n, c) for t, n, c in faces]; out = {}
    for name, faces in data.items():
        if not name.startswith("Weapon"): out[name[len(W):]] = size(light(faces, .6 if name.endswith("Glow") else .36))
    out["HeadGlow"] = size(light(head, min(9000 / len(head), 1)) + light(back, min(1200 / len(back), 1))); out["Pupils"] = size(light(pupils, .5))
    # The axe lies in the hand as a gun does: the handle up, the blades ahead, and its middle where
    # GunModels.HOLD says. Its head is made bigger and further up, or it is a toy next to a goblin.
    def big(p, o=V((.02, 0, 2.55))):
        if p.z < -.72: return V((p.x, p.y, -.72 + (p.z + .72) * .8))
        if p.z < .74: return p
        q = o + (p - o) * 1.4 + V((0, 0, .75)); return V((p.x, p.y, q.z)) if math.hypot(p.x, p.y) < .115 else q
    def hold(p): p = big(p); return V((-p.y * DOWN, p.x * DOWN - .12, (p.z - .35) * DOWN - .38))
    blade = {}
    for name, key_, r in (("Weapon", "Paint", .5), ("WeaponGlow", "Glow", 1)):
        blade[key_] = [([hold(p) for p in t], [V((-a.y, a.x, a.z)) for a in n], [(1, 1, 1)] * 3 if key_ == "Glow" else c) for t, n, c in light(data[name], r)]                       # GunMeshes colours what glows
    return out, blade
