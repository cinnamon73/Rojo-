"""
The goblin catapult, built in Blender with the goblin's toolkit.

    blender -b --python tools/blender_catapult.py -- [--render DIR] [--out DIR]

Same axes and pipeline as blender_goblin.py. Three things in one rig: the machine,
the engineer who pushes and winds it (joints start with C), and the goblin sitting
in the bucket (Rider). It is modelled wound back and loaded, so that is its rest pose.
"""
import bpy, math, sys, os, traceback
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blender_goblin as g
from blender_goblin import on, R, hull, box, bar, disc, poly, frame, stack, V, rgb
from mathutils import Matrix

WOOD, WOOD_L, WOOD_D = rgb(134, 82, 48), rgb(172, 112, 66), rgb(88, 52, 36)
PLANK, PLANK_L = rgb(112, 68, 44), rgb(146, 94, 58)
IRON, IRON_L, IRON_D = rgb(66, 68, 88), rgb(104, 108, 134), rgb(40, 41, 56)
BRASS, BOLT = rgb(236, 172, 60), rgb(150, 162, 190)
RED, RED_L, RED_D = rgb(196, 46, 28), rgb(228, 78, 42), rgb(138, 32, 26)
ROPE, ROPE_D = rgb(204, 168, 108), rgb(158, 122, 74)
BONE, BONE_D, DARK = rgb(234, 224, 200), rgb(186, 168, 136), rgb(32, 26, 32)
LEATHER, LEATHER_D, STRAP = rgb(128, 72, 42), rgb(84, 50, 38), rgb(58, 36, 32)
ORANGE, GLASS = rgb(220, 112, 36), rgb(255, 196, 84)
SKIN, SKIN_L = g.SKIN, g.SKIN_L

PIVOT = V((0, .9, 2.0)); BUCKET = V((0, -3.75, 3.55))          # the arm turns about PIVOT
CREW = Matrix.Translation((-2.75, -4.35, 0)) @ Matrix.Scale(.86, 4)
RIDER = Matrix.Translation((0, -3.75, 3.62)) @ Matrix.Scale(.78, 4)
WHEELS = {"FL": (-2.5, 2.0), "FR": (2.5, 2.0), "BL": (-2.5, -1.9), "BR": (2.5, -1.9)}; RADIUS = 1.2

J = {"Base": ("Root", "Frame", (0, 0, 1.4)), "Arm": ("Frame", "ThrowArm", tuple(PIVOT)), "Drum": ("Frame", "Drum", (0, -2.55, 2.25)),
     "Flag": ("Frame", "Flag", (1.62, .55, 6.0)), "Lantern": ("Frame", "Lantern", (-1.95, 1.05, 4.05)),
     "Rider": ("ThrowArm", "RiderBody", tuple(RIDER @ V((0, 0, .5)))),
     "RiderArmL": ("RiderBody", "RiderLeftArm", tuple(RIDER @ V((-.78, .1, 1.55)))), "RiderArmR": ("RiderBody", "RiderRightArm", tuple(RIDER @ V((.78, .1, 1.55))))}
for k, (x, y) in WHEELS.items(): J["Wheel" + k] = ("Frame", "Wheel" + k, (x, y, RADIUS))


def rivet(x, y, z, axis="x", s=1, r=.1, col=BOLT):
    def p(a, b, h): return {"x": (x + s * h, y + a, z + b), "y": (x + a, y + s * h, z + b), "z": (x + a, y + b, z + s * h)}[axis]
    q = ((1, 0), (0, 1), (-1, 0), (0, -1)); hull([p(a * r, b * r, 0) for a, b in q] + [p(a * r * .5, b * r * .5, .08) for a, b in q], col, .008)


def skull(m, k=1):
    m = m @ Matrix.Scale(k, 4)
    hull([(x, y, z) for x, z in ((-.2, -.06), (.2, -.06), (-.25, .06), (.25, .06), (-.22, .24), (.22, .24), (-.13, .31), (.13, .31)) for y in (-.12, .07)], BONE, .03, m)
    hull([(x, y, z) for x in (-.13, .13) for z in (-.2, 0) for y in (-.1, .05)], BONE, .02, m)
    for s in (-1, 1): hull([(s * x, y, z) for x, z in ((.04, .02), (.17, -.0), (.18, .13), (.05, .11)) for y in (.03, .085)], DARK, .008, m)
    hull([(x, y, z) for x, z in ((-.03, -.05), (.03, -.05), (0, .02)) for y in (.03, .08)], DARK, 0, m)
    for x in (-.055, .035): hull([(x + a, y, z) for a in (0, .02) for y in (.02, .06) for z in (-.19, -.1)], DARK, 0, m)


def coil(a, b, r, n, col=ROPE, width=None):
    """Rope wound round the line from a to b."""
    a, b = V(a), V(b); d = b - a
    for i in range(n):
        c = a + d * (i + .5) / n; h = d * (.46 / n)
        bar(c - h, c + h, r * 2, r * 2, col if i % 2 else ROPE_D, r * .5, (0, 1, 0) if abs(d.normalized().y) < .9 else (0, 0, 1))


def machine():
    on("Frame")
    for s in (-1, 1):
        x = s * 1.6
        bar((x, -3.1, 1.45), (x, 3.0, 1.45), .52, .62, WOOD, .06, (0, 0, 1))                                                     # rails
        for y in (-2.7, -.7, 2.55): bar((x, y - .13, 1.45), (x, y + .13, 1.45), .62, .72, IRON, .03, (0, 0, 1)); rivet(x + s * .31, y, 1.45, "x", s)
        hull([(x + a * .3, y + b, z) for a in (-1, 1) for b in (-.18, .18) for y, z in ((3.0, 1.2), (3.0, 1.72))] + [(x, 3.5, 1.46)], IRON, .03, None, IRON_L)
        # uprights, leaning together, with a brace
        bar((x, -.9, 1.7), (x, .62, 5.35), .42, .46, WOOD, .055, (0, 1, 0)); bar((x, 2.2, 1.7), (x, .7, 5.35), .42, .46, WOOD, .055, (0, 1, 0))
        bar((x, -.35, 3.0), (x, 1.75, 2.95), .3, .3, WOOD_D, .04, (0, 0, 1))
        bar((x, .66, 4.95), (x, .66, 5.75), .56, .74, IRON, .05, (0, 1, 0)); rivet(x + s * .28, .66, 5.5, "x", s, .12, BRASS); rivet(x + s * .28, .66, 5.15, "x", s, .12, BRASS)
        for y, z in ((-.74, 1.98), (2.05, 1.98)): box((x, y, z), (.54, .62, .5), IRON, .04, (22 if y < 0 else -22, 0, 0)); rivet(x + s * .27, y, z, "x", s)
        # the twisted rope that throws the arm
        coil((s * .42, .9, 2.0), (s * 1.36, .9, 2.0), .36, 5); disc_x(s * 1.86, s * 2.02, .9, 2.0, .42, BRASS); disc_x(s * 2.0, s * 2.1, .9, 2.0, .2, IRON)
        # round shields hung on the sides
        for y, a, b in ((-.05, RED, BONE),):
            disc_x(x + s * .3, x + s * .4, y + .1, 2.55, .78, IRON); disc_x(x + s * .36, x + s * .48, y + .1, 2.55, .64, a); disc_x(x + s * .44, x + s * .62, y + .1, 2.55, .22, BRASS)
    for y, z in ((-2.95, 1.45), (-1.0, 1.42), (2.35, 1.45)): bar((-1.7, y, z), (1.7, y, z), .5, .44, WOOD_D, .05, (0, 0, 1))
    for i in range(4): bar((-1.2 + i * .8, -.75, 1.68), (-1.2 + i * .8, 2.2, 1.68), .72, .12, (PLANK, PLANK_L)[i % 2], .02, (0, 0, 1))
    for y in (2.0, -1.9): bar((-2.5, y, RADIUS), (2.5, y, RADIUS), .3, .3, IRON_D, .06, (0, 0, 1))
    # crossbar the arm slams into, padded
    bar((-2.05, .62, 5.42), (2.05, .62, 5.42), .5, .5, WOOD, .06, (0, 0, 1)); bar((-.72, .56, 5.42), (.72, .56, 5.42), .74, .74, RED, .1, (0, 0, 1)); coil((-.98, .58, 5.42), (-.72, .58, 5.42), .4, 2); coil((.72, .58, 5.42), (.98, .58, 5.42), .4, 2)
    for s in (-1, 1): box((s * 2.1, .62, 5.42), (.2, .62, .62), IRON, .05)
    # front: a wedge of planks with teeth, like a jaw
    for i in range(5):
        x = -1.6 + i * .8; h = 3.2 - .16 * abs(i - 2) ** 1.5
        bar((x, 2.98, 1.1), (x, 3.3 - .5, h), .76, .2, (PLANK_L, PLANK)[i % 2], .035, (0, 1, 0))
        hull([(x + a * .36, 2.75 + b, h - .06) for a in (-1, 1) for b in (-.1, .1)] + [(x, 2.75, h + .55)], (PLANK_L, PLANK)[i % 2], .03)
        hull([(x + a * .17, 3.05, 1.18 + b * .17) for a in (-1, 1) for b in (-1, 1)] + [(x + a * .1, 3.5, 1.3 + b * .1) for a in (-1, 1) for b in (-1, 1)] + [(x, 3.95, 1.62)], BONE, .02)
    bar((-2.0, 3.08, 1.18), (2.0, 3.08, 1.18), .34, .16, IRON, .035, (0, 1, 0)); bar((-1.95, 2.95, 2.5), (1.95, 2.95, 2.5), .26, .14, IRON, .035, (0, 1, 0))
    for i in range(5): rivet(-1.6 + i * .8, 3.0, 2.5, "y", 1, .09, BRASS)
    for s in (-1, 1):                                                                                                       # painted eyes
        m = Matrix.Translation((s * .82, 3.06, 2.0)) @ R(8, 0, s * 0) @ R(0, s * 16, 0)
        hull([(x, y, z) for x, z in ((-.46, .1), (.46, .1), (.3, -.24), (-.3, -.24)) for y in (-.05, .03)], RED_L, .015, m); hull([(x, y, z) for x in (-.09, .09) for z in (-.2, .08) for y in (0, .06)], DARK, .01, m)
    skull(Matrix.Translation((0, 3.06, 2.52)), 1.7)
    # rear bar the engineer pushes
    for s in (-1, 1): bar((s * 1.6, -2.95, 1.5), (s * 1.6, -3.3, 2.3), .3, .3, WOOD_D, .04, (0, 1, 0))
    bar((-3.75, -3.3, 2.42), (-1.45, -3.3, 2.42), .24, .24, WOOD_L, .05, (0, 0, 1)); bar((1.45, -3.3, 2.42), (2.4, -3.3, 2.42), .24, .24, WOOD_L, .05, (0, 0, 1))
    coil((-3.5, -3.3, 2.42), (-1.95, -3.3, 2.42), .16, 7)
    for s in (-1, 1): box((s * 1.6, -2.55, 2.12), (.34, .5, .95), IRON, .05); rivet(s * 1.77, -2.55, 2.3, "x", s, .12, BRASS)      # winch cheeks
    # pole and lantern arm
    bar((1.62, .55, 5.6), (1.62, .55, 8.2), .16, .16, WOOD_D, .03); hull([(1.62 + a * .13, .55 + b * .13, 8.15) for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1))] + [(1.62, .55, 8.6)], BRASS, .015)
    bar((-1.6, 1.05, 4.2), (-2.2, 1.05, 4.3), .13, .13, IRON, .025, (0, 0, 1))
    # spare stones and a barrel of nails, for show
    box((.9, 1.6, 1.98), (.62, .56, .5), rgb(112, 112, 120), .13, (8, 20, 30)); box((.42, 1.8, 1.92), (.44, .4, .36), rgb(134, 132, 138), .1, (0, 10, 50))
    on("Drum")
    bar((-1.4, -2.55, 2.25), (1.4, -2.55, 2.25), .42, .42, WOOD, .1, (0, 0, 1)); coil((-.8, -2.55, 2.25), (.8, -2.55, 2.25), .32, 8)
    bar((-1.4, -2.55, 2.25), (-2.15, -2.55, 2.25), .16, .16, IRON, .03, (0, 0, 1)); bar((-2.1, -2.55, 2.25), (-2.1, -2.55, 2.98), .16, .13, IRON, .03, (1, 0, 0)); bar((-2.1, -2.55, 2.92), (-2.75, -2.55, 2.92), .2, .2, WOOD_L, .05, (0, 0, 1))
    disc_x(1.72, 1.86, -2.55, 2.25, .5, BRASS)
    for i in range(8): a = math.tau * i / 8; hull([(x, -2.55 + math.cos(a + k) * r, 2.25 + math.sin(a + k) * r) for x in (1.74, 1.84) for k, r in ((-.16, .46), (.16, .46), (0, .66))], BRASS, .01)


def disc_x(x0, x1, y, z, r, col, n=10, bev=.03, r1=None):
    hull([(x, y + math.cos(math.tau * (i + .5) / n) * q, z + math.sin(math.tau * (i + .5) / n) * q) for x, q in ((x0, r), (x1, r1 or r * .94)) for i in range(n)], col, bev)


def wheels():
    for k, (x, y) in WHEELS.items():
        on("Wheel" + k); s = 1 if x > 0 else -1; n = 12
        for i in range(n):                                                                                                   # iron tyre with studs, wooden felloe
            a0, a1 = math.tau * (i - .5) / n, math.tau * (i + .5) / n; c = lambda a, r, w: (x + w, y + math.cos(a) * r, RADIUS + math.sin(a) * r)
            hull([c(a, r, w) for a in (a0, a1) for r in (RADIUS - .1, RADIUS) for w in (-.24, .24)], IRON, .02)
            hull([c(a, r, w) for a in (a0, a1) for r in (.8, RADIUS - .08) for w in (-.2, .2)], (WOOD, WOOD_L)[i % 2], .025)
        for i in range(6):
            a = math.tau * i / 6; bar((x, y + math.cos(a) * .2, RADIUS + math.sin(a) * .2), (x, y + math.cos(a) * .9, RADIUS + math.sin(a) * .9), .24, .2, WOOD_D, .03, (1, 0, 0))
        disc_x(x - s * .26, x + s * .34, y, RADIUS, .36, IRON); disc_x(x + s * .3, x + s * .5, y, RADIUS, .2, BRASS, 8, .02, .12)


def arm():
    on("ThrowArm"); d = (BUCKET - PIVOT).normalized(); up = V((0, d.z, -d.y)) if d.y < 0 else V((0, 0, 1)); up = V((0, -d.z, d.y)); up = up if up.z > 0 else -up
    at = lambda t, h=0: PIVOT + d * t + up * h; L = (BUCKET - PIVOT).length
    bar(at(-.5), at(L - .5), .56, .6, WOOD, .07, up, .42, .42); coil(at(-.34), at(.34), .42, 3)
    for t in (1.0, 2.2, 3.4): w = .64 - t * .035; bar(at(t - .1), at(t + .1), w, w + .04, IRON, .03, up); rivet(*at(t, w / 2 + .01), "z", 1, .08)
    coil(at(2.62), at(3.1), .33, 4)
    bar(at(1.6, .3), at(1.6, .62), .12, .34, BRASS, .03, d)                                                                       # ring the winch hooks
    # bucket: a ring of staves on a round floor
    m = Matrix.Translation(BUCKET) @ R(0, 0, 0); n = 10; ring = lambda i, r, z: (math.cos(math.tau * i / n) * r, math.sin(math.tau * i / n) * r, z)
    hull([ring(i + .5, r, z) for i in range(n) for r, z in ((.6, -.42), (.84, -.2))], PLANK, .03, m)
    for i in range(n):
        hull([ring(i + k, r, z) for k in (.03, .97) for r, z in ((.72, -.34), (.84, -.34), (1.02, .42), (1.14, .42))], (WOOD_L, PLANK_L)[i % 2], .025, m)
        hull([ring(i + k, r, z) for k in (0, 1) for r, z in ((1.0, .2), (1.1, .14), (1.06, .36), (1.17, .34))], IRON, .018, m)
        hull([ring(i + k, r, z) for k in (0, 1) for r, z in ((.8, -.28), (.88, -.28), (.86, -.1), (.95, -.12))], IRON, .018, m)


def cloth():
    on("Flag"); w = .035
    f = lambda pts, col: hull([(1.62 + s * w, y, z) for y, z in pts for s in (-1, 1)], col, .012)
    f([(.46, 8.0), (.46, 6.7), (-.5, 7.9), (-.5, 6.72)], RED); f([(-.48, 7.9), (-.48, 6.72), (-1.35, 8.02), (-1.35, 6.9)], RED_L); f([(-1.33, 8.02), (-1.33, 7.5), (-2.1, 7.95)], RED); f([(-1.33, 7.45), (-1.33, 6.9), (-1.95, 6.98)], RED)
    for s in (-1, 1): skull(Matrix.Translation((1.62 + s * .03, -.35, 7.3)) @ R(0, 0, -90 * s), 1.35)
    on("Lantern"); x, y = -2.12, 1.05
    bar((x, y, 4.22), (x, y, 3.95), .05, .05, IRON, .008); box((x, y, 3.9), (.42, .42, .12), IRON, .03, taper=(.5, .5)); box((x, y, 3.3), (.44, .44, .1), IRON, .02)
    for a in (-1, 1):
        for b in (-1, 1): box((x + a * .17, y + b * .17, 3.6), (.06, .06, .56), IRON, .01)
    box((x, y, 3.58), (.26, .26, .42), GLASS, .05)


def crew():
    start = len(g.pieces)
    g.head(); g.pieces[start:] = [p for p in g.pieces[start:] if p[1] != g.HAIR]
    on("Head")
    stack([(4.92, 1.24, .96, -1.02, .36), (5.22, 1.1, .82, -.9, .32), (5.5, .72, .5, -.6, .24)], LEATHER, .05, top=rgb(160, 98, 58)); stack([(4.86, 1.3, 1.02, -1.08, .38), (5.0, 1.29, 1.0, -1.06, .38)], LEATHER_D, .03)
    hull([(x, y, z) for x in (-.12, .12) for y, z in ((.86, 5.12), (.5, 5.52), (-.6, 5.52), (-.94, 5.1), (.5, 5.6), (-.6, 5.6))], LEATHER_D, .02)
    for s in (-1, 1):
        disc(.96, 1.2, .37, .33, BRASS, 10, .03, (s * .44, 5.14)); disc(1.16, 1.24, .25, .23, GLASS, 10, .01, (s * .44, 5.14)); hull([(s * .44 + a, 1.25, 5.14 + b) for a, b in ((-.12, .02), (-.02, .13), (-.06, .15), (-.15, .06))] + [(s * .44 - .08, 1.23, 5.22)], g.WHITE, 0)
        box((s * 1.16, .42, 5.1), (.18, .9, .2), STRAP, .03, (0, 0, s * -16)); hull([(s * x, y, z) for x, y, z in ((1.12, -.1, 4.9), (1.3, -.1, 4.9), (1.12, .3, 4.9), (1.3, .3, 4.9), (1.2, 0, 4.0), (1.31, 0, 4.0), (1.2, .2, 4.0), (1.31, .2, 4.0))], LEATHER, .03)
    g.body(); g.arms(); g.legs()
    on("UpperTorso")                                                                                                            # mallet slung on his back
    bar((1.0, -.98, 1.5), (-.62, -.98, 2.92), .17, .17, WOOD_L, .03, (0, 1, 0)); m = Matrix.Translation((-.68, -1.0, 2.98)) @ R(0, 41, 0) @ Matrix.Scale(.82, 4)
    for z0, z1, w, c in ((-.5, .5, .5, IRON), (-.56, -.36, .6, IRON_L), (.36, .56, .6, IRON_L)): hull([(a * w / 2, b * w / 2, z) for a in (-1, 1) for b in (-1, 1) for z in (z0, z1)], c, .04, m @ R(0, 90, 0))
    for i in range(start, len(g.pieces)): b, c, t, bm = g.pieces[i]; bm.transform(CREW); g.pieces[i] = ("Crew" + b, c, t, bm)


def rider():
    start = len(g.pieces); g.head(); drop = {g.HAIR}
    keep = [(b, c, t, bm) for b, c, t, bm in g.pieces[start:] if c not in drop]
    for b, c, t, bm in keep: bm.transform(Matrix.Translation((0, .1, -1.75)))
    g.pieces[start:] = [("RiderBody", c, t, bm) for b, c, t, bm in keep]; body = len(g.pieces); on("RiderBody")
    # a cooking pot for a helmet, with one horn bent
    stack([(3.02, 1.38, 1.16, -1.1, .42), (3.3, 1.34, 1.1, -1.06, .42), (3.9, 1.06, .8, -.8, .36), (4.12, .7, .5, -.5, .24)], IRON, .06, top=IRON_L); stack([(2.96, 1.46, 1.24, -1.18, .44), (3.12, 1.46, 1.24, -1.18, .44)], IRON_D, .035)
    box((0, 0, 4.18), (.3, .3, .2), BRASS, .05)
    for s in (-1, 1): hull([(s * 1.16, a * .2, 3.5 + b * .2) for a in (-1, 1) for b in (-1, 1)] + [(s * 1.62, a * .14, 3.72 + b * .14) for a in (-1, 1) for b in (-1, 1)], BONE, .03); hull([(s * 1.58, a * .15, 3.72 + b * .15) for a in (-1, 1) for b in (-1, 1)] + [(s * (1.78 if s > 0 else 2.1), 0, 4.4 if s > 0 else 3.9)], BONE, .02)
    for i in range(5): rivet(-.9 + i * .45, 1.22 - .05 * abs(i - 2), 3.04, "y", 1, .08, BRASS)
    stack([(.1, .8, .66, -.62, .24), (.8, .96, .72, -.7, .26), (1.5, .8, .5, -.56, .22), (1.75, .5, .36, -.4, .14)], SKIN, .045, top=SKIN_L); stack([(.0, .86, .7, -.66, .24), (.42, .92, .74, -.7, .26)], g.NAVY, .04)
    stack([(1.42, .84, .66, -.66, .28), (1.74, .7, .56, -.56, .26)], RED, .05, top=RED_L); bar((-.7, .5, 1.4), (.8, .68, .6), .26, .12, STRAP, .03, (0, 1, 0))
    for s in (-1, 1): bar((s * .5, .3, .4), (s * .62, 1.02, .95), .5, .5, g.NAVY, .06, (0, 0, 1)); box((s * .62, 1.12, .84), (.46, .3, .5), SKIN, .07, (0, 0, 0), SKIN_L)
    for s, n in ((1, "RiderRightArm"), (-1, "RiderLeftArm")):
        on(n); a, e, w = V((s * .78, .1, 1.55)), V((s * 1.5, .1, 1.3)), V((s * 1.86, .2, 2.0))
        bar(a, e, .44, .44, SKIN, .06, (0, 1, 0)); bar(e, w, .42, .42, SKIN, .06, (0, 1, 0)); bar(e.lerp(w, .3), e.lerp(w, .8), .56, .56, LEATHER_D, .04, (0, 1, 0)); box(w + V((s * .04, 0, .18)), (.5, .5, .46), SKIN, .07, (0, s * 14, 0), SKIN_L)
        for i in range(3): box(w + V((s * .06, .18 - i * .18, .46)), (.36, .16, .26), SKIN, .045, (0, s * 14, 0), SKIN_L)
    for i in range(start, len(g.pieces)): g.pieces[i][3].transform(RIDER)


def main():
    a = sys.argv[sys.argv.index("--") + 1:]; bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.preferences.addon_enable(module="cycles")
    opt = dict(zip(a[::2], a[1::2])); log = opt.get("--log")
    try:
        for f in (machine, wheels, arm, cloth, crew, rider): f()
        g.BRIGHT |= {BONE, GLASS}; g.PLAIN = {"Frame", "Drum", "ThrowArm"} | {"Wheel" + k for k in WHEELS}
        for k, (p, b, at) in list(g.J.items()):
            if k != "Grip": J["C" + k] = ("Root" if p == "Root" else "Crew" + p, "Crew" + b, tuple(CREW @ V(at)))
        # One script cannot hold the whole frame, so it is three pieces that never part.
        n = [i for i, p in enumerate(g.pieces) if p[0] == "Frame"]
        for k, i in enumerate(n):
            part = k * 3 // len(n)
            if part: b, c, t, bm = g.pieces[i]; g.pieces[i] = ("Frame%d" % part, c, t, bm)
        for part in (1, 2): J["Trim%d" % part] = ("Frame", "Frame%d" % part, (0, 0, 1.4)); g.PLAIN.add("Frame%d" % part)
        # The wheels touch the ground at 0, and so do the engineer's feet.
        for b, c, t, bm in g.pieces:
            if not bm.verts: print("EMPTY", b, c)
        g.pieces[:] = [p for p in g.pieces if p[3].verts]; g.J = J; data = g.finish(); g.CENTRE, g.LENS = 3.6, 26
        msg = "tris %d %s" % (sum(map(len, data.values())), {k: len(v) for k, v in data.items()})
        if "--out" in opt:                                     # half size: the format stops at 8 studs. Double it on the way in
            g.J = {k: (p, b, tuple(x * .5 for x in at)) for k, (p, b, at) in J.items()}
            g.export({b: [([p * .5 for p in pts], n, c) for pts, n, c in fs] for b, fs in data.items()}, opt["--out"])
        if "--render" in opt: g.render(data, opt["--render"])
    except Exception: msg = traceback.format_exc()
    if log: open(log, "w").write(msg)
    print(msg)


if __name__ == "__main__": main()
