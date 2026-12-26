"""
The goblin warrior, built in Blender with the goblin's toolkit.

    blender -b --python tools/blender_warrior.py -- [--render DIR] [--out DIR]

Same axes and pipeline as blender_goblin.py. He is modelled holding his gun across
his chest with both hands, so that is his rest pose, and SCALE makes him bigger.
"""
import bpy, math, sys, os, traceback
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blender_goblin as g
from blender_goblin import on, R, hull, box, bar, disc, poly, frame, stack, V, rgb
from mathutils import Matrix

SCALE = 1.16
SKIN, SKIN_L, SKIN_D = rgb(92, 156, 54), rgb(146, 200, 74), rgb(54, 106, 42)
BROW, HAIR, HAIR_L = rgb(40, 92, 44), rgb(36, 58, 36), rgb(62, 90, 48)
AMBER, PUPIL, WHITE, DARK = g.AMBER, g.PUPIL, g.WHITE, g.DARK
BONE, BONE_D = rgb(234, 224, 200), rgb(186, 168, 136)
BAND = rgb(182, 40, 26)
RED, RED_L, RED_D = rgb(196, 46, 28), rgb(228, 78, 42), rgb(138, 32, 26)
LEATHER, LEATHER_D, STRAP = rgb(128, 72, 42), rgb(84, 50, 38), rgb(58, 36, 32)
ROLL, ROLL_L = rgb(196, 94, 34), rgb(222, 122, 50)
SHORTS, SHORTS_L = rgb(34, 34, 48), rgb(48, 48, 66)
BRASS, NAVY, NAVY_L, NAVY_D = rgb(236, 172, 60), rgb(46, 52, 78), rgb(70, 80, 116), rgb(28, 31, 46)
ORANGE, COPPER, BOLT, STEEL = rgb(220, 112, 36), rgb(150, 76, 48), rgb(150, 162, 190), rgb(92, 94, 116)

# The gun: held across the chest, pointing to his left and a little down.
AIM_YAW, AIM_PITCH = 62, -10
GUN = Matrix.Translation((.8, .98, 1.8)) @ R(0, 0, AIM_YAW) @ R(AIM_PITCH, 0, 0)
HOLD = V((0, 1.3, .56))                 # where the left hand is, in the gun's space
UPPER, LOWER = .96, .92


def elbow(a, c, pole):
    d = c - a; n = min(d.length, (UPPER + LOWER) * .99); d.normalize()
    x = (UPPER ** 2 - LOWER ** 2 + n * n) / (2 * n); p = V(pole); p = (p - d * p.dot(d)).normalized()
    return a + d * x + p * math.sqrt(max(0, UPPER ** 2 - x * x))


SR, SL = V((1.06, 0, 3.04)), V((-1.06, 0, 3.04))
WR, WL = GUN @ V((.06, -.36, -.1)), GUN @ (HOLD + V((-.3, -.2, -.24)))
ER, EL = elbow(SR, WR, (1, -.5, -.5)), elbow(SL, WL, (-1, -.3, -.6))
J = dict(g.J)
J.update({
    "EarR": ("Head", "EarRight", (1.16, -.1, 4.3)), "EarL": ("Head", "EarLeft", (-1.16, -.1, 4.3)),
    "Ribbon": ("Head", "Ribbon", (1.42, -.1, 5.06)), "Cloth": ("LowerTorso", "Loincloth", (0, .74, 1.98)),
    "ShoulderR": ("UpperTorso", "RightUpperArm", tuple(SR)), "ElbowR": ("RightUpperArm", "RightLowerArm", tuple(ER)),
    "WristR": ("RightLowerArm", "RightHand", tuple(WR)), "Grip": ("RightHand", "Gun", tuple(GUN.translation)),
    "ShoulderL": ("UpperTorso", "LeftUpperArm", tuple(SL)), "ElbowL": ("LeftUpperArm", "LeftLowerArm", tuple(EL)),
    "WristL": ("LeftLowerArm", "LeftHand", tuple(WL)),
})
sym = lambda pts: [(k * x, y, z) for k in (-1, 1) for x, y, z in pts]


def head():
    on("Head")
    stack([(5.26, 1.2, .9, -.98, .16), (4.9, 1.29, 1.0, -1.06, .2), (4.12, 1.2, .98, -.98, .3), (3.62, .98, .86, -.74, .32), (3.36, .7, .6, -.52, .2)], SKIN, .045, top=SKIN_L)
    hull(sym([(.84, .7, 3.4), (.7, 1.2, 3.38), (.9, .7, 3.7), (.8, 1.28, 3.7)]), SKIN, .045, top=SKIN_L)                # jaw
    hull(sym([(.84, .7, 3.82), (.74, 1.22, 3.8), (.86, .7, 4.12), (.54, 1.12, 4.14)]), SKIN, .045, top=SKIN_L)          # lip
    box((0, .95, 3.76), (1.5, .52, .2), DARK, .01)
    for x in (-.24, 0, .24): hull([(x + a, 1.17 + b, 3.68) for a in (-.07, .07) for b in (-.03, .03)] + [(x, 1.18, 3.8)], BONE_D, .008)
    # headband, its knot side is his right
    stack([(4.84, 1.38, 1.09, -1.15, .2), (5.2, 1.36, 1.05, -1.12, .2)], BAND, .035)
    stack([(5.14, 1.405, 1.11, -1.17, .2), (5.25, 1.385, 1.09, -1.15, .2)], RED_L, .025); stack([(4.79, 1.41, 1.12, -1.18, .22), (4.89, 1.42, 1.13, -1.19, .22)], RED_L, .025)
    stack([(5.2, 1.18, .88, -.96, .16), (5.33, 1.12, .82, -.9, .16)], SKIN_L, .03)
    for a in (-45, 45): box((.62, 1.125, 5.02), (.05, .06, .25), BONE, .012, (3, a, 0))                                # stitch
    # hair: a crest of blades on a dark patch
    stack([(5.3, .78, .5, -.56, .16), (5.41, .7, .42, -.48, .14)], HAIR, .025)
    for x, w, h, lx, d in ((-.56, .15, .3, -.12, .24), (-.28, .19, .6, -.05, .32), (.06, .22, .98, .05, .36), (.37, .18, .68, .08, .3), (.6, .13, .36, .14, .22)):
        hull([(x + i * w, y, 5.38) for i in (-1, 1) for y in (d, -d - .06)] + [(x + i * w * .55 + lx * .5, y, 5.38 + h * .5) for i in (-1, 1) for y in (d * .8, -d)] + [(x + lx, y, 5.38 + h) for y in (-d * .1, -d * .75)], HAIR, .014, top=HAIR_L)
    # skull badge
    m = Matrix.Translation((-.62, 1.2, 5.06)) @ R(3, -7, 4)
    hull([(x, y, z) for x, z in ((-.2, -.06), (.2, -.06), (-.25, .06), (.25, .06), (-.22, .24), (.22, .24), (-.13, .31), (.13, .31)) for y in (-.12, .07)], BONE, .03, m)
    hull([(x, y, z) for x in (-.13, .13) for z in (-.2, 0) for y in (-.1, .05)], BONE, .02, m)
    for s in (-1, 1): hull([(s * x, y, z) for x, z in ((.04, .02), (.17, -.0), (.18, .13), (.05, .11)) for y in (.03, .085)], DARK, .008, m)
    hull([(x, y, z) for x, z in ((-.03, -.05), (.03, -.05), (0, .02)) for y in (.03, .08)], DARK, 0, m)
    for x in (-.055, .035): hull([(x + a, y, z) for a in (0, .02) for y in (.02, .06) for z in (-.19, -.1)], DARK, 0, m)
    for s in (-1, 1):
        t = 1.12
        hull([(s * .66 + a, 1.24 + b, 3.58) for a in (-.14, .14) for b in (-.1, .09)] + [(s * .7 + a, 1.32 + b, 3.86) for a in (-.1, .1) for b in (-.07, .06)] + [(s * .8 + a, 1.3 + b, 4.2) for a in (-.02, .02) for b in (-.02, .02)], BONE, .02)
        eye = Matrix.Translation((s * .58, 1.03, 4.4)) @ R(4, s * -12, s * -8)
        q = lambda x0, x1, z0, z1, y0, y1, col, b=.012: hull([(s * x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)], col, b, eye)
        q(-.36, .43, -.24, .24, -.14, .015, DARK); q(-.31, .36, -.19, .2, -.1, .05, AMBER); q(-.16, .02, -.19, .2, -.05, .068, PUPIL)
        hull([(x, y, z) for x in (-.03, .06) for y in (0, .083) for z in (-.02, .08)], WHITE, .008, eye)
        hull([(s * x, y, z) for x, y, z in ((.2, 1.0, 4.08), (.9, .95, 4.12), (.24, 1.16, 4.1), (.86, 1.1, 4.13), (.24, 1.1, 4.2), (.88, 1.05, 4.24))], SKIN, .025, top=SKIN_L)   # cheek
        hull([(s * x, y, z) for x, y, z in ((.1, .94, 4.4), (.1, 1.33, 4.42), (.12, .92, 4.62), (.12, 1.3, 4.65), (1.14, .86, 4.68), (1.1, 1.17, 4.7), (1.14, .84, 4.88), (1.08, 1.13, 4.9))], BROW, .035)
        box((s * .16, 1.48, 4.03), (.13, .1, .07), DARK, .01, (0, s * 12, 0))
    hull(sym([(.14, .97, 4.62), (.12, 1.24, 4.6), (.35, .97, 4.1), (.35, 1.36, 4.12), (.19, 1.58, 4.16), (.22, 1.47, 3.98), (.33, 1.02, 3.98), (.17, 1.46, 4.36)]), SKIN, .035, top=SKIN_L)
    for s, name in ((1, "EarRight"), (-1, "EarLeft")):
        on(name)
        a, t, l, b = V((s * 1.04, 0, 4.74)), V((s * 2.62, -.42, 5.12)), V((s * 1.96, -.24, 4.3)), V((s * 1.02, 0, 3.86))
        hull([p + V((0, y, 0)) for p, ys in ((a, (.07, -.3)), (b, (.11, -.26)), (l, (.02, -.14)), (t, (0, -.03))) for y in ys], SKIN, .025, top=SKIN_L)
        c = (a + t + l + b) / 4; k = lambda p, u: p.lerp(c, u)
        hull([k(p, u) + V((0, y, 0)) for p, u, y0, y1 in ((a, .32, 0, .12), (t, .24, -.06, .03), (l, .2, -.09, .055), (b, .34, 0, .14)) for y in (y0, y1)], SKIN_D, .012)
    on("EarLeft"); m = Matrix.Translation((-1.56, -.1, 3.97)) @ R(0, 0, 14); n = 8
    for i in range(n):
        a0, a1 = math.tau * (i + .5) / n, math.tau * (i + 1.5) / n
        hull([(math.cos(a) * r, y, math.sin(a) * r) for a in (a0, a1) for r in (.14, .25) for y in (-.05, .05)], BRASS, .01, m)
    on("Ribbon")
    box((1.46, -.1, 5.05), (.26, .38, .34), RED_L, .06, (0, 12, 0))
    def tail(pts, w, col):
        for i in range(len(pts) - 1): bar(pts[i], pts[i + 1], w[i], .07, col, .015, (0, 1, 0), w[i + 1])
    tail([(1.5, -.16, 5.1), (1.92, -.24, 5.36), (2.42, -.34, 5.32)], (.2, .3, .3), RED_L)
    for s in (-1, 1): hull([(2.4, y, 5.32 + s * z) for y in (-.31, -.38) for z in (.0, .15)] + [(2.68, y, 5.32 + s * .16) for y in (-.35, -.4)], RED_L, .01)
    tail([(1.5, -.2, 5.0), (1.84, -.34, 4.98), (2.2, -.5, 4.76)], (.18, .26, .2), RED)


def body():
    on("UpperTorso")
    stack([(2.14, .92, .62, -.6, .24), (2.62, 1.03, .72, -.68, .26), (3.06, 1.04, .62, -.64, .26), (3.36, .64, .42, -.46, .16)], SKIN, .045, top=SKIN_L)
    for s in (-1, 1): hull([(s * x, y, z) for x, y, z in ((.05, .58, 3.1), (.8, .5, 3.1), (.04, .82, 2.76), (.78, .74, 2.76), (.06, .72, 2.6), (.68, .68, 2.6))], SKIN, .035, top=SKIN_L)
    hull([(x, y, z) for x in (-.5, .5) for y, z in ((.5, 2.5), (.72, 2.5), (.5, 2.22), (.7, 2.22))], SKIN, .03, top=SKIN_L)
    stack([(3.12, .9, .76, -.7, .3), (3.4, .76, .68, -.62, .28)], RED_D, .05); stack([(3.27, .98, .85, -.78, .32), (3.48, .82, .74, -.7, .3)], RED, .05, top=RED_L)
    hull([(-.7, .74, 3.34), (.7, .74, 3.34), (-.66, .92, 3.22), (.66, .92, 3.22), (.04, 1.0, 2.66), (.04, .84, 2.66), (0, 1.03, 3.18)], RED, .025, top=RED_L)
    # straps, front and back, and a row of teeth hung on the left one
    bar((-.86, .5, 3.24), (-.36, .9, 2.86), .3, .13, STRAP, .03, (0, 1, .4)); bar((-.42, .88, 2.9), (.9, .7, 2.26), .3, .13, STRAP, .03, (0, 1, .1))
    for x, y, z in ((-.88, .74, 2.98), (-.66, .86, 2.86), (-.44, .94, 2.76)):
        hull([(x + a, y + b, z + .08) for a in (-.1, .1) for b in (-.04, .06)] + [(x + a, y + .03, z - .3) for a in (-.015, .015)], LEATHER, .012)
    bar((-.8, -.68, 3.1), (.86, -.72, 2.3), .3, .12, SKIN_D, .03, (0, 1, 0)); bar((.8, -.68, 3.1), (-.86, -.72, 2.3), .3, .12, SKIN_D, .03, (0, 1, 0))
    # bedroll across his back
    m = Matrix.Translation((0, -.98, 3.0))
    roll = lambda x0, x1, r, col, b=.03, top=None: hull([(x, math.cos(math.tau * (i + .5) / 8) * r, math.sin(math.tau * (i + .5) / 8) * r) for x in (x0, x1) for i in range(8)], col, b, m, top)
    roll(-1.42, 1.42, .37, ROLL, .04, ROLL_L)
    for x in (-.86, .86): roll(x - .11, x + .11, .42, STRAP, .025); box((x, -1.42, 3.0), (.17, .08, .2), BRASS, .02)
    for s in (-1, 1): roll(*sorted((s * 1.36, s * 1.47)), .29, ROLL_L, .02); roll(*sorted((s * 1.45, s * 1.51)), .15, LEATHER_D, .015)
    on("LowerTorso")
    stack([(1.7, .86, .6, -.62, .24), (2.1, .98, .69, -.68, .26)], SHORTS, .04, top=SHORTS_L)
    stack([(1.98, 1.04, .77, -.76, .28), (2.27, 1.07, .8, -.79, .29)], LEATHER, .035)
    frame((0, .85, 2.13), .54, .42, .1, .14, BRASS); box((0, .83, 2.13), (.32, .1, .22), NAVY_D, .01)
    box((-.72, .84, 1.95), (.5, .3, .44), LEATHER_D, .05, (0, 0, 12)); box((-.72, .9, 2.1), (.56, .32, .18), LEATHER, .04, (-6, 0, 12)); box((-.755, 1.06, 2.0), (.11, .07, .12), BRASS, .015, (0, 0, 12))
    for i in range(2): box((.62 + i * .27, -.8 + i * .06, 1.92), (.21, .2, .5), NAVY, .03, (0, 0, 14)); box((.62 + i * .27, -.8 + i * .06, 1.72), (.24, .23, .12), ORANGE, .02, (0, 0, 14))   # spare magazines
    on("Loincloth")
    f = lambda pts, y0=.7, y1=.79: hull([(x, y, z) for x, z in pts for y in (y0, y1)], RED, .018)
    f([(-.36, 2.04), (.36, 2.04), (-.33, 1.52), (.33, 1.52)]); f([(.32, 1.56), (0, 1.56), (.28, 1.38), (.12, 1.24)]); f([(.05, 1.56), (-.33, 1.56), (-.28, 1.34), (-.14, 1.42)])


def spike(m, x, y, z, r, tip, col=BONE):
    t = V(tip); hull([(x + a * r, y + b * r, z) for a, b in ((1, 1), (-1, 1), (-1, -1), (1, -1))] + [(x + t.x * .45 + a * r * .62, y + t.y * .45 + b * r * .62, z + t.z * .5) for a, b in ((1, 1), (-1, 1), (-1, -1), (1, -1))] + [(x + t.x, y + t.y, z + t.z)], col, .012, m)


def limb(a, b, w0, w1, col, up, e0=0, e1=0):
    d = (b - a).normalized(); bar(a - d * e0, b + d * e1, w0, w0, col, .06, up, w1, w1)


def arms():
    # right: big pauldron with bone spikes
    on("RightUpperArm"); limb(SR + V((-.1, 0, .05)), ER, .6, .52, SKIN, (0, 1, 0), 0, .04)
    m = Matrix.Translation(SR + V((.22, 0, .16))) @ R(0, 30, 0)
    hull([(x, y, z) for x, y, z in ((-.52, -.5, .24), (-.52, .5, .24), (-.3, -.52, .42), (-.3, .52, .42), (.42, -.56, .34), (.42, .56, .34), (.6, -.6, .02), (.6, .6, .02), (-.42, -.54, -.12), (-.42, .54, -.12))], LEATHER_D, .05, m, LEATHER)
    hull([(x, y, z) for x in (.34, .62) for y in (-.62, .62) for z in (-.34, .0)], LEATHER, .04, m)
    for z in (-.33, .01): hull([(x, y, z + k) for x in (.32, .66) for y in (-.66, .66) for k in (-.04, .04)], BRASS, .015, m)
    for y in (-.36, 0, .36): hull([(.6, y + a * .1, -.16 + b * .1) for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1))] + [(.7, y + a * .04, -.16 + b * .04) for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1))], BOLT, .008, m)
    for y, h in ((-.33, .5), (0, .64), (.33, .5)): spike(m, .16, y, .34, .13, (.1, y * .2, h))
    on("RightLowerArm"); limb(ER, WR, .56, .48, SKIN, (0, 0, 1), .1, .04)
    bar(ER.lerp(WR, .26), ER.lerp(WR, .92), .74, .72, LEATHER_D, .045, (0, 0, 1), .66, .64); bar(ER.lerp(WR, .74), ER.lerp(WR, .92), .76, .74, BONE, .03, (0, 0, 1)); bar(ER.lerp(WR, .24), ER.lerp(WR, .36), .82, .8, LEATHER, .03, (0, 0, 1))
    on("RightHand", GUN)
    hull([(x, y, z) for x in (-.29, .29) for y, z in ((-.38, -.32), (-.38, .2), (0, .24), (0, -.38))], SKIN, .06, top=SKIN_L)
    for i in range(3): box((0, .15, .1 - i * .2), (.66 - i * .02, .36, .19), SKIN, .045, (0, 0, 0), SKIN_L)
    box((-.29, .04, .24), (.18, .52, .17), SKIN, .045, (6, 0, 6), SKIN_L)
    # left: a plain leather cap, red armband
    on("LeftUpperArm"); limb(SL + V((.1, 0, .05)), EL, .6, .52, SKIN, (0, 1, 0), 0, .04)
    m = Matrix.Translation(SL + V((-.16, 0, .16))) @ R(0, -28, 0)
    hull([(x, y, z) for x, y, z in ((.44, -.42, .2), (.44, .42, .2), (.2, -.44, .34), (.2, .44, .34), (-.34, -.46, .28), (-.34, .46, .28), (-.48, -.48, -.06), (-.48, .48, -.06), (.36, -.44, -.08), (.36, .44, -.08))], LEATHER, .045, m, ROLL)
    hull([(x, y, z) for x in (-.5, -.32) for y in (-.51, .51) for z in (-.14, .1)], LEATHER_D, .03, m)
    d = (EL - SL).normalized(); u = V((0, 1, 0)); p = SL.lerp(EL, .62)
    bar(p - d * .11, p + d * .11, .72, .72, RED, .03, u); bar(p + V((-.2, -.3, 0)), p + V((-.36, -.52, -.34)), .18, .07, RED_L, .015, u, .1)
    on("LeftLowerArm"); limb(EL, WL, .56, .48, SKIN, (0, 0, 1), .1, .04)
    bar(EL.lerp(WL, .3), EL.lerp(WL, .92), .74, .72, LEATHER_D, .045, (0, 0, 1), .66, .64); bar(EL.lerp(WL, .78), EL.lerp(WL, .92), .76, .74, LEATHER, .03, (0, 0, 1))
    for t in (.44, .6): bar(EL.lerp(WL, t), EL.lerp(WL, t + .07), .78, .76, BONE_D, .02, (0, 0, 1))
    # cupped under the handguard, fingers up its far side
    on("LeftHand", GUN @ Matrix.Translation(HOLD))
    box((-.06, 0, -.37), (.74, .72, .24), SKIN, .06, (0, 0, 0), SKIN_L); box((-.34, -.02, -.2), (.2, .66, .36), SKIN, .05, (0, -8, 0), SKIN_L)
    for i in range(4): box((.36, .27 - i * .18, -.16), (.2, .17, .5), SKIN, .045, (0, -6, 0), SKIN_L)
    box((-.34, .22, .08), (.17, .2, .34), SKIN, .045, (-10, 10, 0), SKIN_L)


def gun():
    on("Gun", GUN); c = (0, .56)
    side = lambda x, pts, col, b=.03, top=None: hull([(i * x, y, z) for i in (-1, 1) for y, z in pts], col, b, top=top)
    side(.15, ((.16, .3), (-.2, .3), (-.3, -.46), (.02, -.48)), STRAP, .04); side(.19, ((-.34, -.42), (.06, -.44), (.03, -.56), (-.36, -.54)), COPPER, .025)
    side(.27, ((-.5, .28), (-.5, .82), (-.4, .9), (.72, .9), (.84, .78), (.84, .3), (.7, .22), (-.4, .22)), NAVY, .045, NAVY_L)
    side(.31, ((-.38, .34), (-.3, .74), (.56, .74), (.68, .62), (.6, .34)), RED, .025, RED_L)
    side(.23, ((-.46, .34), (-.46, .8), (-.8, .74), (-.86, .2), (-.66, .16)), LEATHER, .05); side(.26, ((-.62, .14), (-.62, .8), (-.72, .8), (-.76, .12)), BONE, .025); side(.27, ((-.78, .1), (-.78, .8), (-.92, .76), (-.98, .1)), LEATHER_D, .035)
    for s in (-1, 1):
        for i in range(3): hull([(s * x, y + i * .17, z) for x in (.27, .34) for y, z in ((-.02, .42), (.08, .42), (.14, .66), (.24, .66))], BRASS, .012)
        for y, z in ((-.24, .5), (.56, .52)): hull([(s * .27, y + a * .085, z + b * .085) for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1))] + [(s * .36, y + a * .04, z + b * .04) for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1))], BOLT, .008)
        for i in range(4): hull([(s * x, 1.0 + i * .19 + k, z) for x in (.24, .32) for k in (0, .1) for z in (.44, .74)], NAVY_D, .01)
    bar((0, -.44, .93), (0, .78, .93), .34, .12, NAVY_D, .025, (0, 0, 1))
    for i in range(5): box((0, -.16 + i * .19, 1.02), (.3, .11, .13), NAVY_L, .02)
    box((0, -.4, 1.07), (.24, .18, .24), BRASS, .035); box((0, 1.66, .96), (.13, .2, .28), BRASS, .03)
    side(.28, ((.78, .3), (.78, .86), (1.72, .8), (1.78, .7), (1.78, .4), (1.68, .32)), ORANGE, .05, ROLL_L)
    side(.31, ((.76, .26), (.76, .9), (.9, .9), (.9, .26)), COPPER, .025); side(.3, ((1.64, .3), (1.64, .84), (1.76, .82), (1.76, .32)), COPPER, .025)
    # magazine, curving forward
    pts = [(.42, .3), (.46, -.06), (.56, -.4), (.7, -.72)]
    for i in range(3): bar((0, *pts[i]), (0, *pts[i + 1]), .3, .42, NAVY, .025, (0, 1, 0))
    for k in (-.12, 0, .12):
        for i in range(3):
            a, b = pts[i], pts[i + 1]; bar((0, a[0] + k, a[1]), (0, b[0] + k, b[1]), .35, .05, NAVY_L, .008, (0, 1, 0))
    bar((0, .49, -.16), (0, .53, -.32), .39, .5, BONE, .025, (0, 1, 0)); bar((0, .42, .2), (0, .43, .1), .38, .5, RED, .025, (0, 1, 0)); bar((0, .68, -.66), (0, .75, -.82), .42, .54, ORANGE, .035, (0, 1, 0))
    bar((0, .1, .22), (0, .14, -.02), .1, .06, NAVY_D, .012, (0, 1, 0)); bar((0, .12, -.03), (0, .34, .0), .12, .06, NAVY_D, .012, (0, 0, 1))
    # barrel and the toothed muzzle
    disc(1.74, 2.02, .24, .24, NAVY_D, 8, .02, c); disc(1.8, 1.9, .31, .31, STEEL, 8, .02, c); disc(1.94, 2.06, .32, .4, COPPER, 8, .025, c); disc(2.02, 2.34, .4, .38, NAVY, 8, .02, c)
    for i in range(8):
        m = Matrix.Translation((0, 0, .56)) @ R(0, 45 * i, 0)
        hull([(x, y, z) for x, y, z in ((-.15, 2.02, .28), (.15, 2.02, .28), (-.18, 2.06, .44), (.18, 2.06, .44), (-.12, 2.1, .53), (.12, 2.1, .53), (-.12, 2.34, .5), (.12, 2.34, .5), (-.16, 2.42, .4), (.16, 2.42, .4), (-.12, 2.42, .3), (.12, 2.42, .3))], COPPER if i % 2 else NAVY_L, .025, m)
    on("GunGlow", GUN); n = 16; t = []
    pt = lambda i, r, y: (math.cos(math.tau * i / n) * r, y, .56 + math.sin(math.tau * i / n) * r)
    ro = lambda i: .33 if i % 2 == 0 else .25; ri = lambda i: .2 if i % 2 == 0 else .13
    for i in range(n): t += [[pt(i, ro(i), 2.355), pt(i, ri(i), 2.36), pt(i + 1, ri(i + 1), 2.36), pt(i + 1, ro(i + 1), 2.355)]]
    poly(t, g.GLOW)


def legs():
    for s, side in ((1, "Right"), (-1, "Left")):
        k = side[0]; hip, kn, an = [V(J[j + k][2]) for j in ("Hip", "Knee", "Ankle")]
        on(side + "UpperLeg")
        hull([(s * x, y, z) for x, y, z in ((.04, .52, 2.0), (.86, .5, 2.0), (.04, -.56, 2.0), (.86, -.52, 2.0), (.12, .6, 1.24), (1.1, .58, 1.18), (.12, -.54, 1.24), (1.08, -.52, 1.18), (1.02, 0, 2.0), (1.18, .03, 1.2))], SHORTS, .05, top=SHORTS_L)
        bar(hip + V((s * .04, 0, -.1)), kn + V((0, 0, -.1)), .56, .58, SKIN, .05, (0, 1, 0))
        on(side + "LowerLeg")
        bar(kn + V((0, -.02, .08)), an + V((0, .02, -.02)), .58, .6, SKIN, .06, (0, 1, 0), .56, .58)
        hull([(kn.x + x, kn.y + y, kn.z + z) for x, y, z in ((-.34, .2, .26), (.34, .2, .26), (-.38, .3, -.02), (.38, .3, -.02), (-.24, .28, -.3), (.24, .28, -.3), (-.26, .46, .18), (.26, .46, .18), (-.24, .5, -.06), (.24, .5, -.06))], LEATHER, .035)   # knee pad
        for x in (-.12, .1): box((kn.x + x, kn.y + .49, kn.z + .05), (.045, .06, .2), BONE, .01, (10, 18, 0))
        box(kn + V((0, 0, .03)), (.72, .7, .13), LEATHER_D, .025)
        box(kn.lerp(an, .72), (.76, .76, .3), LEATHER_D, .05); box(kn.lerp(an, .62) + V((0, 0, .02)), (.86, .86, .13), LEATHER, .03, (0, s * 11, 0)); box(kn.lerp(an, .92), (.84, .84, .12), LEATHER, .03, (0, s * -9, 0))
        on(side + "Foot", Matrix.Translation((an.x, an.y, 0)) @ R(0, 0, -s * 8))
        hull([(x, y, z) for x, y in ((-.44, -.42), (.44, -.42), (-.54, .2), (.54, .2), (-.54, .86), (.54, .86), (-.44, .98), (.44, .98)) for z in (0, .17)], STRAP, .03, top=LEATHER_D)
        hull([(x, y, z) for x, y, z in ((-.34, -.34, .15), (.34, -.34, .15), (-.34, -.32, .58), (.34, -.32, .58), (-.44, .54, .15), (.44, .54, .15), (-.4, .5, .42), (.4, .5, .42), (-.32, .1, .62), (.32, .1, .62))], SKIN, .05, top=SKIN_L)
        for i in (-1, 0, 1): box((i * .3, .7 + (0 if i else .05), .32), (.29, .44, .34), SKIN, .05, (0, 0, 0), SKIN_L); box((i * .3, .9 + (0 if i else .05), .3), (.17, .1, .14), BONE_D, .02)
        bar((-.46, .3, .33), (.46, .3, .33), .2, .5, LEATHER, .03, (0, 0, 1)); box((0, .12, .6), (.2, .5, .1), LEATHER, .025, (-22, 0, 0))


def main():
    a = sys.argv[sys.argv.index("--") + 1:]; bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.preferences.addon_enable(module="cycles")
    opt = dict(zip(a[::2], a[1::2])); log = opt.get("--log")
    try:
        for f in (head, body, arms, gun, legs): f()
        g.BRIGHT |= {BAND, BONE}; g.PLAIN = {"GunGlow", "Gun"}
        data = g.finish()
        g.J = {k: (p, b, tuple(x * SCALE for x in at)) for k, (p, b, at) in J.items()}
        data = {b: [([p * SCALE for p in pts], n, c) for pts, n, c in fs] for b, fs in data.items()}
        g.CENTRE, g.LENS = 3.5, 49
        msg = "tris %d %s" % (sum(map(len, data.values())), {k: len(v) for k, v in data.items()})
        if "--out" in opt: g.export(data, opt["--out"])
        if "--render" in opt: g.render(data, opt["--render"])
    except Exception: msg = traceback.format_exc()
    if log: open(log, "w").write(msg)
    print(msg)


if __name__ == "__main__": main()
