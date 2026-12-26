"""
The goblin king, built in Blender with the goblin's toolkit.

    blender -b --python tools/blender_king.py -- [--render DIR] [--out DIR]

Same axes and pipeline as blender_goblin.py. He is exported at the size written here
and the uploader makes him SCALE times bigger, because the packed numbers only
reach 8 studs. Belly, Cape1, Cape2, Crown and Drum are their own bones so they can
swing, wobble, fall off and spin.
"""
import bpy, math, sys, os, traceback
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blender_goblin as g
from blender_goblin import on, R, hull, box, bar, disc, poly, stack, V, rgb
from mathutils import Matrix

SCALE = 2.05
SKIN, SKIN_L, SKIN_D = rgb(90, 146, 52), rgb(140, 190, 74), rgb(54, 100, 42)
BELLY, BELLY_L = rgb(150, 184, 84), rgb(190, 212, 118)
BROW, HAIR = rgb(38, 78, 42), rgb(34, 50, 38)
AMBER, PUPIL, WHITE, DARK, BLIND = g.AMBER, g.PUPIL, g.WHITE, g.DARK, rgb(206, 214, 210)
BONE, BONE_D = rgb(234, 224, 200), rgb(186, 168, 136)
GOLD, GOLD_L, GOLD_D = rgb(236, 172, 48), rgb(255, 212, 96), rgb(168, 106, 36)
RED, RED_L, RED_D = rgb(176, 32, 34), rgb(214, 60, 44), rgb(112, 22, 34)
FUR, FUR_D = rgb(238, 232, 220), rgb(48, 42, 50)
LEATHER, LEATHER_D, STRAP = rgb(128, 72, 42), rgb(84, 50, 38), rgb(58, 36, 32)
SHORTS, SHORTS_L = rgb(44, 36, 58), rgb(64, 54, 84)
STEEL, STEEL_L, STEEL_D = rgb(74, 78, 100), rgb(120, 126, 152), rgb(40, 43, 60)
WOOD, WOOD_L = rgb(158, 70, 32), rgb(206, 106, 44)
GEM, ORANGE, YELLOW = rgb(226, 34, 56), rgb(226, 112, 36), rgb(246, 196, 50)
UPPER, LOWER = .98, .94
GR, GL = V((2.12, .92, 1.86)), V((-2.12, .92, 1.86))


def elbow(a, c, pole):
    d = c - a; n = min(d.length, (UPPER + LOWER) * .99); d.normalize()
    x = (UPPER ** 2 - LOWER ** 2 + n * n) / (2 * n); p = V(pole); p = (p - d * p.dot(d)).normalized()
    return a + d * x + p * math.sqrt(max(0, UPPER ** 2 - x * x))


S = {1: V((1.62, -.06, 3.0)), -1: V((-1.62, -.06, 3.0))}
W = {1: GR + V((.02, -.4, -.04)), -1: GL + V((-.02, -.4, -.04))}
E = {s: elbow(S[s], W[s], (s * .9, -1, -.1)) for s in (1, -1)}
J = {
    "Pelvis": ("Root", "LowerTorso", (0, 0, 1.6)), "Waist": ("LowerTorso", "UpperTorso", (0, -.1, 1.8)),
    "Belly": ("UpperTorso", "Belly", (0, .1, 2.5)), "Head": ("UpperTorso", "Head", (0, .1, 3.4)),
    "EarR": ("Head", "EarRight", (1.16, 0, 4.3)), "EarL": ("Head", "EarLeft", (-1.16, 0, 4.3)),
    "Crown": ("Head", "Crown", (0, -.04, 5.02)), "Cloth": ("LowerTorso", "Loincloth", (0, 1.12, 1.5)),
    "Cape1": ("UpperTorso", "CapeUpper", (0, -1.12, 3.2)), "Cape2": ("CapeUpper", "CapeLower", (0, -1.42, 1.75)),
    "ShoulderR": ("UpperTorso", "RightUpperArm", tuple(S[1])), "ElbowR": ("RightUpperArm", "RightLowerArm", tuple(E[1])),
    "WristR": ("RightLowerArm", "RightHand", tuple(W[1])), "GripR": ("RightHand", "Rifle", tuple(GR)),
    "ShoulderL": ("UpperTorso", "LeftUpperArm", tuple(S[-1])), "ElbowL": ("LeftUpperArm", "LeftLowerArm", tuple(E[-1])),
    "WristL": ("LeftLowerArm", "LeftHand", tuple(W[-1])), "GripL": ("LeftHand", "Launcher", tuple(GL)),
    "Drum": ("Launcher", "Drum", tuple(GL + V((0, .72, .56)))),
    "HipR": ("LowerTorso", "RightUpperLeg", (.8, 0, 1.45)), "KneeR": ("RightUpperLeg", "RightLowerLeg", (.95, .1, .98)),
    "AnkleR": ("RightLowerLeg", "RightFoot", (1.0, -.04, .5)),
    "HipL": ("LowerTorso", "LeftUpperLeg", (-.8, 0, 1.45)), "KneeL": ("LeftUpperLeg", "LeftLowerLeg", (-.95, .1, .98)),
    "AnkleL": ("LeftLowerLeg", "LeftFoot", (-1.0, -.04, .5)),
}


def ell(z, rx, yf, yb, n=12, p=2.5):
    out = []
    for i in range(n):
        a = math.tau * (i + .5) / n; c, s = math.cos(a), math.sin(a)
        out.append((math.copysign(abs(c) ** (2 / p), c) * rx, abs(s) ** (2 / p) * (yf if s > 0 else yb), z))
    return out


def blob(rings, col, bev=.045, top=None, n=12): hull([p for r in rings for p in ell(*r, n=n)], col, bev, None, top)


GUT = [(1.42, 1.1, .95, -.4), (1.72, 1.56, 1.46, -.8), (2.1, 1.74, 1.68, -.95), (2.55, 1.66, 1.56, -.95), (2.95, 1.36, 1.16, -.8), (3.15, 1.0, .8, -.6)]


def gut(x, z):
    """How far forward the belly is at a spot."""
    for a, b in zip(GUT, GUT[1:]):
        if a[0] <= z <= b[0]:
            t = (z - a[0]) / (b[0] - a[0]); rx, yf = a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t
            return yf * max(0, 1 - min(1, abs(x) / rx) ** 2.5) ** .4
    return 0


def head():
    on("Head")
    stack([(5.16, .92, .76, -.84, .26), (4.62, 1.12, .98, -1.0, .34), (3.98, 1.32, 1.04, -1.02, .4), (3.62, 1.34, .98, -.94, .44), (3.32, .95, .68, -.64, .3)], SKIN, .05, top=SKIN_L)
    for s in (-1, 1): hull([(s * x, y, z) for x, y, z in ((.7, .8, 3.35), (1.3, .5, 3.38), (.7, 1.12, 3.6), (1.42, .62, 3.62), (.8, 1.06, 3.95), (1.4, .5, 3.98), (1.3, 0, 3.5), (1.36, 0, 3.9))], SKIN, .05, top=SKIN_L)       # jowls
    blob([(3.12, .74, .98, -.2), (3.3, 1.0, 1.24, -.2), (3.46, 1.02, 1.22, -.2)], SKIN, .05, SKIN_L, 10)                                       # double chin
    hull([(k * x, y, z) for k in (-1, 1) for x, y, z in ((1.0, .7, 3.4), (.8, 1.34, 3.4), (1.06, .7, 3.72), (.88, 1.44, 3.72))], SKIN, .05, top=SKIN_L)   # jaw
    hull([(k * x, y, z) for k in (-1, 1) for x, y, z in ((1.0, .7, 3.88), (.84, 1.24, 3.87), (1.0, .7, 4.14), (.6, 1.16, 4.16))], SKIN, .05, top=SKIN_L)  # lip
    box((0, 1.0, 3.8), (1.84, .58, .24), DARK, .01)
    for i, x in enumerate((-.5, -.3, -.1, .1, .3, .5)): hull([(x + a, 1.34 + b, 3.66) for a in (-.085, .085) for b in (-.05, .04)] + [(x + a, 1.34, 3.86 + (i % 2) * .05) for a in (-.045, .045)], GOLD if i == 3 else BONE_D, .012)
    for s in (-1, 1):
        col, tip = (GOLD, GOLD_L) if s == 1 else (BONE, BONE)
        hull([(s * .76 + a, 1.34 + b, 3.6) for a in (-.16, .16) for b in (-.12, .1)] + [(s * .8 + a, 1.44 + b, 3.95) for a in (-.12, .12) for b in (-.09, .07)] + [(s * .94 + a, 1.42 + b, 4.42) for a in (-.02, .02) for b in (-.02, .02)], BONE, .02)
        if s == 1: hull([(s * .8 + a, 1.43 + b, 3.86) for a in (-.145, .145) for b in (-.115, .095)] + [(s * .85 + a, 1.44 + b, 4.06) for a in (-.115, .115) for b in (-.095, .08)], GOLD, .015)
        eye = Matrix.Translation((s * .6, 1.08, 4.46)) @ R(4, s * -12, s * -9)
        q = lambda x0, x1, z0, z1, y0, y1, c, b=.012: hull([(s * x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)], c, b, eye)
        q(-.34, .42, -.22, .24, -.2, .02, DARK); q(-.29, .36, -.17, .2, -.1, .055, AMBER if s == 1 else BLIND)
        if s == 1: q(-.14, .04, -.17, .2, -.05, .072, PUPIL); hull([(x, y, z) for x in (-.03, .05) for y in (0, .087) for z in (0, .08)], WHITE, .008, eye)
        hull([(s * x, y, z) for x, y, z in ((.12, 1.0, 4.08), (.98, .96, 4.12), (.18, 1.18, 4.1), (.92, 1.1, 4.12), (.18, 1.12, 4.25), (.94, 1.02, 4.27))], SKIN, .03, top=SKIN_L)                    # bag under it
        hull([(s * x, y, z) for x, y, z in ((.08, .92, 4.52), (.08, 1.34, 4.52), (.1, .9, 4.74), (.1, 1.3, 4.76), (1.18, .82, 4.78), (1.12, 1.18, 4.8), (1.2, .8, 5.0), (1.12, 1.12, 5.04))], BROW, .035)
        box((s * .19, 1.58, 4.02), (.15, .1, .08), DARK, .01, (0, s * 12, 0))
    bar((-.82, 1.2, 4.98), (-.5, 1.2, 4.1), .075, .1, rgb(196, 214, 150), .015, (0, 1, 0)); bar((-.48, 1.14, 4.14), (-.4, 1.22, 3.92), .06, .1, rgb(196, 214, 150), .015, (0, 1, 0))       # scar over the blind one
    hull([(k * x, y, z) for k in (-1, 1) for x, y, z in ((.15, .98, 4.62), (.13, 1.28, 4.6), (.42, 1.0, 4.08), (.44, 1.42, 4.1), (.24, 1.68, 4.16), (.28, 1.56, 3.95), (.42, 1.04, 3.95), (.2, 1.54, 4.36))], SKIN, .04, top=SKIN_L)
    for i in range(8):                                                                                                                       # nose ring
        a0, a1 = math.tau * (i + .5) / 8, math.tau * (i + 1.5) / 8; m = Matrix.Translation((0, 1.63, 3.93))
        hull([(math.cos(a) * r, y, math.sin(a) * r) for a in (a0, a1) for r in (.12, .2) for y in (-.045, .045)], GOLD, .01, m)
    for x, y, z, r in ((.78, 1.06, 3.98, .06), (-1.0, .96, 4.6, .06), (.36, 1.5, 4.3, .05), (-1.12, .86, 3.74, .07)): hull([(x + a * r, y, z + b * r) for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1))] + [(x, y + r * 1.4, z)], SKIN_L, .008)
    hull([(x, y, z) for x in (-.18, .18) for y, z in ((1.0, 3.4), (1.38, 3.42))] + [(x, y, 3.02) for x in (-.12, .12) for y in (1.18, 1.44)], HAIR, .03); box((0, 1.33, 3.06), (.3, .32, .13), GOLD, .025); hull([(x, y, 3.0) for x in (-.12, .12) for y in (1.2, 1.44)] + [(0, 1.36, 2.72)], HAIR, .02)
    for s in (-1, 1):
        for y, z, l in ((-.3, 4.7, .5), (-.62, 4.5, .56), (-.8, 4.15, .5)): hull([(s * 1.0 + a, y + b, z + c) for a in (-.14, .1) for b in (-.16, .16) for c in (-.16, .16)] + [(s * (1.0 + l * .6), y - l * .7, z - l * .5)], HAIR, .02)
    for s, name in ((1, "EarRight"), (-1, "EarLeft")):
        on(name); a, t, l, b = V((s * 1.08, 0, 4.66)), V((s * 2.5, -.36, 4.62)), V((s * 1.9, -.2, 4.0)), V((s * 1.14, 0, 3.84))
        hull([p + V((0, y, 0)) for p, ys in ((a, (.08, -.32)), (b, (.13, -.28)), (l, (.04, -.16)), (t, (0, -.04))) for y in ys], SKIN, .03, top=SKIN_L)
        c = (a + t + l + b) / 4; k = lambda p, u: p.lerp(c, u)
        hull([k(p, u) + V((0, y, 0)) for p, u, y0, y1 in ((a, .32, 0, .13), (t, .24, -.06, .04), (l, .2, -.09, .07), (b, .34, 0, .16)) for y in (y0, y1)], SKIN_D, .012)
        for x, z, r in ((1.55, 3.76, .2), (1.86, 3.84, .15)) if s == 1 else ((1.6, 3.74, .22),):
            m = Matrix.Translation((s * x, -.06, z)) @ R(0, 0, 12)
            for i in range(8):
                a0, a1 = math.tau * (i + .5) / 8, math.tau * (i + 1.5) / 8; hull([(math.cos(w) * q, y, math.sin(w) * q) for w in (a0, a1) for q in (r * .6, r) for y in (-.045, .045)], GOLD, .01, m)


def crown():
    on("Crown", Matrix.Translation((0, -.04, 5.0)) @ R(-5, -4, 0)); n = 10; rx, ry = 1.06, 1.0
    at = lambda i, k, z: (math.cos(math.tau * i / n) * rx * k, math.sin(math.tau * i / n) * ry * k, z)
    for i in range(n):
        i0, i1 = i + .02, i + .98
        hull([at(j, k, z) for j in (i, i + 1) for k in (.86, 1) for z in (0, .36)], GOLD, .02, top=GOLD_L)
        for z in (-.04, .34): hull([at(j, k, z + d) for j in (i, i + 1) for k in (.84, 1.05) for d in (0, .09)], GOLD_L if z > 0 else GOLD_D, .015)
        h = (.78, .56)[i % 2]; m = i + .5
        hull([at(j, k, .4) for j in (i + .1, i + .9) for k in (.88, 1)] + [at(m + d, k * 1.06, .4 + h * .6) for d in (-.16, .16) for k in (.92, 1)] + [at(m, 1.1, .4 + h)], GOLD, .02, top=GOLD_L)
        t = V(at(m, 1.12, .44 + h)); hull([t + V(d) * .085 for d in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1.2), (0, 0, -1.2))], GEM if i % 2 else GOLD_L, .012)
        c = V(at(m, .98, .18)); o = V((c.x, c.y, 0)).normalized(); u = V((-o.y, o.x, 0)); r = .12 if i % 2 else .09
        if i != 2: hull([c + u * a * r + V((0, 0, b * r)) for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1))] + [c + o * .1 + u * a * r * .5 + V((0, 0, b * r * .5)) for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1))], GEM, .01)
    skull(Matrix.Translation((0, 1.0, .24)), 1.15)


def skull(m, k=1):
    m = on_m(m, k)
    hull([(x, y, z) for x, z in ((-.2, -.06), (.2, -.06), (-.25, .06), (.25, .06), (-.22, .24), (.22, .24), (-.13, .31), (.13, .31)) for y in (-.12, .08)], BONE, .03, m)
    hull([(x, y, z) for x in (-.13, .13) for z in (-.2, 0) for y in (-.1, .06)], BONE, .02, m)
    for s in (-1, 1): hull([(s * x, y, z) for x, z in ((.04, .02), (.17, -.0), (.18, .13), (.05, .11)) for y in (.03, .095)], DARK, .008, m)
    hull([(x, y, z) for x, z in ((-.03, -.05), (.03, -.05), (0, .02)) for y in (.03, .09)], DARK, 0, m)
    for x in (-.055, .035): hull([(x + a, y, z) for a in (0, .02) for y in (.02, .07) for z in (-.19, -.1)], DARK, 0, m)


def on_m(m, k): return m @ Matrix.Diagonal((k, k, k, 1))


def body():
    on("UpperTorso")
    blob([(1.75, 1.42, 1.0, -.98), (2.3, 1.64, 1.1, -1.12), (2.9, 1.66, .98, -1.1), (3.24, 1.3, .7, -.86), (3.42, .84, .5, -.6)], SKIN, .05, SKIN_L)
    for s in (-1, 1): hull([(s * x, y, z) for x, y, z in ((.04, .9, 3.2), (1.2, .7, 3.18), (.05, 1.44, 2.86), (1.32, 1.1, 2.84), (.12, 1.44, 2.66), (1.16, 1.2, 2.64), (.6, 1.52, 2.7), (.6, .9, 2.6))], SKIN, .045, top=SKIN_L)
    # fur collar
    n = 15
    for i in range(n):
        a = math.tau * (i + .5) / n; c, s_ = math.cos(a), math.sin(a)
        if s_ > .86: continue
        p = V((c * 1.34, s_ * 1.0 - .08, 3.28 + (.1 if s_ < 0 else 0) - .16 * max(0, s_))); o = V((c, s_ * .9, 0)).normalized(); u = V((-o.y, o.x, 0)); w = .33
        hull([p + u * k * w - o * .2 + V((0, 0, z)) for k in (-1, 1) for z in (-.16, .24)] + [p + u * k * w * .9 + o * .2 + V((0, 0, z)) for k in (-1, 1) for z in (-.24, .16)] + [p + o * .36 + V((0, 0, -.34))], FUR, .035)
        if i % 2 == 0: q = p + o * .23 + V((0, 0, .02)); hull([q + u * k * .07 + V((0, 0, z)) + o * d for k in (-1, 1) for z in (-.1, .06) for d in (-.04, .02)], FUR_D, .01)
    # chain and medallion
    for i in range(13):
        t = i / 12; x = -.95 + 1.9 * t; z = 3.1 - .3 * math.sin(t * math.pi); y = 1.06 + .5 * math.sin(t * math.pi) ** .7
        box((x, y, z), (.17, .1, .13) if i % 2 else (.1, .13, .17), GOLD_L if i % 2 else GOLD, .025, (0, 0, -40 * (t - .5)))
    m = Matrix.Translation((0, 1.66, 2.66)); hull([(math.cos(math.tau * (i + .5) / 8) * r, y, math.sin(math.tau * (i + .5) / 8) * r) for i in range(8) for r, y in ((.3, -.05), (.26, .07))], GOLD, .02, m, GOLD_L); skull(Matrix.Translation((0, 1.74, 2.64)), .72)
    for s in (-1, 1): box((s * .98, .99, 3.1), (.36, .2, .34), GOLD, .05, (0, 0, s * -28)); hull([(s * .98 + a * .1, 1.13 + d, 3.1 + b * .1) for a, b, d in ((1, 0, 0), (0, 1, 0), (-1, 0, 0), (0, -1, 0), (0, 0, .08))], GEM, .01)      # cape clasps
    on("Belly")
    blob(GUT, BELLY, .05, BELLY_L)
    y = gut(0, 1.98); hull([(a * .1, y - .1 + d, 1.98 + b * .13) for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1)) for d in (0, .115)], SKIN_D, .01)
    for x, z, a in ((.62, 2.3, 20), (.62, 2.3, 110)): box((x, gut(x, z) + .0, z), (.07, .08, .36), BONE, .015, (0, a, -22))                       # stitched-up hole
    # belt of grenades, from his left shoulder to his right hip
    p = [V((-1.42 + 2.84 * i / 9, 0, 2.52 - .66 * i / 9)) for i in range(10)]
    for v in p: v.y = gut(v.x, v.z) + .04
    for a, b in zip(p, p[1:]): bar(a, b, .32, .1, STRAP, .02, (0, 1, .05))
    for i in range(1, 9):
        a, b = p[i], p[i + 1] if i < 9 else p[i]; d = (p[min(i + 1, 9)] - p[i - 1]).normalized(); o = V((d.y * -1, d.x, 0)).normalized(); o = o if o.y > 0 else -o; u = o.cross(d).normalized(); u = u if u.z > 0 else -u
        c = p[i] + o * .1; q = lambda r0, h0, r1, h1, col: hull([c + u * h + (d * math.cos(math.tau * k / 6) + o * math.sin(math.tau * k / 6)) * r for r, h in ((r0, h0), (r1, h1)) for k in range(6)], col, .012)
        q(.1, -.24, .1, .08, GOLD_D); q(.105, .06, .045, .26, ORANGE if i % 2 else RED_L)
    on("LowerTorso")
    blob([(1.12, 1.22, .86, -.84), (1.5, 1.5, 1.14, -1.04), (1.86, 1.52, 1.1, -1.02)], SHORTS, .05, SHORTS_L)
    blob([(1.42, 1.54, 1.2, -1.09), (1.7, 1.6, 1.24, -1.12)], LEATHER, .035)
    for x in (-1.0, -.7, .7, 1.0): yy = 1.22 * (1 - (abs(x) / 1.58) ** 2.5) ** .4; hull([(x + a * .09, yy + d, 1.55 + b * .09) for a, b, d in ((1, 0, 0), (0, 1, 0), (-1, 0, 0), (0, -1, 0), (0, 0, .1))], GOLD_L, .01)
    hull([(x, y, z) for x, z in ((-.4, 1.4), (.4, 1.4), (-.46, 1.6), (.46, 1.6), (-.3, 1.78), (.3, 1.78)) for y in (1.14, 1.32)], GOLD, .035, top=GOLD_L); skull(Matrix.Translation((0, 1.33, 1.54)), .8)
    box((1.36, .5, 1.3), (.42, .52, .46), LEATHER_D, .05, (0, 0, -30)); box((1.4, .52, 1.47), (.46, .56, .16), LEATHER, .04, (0, 0, -30))
    on("Loincloth")
    f = lambda pts, col, y0=1.1, y1=1.2: hull([(x, y, z) for x, z in pts for y in (y0, y1)], col, .018)
    f([(-.46, 1.5), (.46, 1.5), (-.44, .74), (.44, .74)], RED); f([(.42, .78), (-.42, .78), (0, .5)], RED); f([(-.47, .84), (.47, .84), (-.45, .74), (.45, .74)], GOLD, 1.09, 1.225)
    for s in (-1, 1): f([(s * .47, 1.5), (s * .39, 1.5), (s * .45, .78), (s * .37, .78)], GOLD, 1.09, 1.215)
    hull([(a * .16, y, 1.12 + b * .16) for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1)) for y in (1.1, 1.225)], GOLD_L, .015)


def cape():
    n = 7
    def panel(name, z0, z1, y0, y1, w0, w1, ragged):
        on(name)
        for i in range(n):
            t0, t1 = i / n - .5, (i + 1) / n - .5; d = .1 if i % 2 else 0; cur = lambda t, y: y + (abs(t) * 2) ** 2 * .34
            low = z1 + ((.0, .2, .06, .26, .04, .22, .02)[i] if ragged else -.04); col = RED if i % 2 else RED_D
            pts = [(t * w0, cur(t, y0) - d + k, z0) for t in (t0 - .012, t1 + .012) for k in (0, .1)] + [(t * w1, cur(t, y1) - d + k, low + (.1 if ragged else 0)) for t in (t0 - .012, t1 + .012) for k in (0, .1)]
            if ragged: m = (t0 + t1) / 2; pts += [(m * w1, cur(m, y1) - d + k, low - .12) for k in (0, .1)]
            hull(pts, col, .02, top=RED_L if i % 2 else RED)
        for s in (-1, 1): bar((s * w0 * .5, cur(.5, y0) + .04, z0), (s * w1 * .5, cur(.5, y1) + .04, z1 + .1), .13, .16, GOLD, .02, (0, 1, 0))
    panel("CapeUpper", 3.34, 1.75, -1.16, -1.44, 2.5, 3.3, False); panel("CapeLower", 1.77, .3, -1.44, -1.62, 3.3, 3.8, True)
    on("CapeUpper"); m = Matrix.Translation((0, -1.56, 2.45)) @ R(8, 0, 180)                                                                    # his mark on the back
    for x, h in ((-.3, .34), (0, .46), (.3, .34)): hull([(x + a, y, -.1) for a in (-.17, .17) for y in (0, .09)] + [(x * 1.25, y, h) for y in (0, .09)], GOLD_L, .012, m)
    hull([(x, y, z) for x in (-.48, .48) for y in (0, .1) for z in (-.26, -.06)], GOLD, .015, m)


def limb(a, b, w0, w1, col, up, e0=0, e1=0): d = (b - a).normalized(); bar(a - d * e0, b + d * e1, w0, w0, col, .07, up, w1, w1)


def spike(m, p, r, tip, col=BONE):
    p, t = V(p), V(tip); q = t.normalized().to_track_quat("Z", "Y"); hull([p + q @ V((a * r, b * r, 0)) for a, b in ((1, 1), (-1, 1), (-1, -1), (1, -1))] + [p + t * .5 + q @ V((a * r * .62, b * r * .62, 0)) for a, b in ((1, 1), (-1, 1), (-1, -1), (1, -1))] + [p + t], col, .014, m)


def arms():
    for s, side in ((1, "Right"), (-1, "Left")):
        sh, el, wr = S[s], E[s], W[s]
        on(side + "UpperArm"); limb(sh + V((s * -.1, 0, .05)), el, .98, .84, SKIN, (0, 1, 0), 0, .06)
        d = (el - sh).normalized(); p = sh.lerp(el, .74); bar(p - d * .1, p + d * .1, 1.04, 1.04, GOLD if s == 1 else LEATHER_D, .035, (0, 1, 0))
        m = Matrix.Translation(sh + V((s * .2, .0, .12))) @ R(0, s * 26, 0)
        if s == 1:                                                                                                                          # scrap-iron pauldron
            hull([(x, y, z) for x, y, z in ((-.6, -.6, .3), (-.6, .6, .3), (-.3, -.62, .54), (-.3, .62, .54), (.46, -.66, .42), (.46, .66, .42), (.76, -.72, .0), (.76, .72, .0), (-.5, -.64, -.14), (-.5, .64, -.14))], STEEL, .05, m, STEEL_L)
            hull([(x, y, z) for x in (.46, .8) for y in (-.74, .74) for z in (-.42, .0)], STEEL_D, .045, m)
            for z in (-.42, .02): hull([(x, y, z + k) for x in (.42, .85) for y in (-.79, .79) for k in (-.05, .05)], GOLD, .018, m)
            for y in (-.5, -.17, .17, .5): hull([(.78, y + a * .1, -.2 + b * .1) for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1))] + [(.9, y + a * .04, -.2 + b * .04) for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1))], GOLD_L, .008, m)
            for x, y, t in ((.1, -.4, (.05, -.14, .56)), (.1, .05, (.06, 0, .8)), (.1, .46, (.05, .14, .56)), (.56, -.2, (.44, -.06, .4)), (.56, .3, (.44, .06, .4))): spike(m, (x, y, .4 if x < .3 else .28), .15, t)
        else:                                                                                                                              # a beast's skull
            m = Matrix.Translation(sh + V((-.26, .08, .2))) @ R(-6, -22, 12)
            hull([(x, y, z) for x, y, z in ((-.5, -.56, .1), (.5, -.56, .1), (-.56, .2, .06), (.56, .2, .06), (-.36, -.56, .5), (.36, -.56, .5), (-.4, .1, .54), (.4, .1, .54), (-.3, .34, .4), (.3, .34, .4), (-.44, -.5, -.2), (.44, -.5, -.2), (-.46, .24, -.14), (.46, .24, -.14))], BONE, .05, m)
            hull([(x, y, z) for x, y, z in ((-.32, .2, .34), (.32, .2, .34), (-.26, .92, .12), (.26, .92, .12), (-.36, .2, -.16), (.36, .2, -.16), (-.28, .96, -.14), (.28, .96, -.14))], BONE, .04, m, FUR)
            for k in (-1, 1):
                hull([(k * x, y, z) for x, z in ((.12, .12), (.34, .1), (.38, .32), (.16, .28)) for y in (.2, .4)], DARK, .01, m); hull([(k * x, y, z) for x, z in ((.05, -.02), (.15, -.02), (.08, .1)) for y in (.8, .97)], DARK, .008, m)
                for y in (.36, .58, .82): hull([(k * .3 + a, y + b, -.12) for a in (-.06, .06) for b in (-.07, .07)] + [(k * .32, y, -.36)], BONE_D, .01, m)
                hull([(k * .44 + a, -.16 + b, .3 + c) for a in (-.1, .1) for b in (-.13, .13) for c in (-.12, .12)] + [(k * .78 + a, -.2 + b, .52 + c) for a in (-.07, .07) for b in (-.09, .09) for c in (-.08, .08)], BONE_D, .025, m); hull([(k * .78 + a, -.2 + b, .5 + c) for a in (-.07, .07) for b in (-.09, .09) for c in (-.08, .08)] + [(k * .86, .0, 1.0)], BONE, .02, m)
        on(side + "LowerArm"); limb(el, wr, .88, .76, SKIN, (0, 0, 1), .1, .05); L = lambda t0, t1, w, col, w2=None: bar(el.lerp(wr, t0), el.lerp(wr, t1), w, w, col, .035, (0, 0, 1), w2, w2)
        if s == 1:
            L(.3, .94, 1.04, STEEL, .94); L(.26, .38, 1.12, GOLD); L(.8, .94, 1.04, GOLD)
            o = V((1, -.2, 0)).normalized(); d = (wr - el).normalized()
            for t in (.46, .66): spike(None, el.lerp(wr, t) + o * .46, .11, o * .36)
        else:
            L(.28, .94, 1.0, LEATHER_D, .92); [L(t, t + .08, 1.06, c) for t, c in ((.3, GOLD), (.5, BONE_D), (.66, BONE_D), (.84, GOLD))]
        on(side + "Hand", Matrix.Translation(GR if s == 1 else GL))
        hull([(x, y, z) for x in (-.36, .36) for y, z in ((-.46, -.4), (-.46, .26), (0, .3), (0, -.48))], SKIN, .07, top=SKIN_L)
        for i in range(3): box((0, .2, .13 - i * .25), (.84 - i * .02, .44, .24), SKIN, .055, (0, 0, 0), SKIN_L)
        box((s * -.36, .06, .31), (.22, .62, .21), SKIN, .055, (6, 0, s * 6), SKIN_L)
        for i in (0, 2) if s == 1 else (1,): box((0, .24, .13 - i * .25), (.9, .47, .1), GOLD, .02); hull([(s * .45 + s * d, .3 + a * .08, .13 - i * .25 + b * .08) for a, b, d in ((1, 0, 0), (0, 1, 0), (-1, 0, 0), (0, -1, 0), (0, 0, .09))], GEM, .008)


def ring_glow(name, m, y, c, ro, ri, n=16):
    on(name, m); pt = lambda i, r, yy: (math.cos(math.tau * i / n) * r, yy, c + math.sin(math.tau * i / n) * r); t = []
    for i in range(n): a, b = (1, .76) if i % 2 == 0 else (.76, 1); t += [[pt(i, ro * a, y), pt(i, ri * a, y + .005), pt(i + 1, ri * b, y + .005), pt(i + 1, ro * b, y)]]
    poly(t, g.GLOW)


def rivet(s, x, y, z, r=.085, col=STEEL_L): hull([(s * x, y + a * r, z + b * r) for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1))] + [(s * (x + .08), y + a * r * .5, z + b * r * .5) for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1))], col, .008)


def rifle():
    on("Rifle", Matrix.Translation(GR)); c = (0, .58)
    side = lambda x, pts, col, b=.03, top=None: hull([(i * x, y, z) for i in (-1, 1) for y, z in pts], col, b, top=top)
    side(.17, ((.18, .32), (-.22, .32), (-.34, -.58), (.04, -.62)), WOOD, .04); side(.21, ((-.38, -.54), (.08, -.58), (.05, -.7), (-.4, -.66)), GOLD_D, .025)
    side(.29, ((-.6, .3), (-.6, .8), (-.5, .92), (.82, .92), (.92, .8), (.92, .3), (.8, .24), (-.5, .24)), GOLD, .05, GOLD_L)                       # solid gold, of course
    side(.32, ((-.46, .38), (-.4, .74), (.7, .74), (.78, .64), (.72, .38)), STEEL_D, .025)
    side(.24, ((-.56, .36), (-.56, .84), (-1.02, .72), (-1.1, .08), (-.86, .06)), WOOD, .05, WOOD_L); side(.28, ((-.98, .0), (-1.0, .78), (-1.14, .76), (-1.24, -.02)), GOLD_D, .035); side(.27, ((-.66, .22), (-.66, .88), (-.76, .86), (-.76, .18)), BONE, .025)
    for s in (-1, 1):
        for x0, h in ((-.24, .16), (0, .24), (.24, .16)): hull([(s * x, .16 + x0 + a, .46) for x in (.3, .355) for a in (-.12, .12)] + [(s * x, .16 + x0 * 1.2, .5 + h) for x in (.3, .355)], GOLD_L, .01)
        hull([(s * x, y, z) for x in (.3, .36) for y in (-.2, .52) for z in (.42, .49)], GOLD_L, .01); rivet(s, .3, -.34, .56, .08); rivet(s, .3, .66, .56, .08)
        for i in range(4): hull([(s * x, 1.12 + i * .22 + k, z) for x in (.26, .335) for k in (0, .11) for z in (.44, .76)], STEEL_D, .01)
    bar((0, -.5, .95), (0, .9, .95), .36, .13, STEEL_D, .025, (0, 0, 1))
    for i in range(6): box((0, -.2 + i * .19, 1.05), (.32, .11, .14), STEEL, .02)
    box((0, -.46, 1.12), (.26, .2, .28), GOLD, .035); side(.07, ((1.96, .7), (2.2, .7), (2.12, 1.24), (2.02, 1.24)), GOLD, .02)
    side(.3, ((.88, .32), (.88, .88), (2.0, .82), (2.06, .72), (2.06, .42), (1.96, .34)), WOOD, .05, WOOD_L); side(.33, ((.86, .28), (.86, .92), (1.02, .92), (1.02, .28)), GOLD, .025); side(.32, ((1.9, .32), (1.9, .85), (2.04, .84), (2.04, .34)), GOLD, .025)
    pts = [(.5, .3), (.54, -.1), (.68, -.5), (.92, -.88)]                                                                                  # long banana magazine
    for i in range(3): bar((0, *pts[i]), (0, *pts[i + 1]), .36, .52, STEEL, .03, (0, 1, 0))
    for k in (-.16, 0, .16):
        for i in range(3): a, b = pts[i], pts[i + 1]; bar((0, a[0] + k, a[1]), (0, b[0] + k, b[1]), .42, .06, STEEL_L, .008, (0, 1, 0))
    bar((0, .5, .2), (0, .52, .06), .46, .6, GOLD, .03, (0, 1, 0)); bar((0, .9, -.82), (0, 1.0, -.98), .48, .62, GOLD, .035, (0, 1, 0))
    bar((0, .12, .24), (0, .16, -.02), .12, .07, STEEL_D, .012, (0, 1, 0)); bar((0, .14, -.03), (0, .38, .0), .14, .07, STEEL_D, .012, (0, 0, 1))
    disc(2.02, 2.7, .17, .17, STEEL_D, 8, .02, c); disc(2.2, 2.32, .25, .25, GOLD, 8, .02, c); disc(2.6, 2.7, .28, .34, GOLD, 8, .025, c); disc(2.68, 3.0, .36, .34, STEEL_D, 8, .02, c)
    for i in range(8):
        m = Matrix.Translation((0, 0, .58)) @ R(0, 45 * i, 0); hull([(x, y, z) for x, y, z in ((-.13, 2.68, .24), (.13, 2.68, .24), (-.16, 2.72, .38), (.16, 2.72, .38), (-.1, 2.76, .47), (.1, 2.76, .47), (-.1, 3.0, .44), (.1, 3.0, .44), (-.14, 3.08, .35), (.14, 3.08, .35), (-.1, 3.08, .26), (.1, 3.08, .26))], GOLD if i % 2 else STEEL, .02, m)
    side(.045, ((2.1, .3), (2.1, .06), (2.2, -.04), (3.1, .12), (3.36, .26), (2.3, .3)), STEEL_L, .02); side(.1, ((2.0, .4), (2.0, .04), (2.16, .0), (2.16, .4)), GOLD_D, .02)             # bayonet
    ring_glow("RifleGlow", Matrix.Translation(GR), 3.02, .58, .29, .16)


def launcher():
    on("Launcher", Matrix.Translation(GL)); c = (0, .56)
    side = lambda x, pts, col, b=.03, top=None: hull([(i * x, y, z) for i in (-1, 1) for y, z in pts], col, b, top=top)
    side(.17, ((.18, .32), (-.22, .32), (-.34, -.58), (.04, -.62)), STRAP, .04); side(.21, ((-.38, -.54), (.08, -.58), (.05, -.7), (-.4, -.66)), STEEL, .025)
    side(.3, ((-.7, .26), (-.7, .78), (-.56, .92), (.3, .92), (.34, .24)), STEEL_D, .05, STEEL); side(.33, ((-.5, .34), (-.46, .76), (.14, .76), (.18, .34)), RED, .025, RED_L)
    side(.28, ((-.66, .2), (-.66, .84), (-.92, .78), (-1.0, .14)), LEATHER, .05); side(.31, ((-.9, .08), (-.9, .84), (-1.04, .82), (-1.14, .06)), LEATHER_D, .035)
    for s in (-1, 1):
        for i in range(3): hull([(s * x, -.38 + i * .18 + y, z) for x in (.3, .36) for y, z in ((0, .4), (.09, .4), (.12, .7), (.21, .7))], YELLOW, .01)
        rivet(s, .28, -.6, .5, .07, GOLD)
    bar((0, -.4, .98), (0, 1.44, 1.24), .24, .14, STEEL_D, .03, (0, 0, 1)); box((0, 1.4, 1.12), (.24, .2, .34), STEEL_D, .03); box((0, -.34, 1.12), (.26, .24, .24), GOLD, .035); box((0, 1.4, 1.4), (.14, .16, .26), GOLD, .025)
    bar((0, .1, .3), (0, 1.3, -.06), .26, .13, STEEL_D, .03, (0, 0, 1)); bar((0, 1.24, .2), (0, 1.3, -.08), .3, .18, STEEL_D, .03, (0, 1, 0))
    bar((0, .12, .24), (0, .16, -.02), .12, .07, STEEL_D, .012, (0, 1, 0)); bar((0, .14, -.03), (0, .38, .0), .14, .07, STEEL_D, .012, (0, 0, 1))
    disc(1.14, 1.3, .5, .54, GOLD, 10, .025, c); disc(1.26, 2.1, .4, .44, STEEL, 10, .03, c)
    for y in (1.46, 1.78): disc(y, y + .12, .49, .49, STEEL_D, 10, .02, c)
    disc(2.02, 2.22, .5, .6, GOLD, 10, .025, c); disc(2.18, 2.5, .6, .56, RED, 10, .03, c)
    for i in range(10):                                                                                                                    # a ring of teeth round the mouth
        m = Matrix.Translation((0, 0, .56)) @ R(0, 36 * i, 0); hull([(x, 2.42 + y, z) for x in (-.13, .13) for y in (0, .1) for z in (.38, .56)] + [(0, 2.9, .4)], BONE, .015, m)
    for s in (-1, 1):                                                                                                                      # angry eyes painted on the barrel
        m = Matrix.Translation((0, 2.34, .56)) @ R(0, s * 52, 0); hull([(x, y, z) for x in (-.15, .15) for y, z in ((-.1, .54), (-.1, .7), (.12, .54), (.08, .66))], AMBER, .012, m); hull([(x, y, z) for x in (-.04, .04) for y, z in ((-.06, .6), (-.06, .715), (.135, .54), (.1, .68))], PUPIL, .006, m)
    ring_glow("LauncherGlow", Matrix.Translation(GL), 2.515, .56, .44, .24)
    on("Drum", Matrix.Translation(GL)); disc(.38, .5, .5, .6, GOLD_D, 12, .02, c); disc(.48, 1.0, .58, .58, STEEL, 12, .03, c); disc(.98, 1.1, .6, .52, GOLD_D, 12, .02, c)
    for i in range(6):
        a = math.tau * (i + .25) / 6; k = (c[0] + math.cos(a) * .44, c[1] + math.sin(a) * .44); disc(.42, 1.06, .21, .21, STEEL_L if i % 2 else STEEL, 8, .02, k); disc(1.04, 1.2, .16, .08, ORANGE, 8, .015, k); disc(.33, .46, .15, .15, GOLD, 8, .012, k)


def legs():
    for s, side in ((1, "Right"), (-1, "Left")):
        k = side[0]; hip, kn, an = [V(J[j + k][2]) for j in ("Hip", "Knee", "Ankle")]
        on(side + "UpperLeg")
        hull([(s * x, y, z) for x, y, z in ((.06, .8, 1.66), (1.3, .7, 1.66), (.06, -.78, 1.66), (1.3, -.7, 1.66), (.22, .78, .98), (1.62, .72, .92), (.22, -.7, .98), (1.6, -.66, .92), (1.52, 0, 1.6), (1.72, .04, .95))], SHORTS, .055, top=SHORTS_L)
        hull([(s * x, y, z) for x, y, z in ((.18, .82, 1.02), (1.66, .76, .97), (.18, -.74, 1.02), (1.64, -.7, .97), (.18, .82, .88), (1.68, .76, .83), (.18, -.74, .88), (1.66, -.7, .83), (1.77, .04, .97), (1.78, .04, .84))], GOLD_D, .03)
        box((s * 1.2, .74, 1.24), (.34, .1, .3), RED_D, .02, (6, s * 8, s * -4))
        on(side + "LowerLeg"); bar(kn + V((0, -.02, .16)), an + V((0, .02, -.04)), .98, 1.0, SKIN, .06, (0, 1, 0), .92, .94)
        box((an.x, an.y + .02, .66), (1.12, 1.12, .16), LEATHER, .035, (0, s * 7, 0)); box((an.x, an.y + .02, .5), (1.08, 1.08, .14), LEATHER_D, .035, (0, s * -6, 0))
        on(side + "Foot", Matrix.Translation((an.x, an.y, 0)) @ R(0, 0, -s * 14))
        hull([(x, y, z) for x, y in ((-.58, -.56), (.58, -.56), (-.72, .3), (.72, .3), (-.72, 1.1), (.72, 1.1), (-.58, 1.26), (.58, 1.26)) for z in (0, .18)], STRAP, .035, top=LEATHER_D)
        hull([(x, y, z) for x, y, z in ((-.48, -.46, .16), (.48, -.46, .16), (-.46, -.42, .62), (.46, -.42, .62), (-.6, .7, .16), (.6, .7, .16), (-.54, .62, .46), (.54, .62, .46), (-.42, .14, .68), (.42, .14, .68))], SKIN, .055, top=SKIN_L)
        for i in (-1, 0, 1): box((i * .41, .9 + (0 if i else .06), .36), (.4, .56, .4), SKIN, .06, (0, 0, 0), SKIN_L); box((i * .41, 1.16 + (0 if i else .06), .35), (.24, .12, .18), BONE_D, .025)
        bar((-.63, .42, .36), (.63, .42, .36), .24, .58, LEATHER, .035, (0, 0, 1)); box((s * .41, .82, .36), (.45, .14, .45), GOLD, .025)


def tint():
    for n, c in (("RifleGlow", (1, .13, .03, 1)), ("LauncherGlow", (.25, 1, .05, 1))): b = bpy.data.materials[n].node_tree.nodes["Principled BSDF"]; b.inputs["Emission Color"].default_value = c; b.inputs["Emission Strength"].default_value = 6


def main():
    a = sys.argv[sys.argv.index("--") + 1:]; bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.preferences.addon_enable(module="cycles")
    opt = dict(zip(a[::2], a[1::2])); log = opt.get("--log")
    try:
        g.J = J; g.GLOWS = {"RifleGlow", "LauncherGlow"}; g.PLAIN = {"RifleGlow", "LauncherGlow", "Rifle", "Launcher", "Drum", "Crown"}
        g.BRIGHT |= {BONE, FUR, GOLD_L, GEM, BLIND}
        for f in (head, crown, body, cape, arms, rifle, launcher, legs): f()
        data = g.finish(); g.CENTRE, g.LENS = 2.9, 48
        msg = "tris %d %s" % (sum(map(len, data.values())), {k: len(v) for k, v in data.items()})
        if "--out" in opt: g.export(data, opt["--out"])
        if "--render" in opt: g.render(data, opt["--render"], tint)
    except Exception: msg = traceback.format_exc()
    if log: open(log, "w").write(msg)
    print(msg)


if __name__ == "__main__": main()
