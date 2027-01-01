"""
The classes players can be, built in Blender with the goblin's toolkit. The Jester, the Blood
Knight and the Zealot are in blender_new_classes.py, and built by this file too.

    blender -b --python tools/blender_classes.py -- [--only Scout,Gunner] [--pose rest|stand|run] [--render DIR] [--out src]

Same axes and style as blender_goblin.py and the townspeople. Each body is one stiff
piece for every limb of a Roblox R15, turning about LIMBS, so Roblox's own animations
move it. Bones are named after the class and the limb. What glows is a piece of its own.
--out writes src/server/ClassMeshData, which ClassPublisher uploads, ClassBodyConfig, and the
Zealot's axe, which GunPublisher uploads. Name the bodies you did not change in --keep
(--keep Scout,Sheriff), or every mesh comes out a little different and must be uploaded again.
"""
import re, bpy, math, sys, os, traceback, base64, hashlib, struct
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blender_goblin as g, blender_villagers as v
from blender_goblin import R, hull, box, bar, stack, disc, frame, V, rgb
from mathutils import Matrix
T = Matrix.Translation

LIMBS = {"LowerTorso": (None, (0, 0, 1.92)), "UpperTorso": ("LowerTorso", (0, 0, 2.3)), "Head": ("UpperTorso", (0, 0, 3.5))}
for s, n in ((-1, "Left"), (1, "Right")):
    LIMBS.update({n + "UpperArm": ("UpperTorso", (s * .94, 0, 3.2)), n + "LowerArm": (n + "UpperArm", (s * 1.14, 0, 2.54)), n + "Hand": (n + "LowerArm", (s * 1.24, .06, 1.98)),
                  n + "UpperLeg": ("LowerTorso", (s * .43, 0, 1.92)), n + "LowerLeg": (n + "UpperLeg", (s * .46, .02, 1.14)), n + "Foot": (n + "LowerLeg", (s * .48, 0, .4))})
SIDES = ((-1, "Left"), (1, "Right"))
SPOT = {}; who = ""

BLUE, BLUE_L, BLUE_D, SKY = rgb(46, 96, 158), rgb(82, 146, 208), rgb(30, 62, 112), rgb(120, 190, 236)
LEATHER, LEATHER_L, LEATHER_D, STRAP = rgb(140, 84, 48), rgb(182, 120, 70), rgb(88, 52, 38), rgb(66, 40, 36)
BRASS, GOLD, GOLD_L = rgb(226, 162, 64), rgb(234, 176, 66), rgb(255, 214, 112)
STEEL, STEEL_L, STEEL_D, IRON = rgb(136, 144, 168), rgb(192, 200, 220), rgb(84, 90, 114), rgb(56, 58, 78)
CREAM, WHITE, DARK = rgb(238, 226, 200), rgb(250, 246, 236), rgb(34, 28, 36)
RED, RED_L, RUST, RUST_L, RUST_D = rgb(188, 48, 40), rgb(226, 88, 64), rgb(176, 98, 44), rgb(218, 142, 72), rgb(122, 64, 34)
GREEN, GREEN_L, GREEN_D, LIME = rgb(66, 132, 62), rgb(112, 182, 88), rgb(40, 86, 46), rgb(168, 226, 104)
PURPLE, PURPLE_L, PURPLE_D, NIGHT, NIGHT_L = rgb(104, 52, 160), rgb(150, 92, 208), rgb(66, 32, 110), rgb(42, 30, 66), rgb(66, 48, 98)
NAVY, NAVY_L, TEAL, TEAL_L = rgb(48, 58, 92), rgb(76, 92, 138), rgb(58, 126, 132), rgb(98, 172, 168)
GREY, GREY_L, BONE, BONE_D = rgb(204, 200, 196), rgb(242, 238, 232), rgb(232, 222, 196), rgb(186, 170, 142)
PANTS, PANTS_L, JEAN, JEAN_L = rgb(96, 82, 78), rgb(128, 110, 100), rgb(62, 74, 112), rgb(88, 104, 150)
SKIN, SKIN_L, TAN, TAN_L, GINGER, GINGER_L = v.SKIN, v.SKIN_L, rgb(206, 138, 96), rgb(232, 170, 124), v.GINGER, v.GINGER_L
GLOWS = {"Scout": (90, 226, 255), "Gunner": (170, 255, 90), "Warlock": (206, 110, 255), "Jester": (120, 255, 214), "BloodKnight": (255, 40, 40), "Zealot": (255, 118, 24)}
PAINTED = {"Zealot"}                                                                                                 # what glows on him keeps its own colours
OWN = {}                                                                                                             # joints of anyone who does not bend where the rest do


def on(part, m=None): g.on(who + part, T((SPOT[who], 0, 0)) @ (m or Matrix.Identity(4)))
def at(limb): return V(LIMBS[limb][1])
def joints(w): return OWN.get(w, LIMBS)


def upper(col, top, w=.5, w2=.52, ball=True):
    for s, n in SIDES:
        on(n + "UpperArm"); a, b = at(n + "UpperArm"), at(n + "LowerArm"); bar(a + V((-s * .06, 0, .1)), b + V((0, 0, -.04)), w, w + .06, col, .07, (0, 1, 0), w2, w2 + .04)


def fore(col, w=.42, w2=.44):
    for s, n in SIDES: on(n + "LowerArm"); a, b = at(n + "LowerArm"), at(n + "Hand"); bar(a + V((0, 0, .12)), b, w, w + .02, col, .06, (0, 1, 0), w2, w2 + .02)


def hands(col, top):
    """Fists, closed round whatever is in them, thumb over."""
    for s, n in SIDES:
        on(n + "Hand"); h = at(n + "Hand")
        box(h + V((0, .0, -.17)), (.44, .5, .42), col, .08, (0, 0, 0), top)
        for i in range(4): box(h + V((s * .02, .235 - i * .15, -.36)), (.5, .14, .27), col, .045, (0, 0, 0), top)
        box(h + V((-s * .16, .27, -.19)), (.2, .22, .34), col, .05, (18, 0, 0), top)


def legs(col, top, w=.66):
    for s, n in SIDES:
        a, b, c = at(n + "UpperLeg"), at(n + "LowerLeg"), at(n + "Foot")
        on(n + "UpperLeg"); bar(a + V((0, 0, .12)), b + V((0, 0, -.1)), w, w + .06, col, .08, (0, 1, 0), w - .04, w)
        on(n + "LowerLeg"); bar(b + V((0, 0, .12)), c + V((0, 0, .0)), w - .08, w - .04, col, .07, (0, 1, 0), w - .12, w - .1)


def boots(col, top, cuff, sole=STRAP, toe=None, high=.98):
    for s, n in SIDES:
        x = s * .47; on(n + "LowerLeg")
        stack([(.42, .33, .36, -.35, .1), (high - .1, .37, .4, -.39, .12)], col, .045, T((x, 0, 0)), top); stack([(high - .16, .42, .45, -.44, .12), (high + .06, .44, .47, -.46, .13)], cuff, .04, T((x, 0, 0)))
        on(n + "Foot"); box((x, .18, .065), (.72, 1.18, .13), sole, .03)
        hull([(x + a * .33, y, z) for a in (-1, 1) for y, z in ((-.37, .11), (-.37, .56), (.3, .56), (.72, .11), (.7, .3), (.52, .42))], col, .07, None, top)
        if toe: hull([(x + a * .35, y, z) for a in (-1, 1) for y, z in ((.4, .11), (.42, .48), (.76, .11), (.74, .32), (.58, .45))], toe, .05)


def face(brow, **k):
    lift = T((0, 0, .1)); old = v.on; v.on = lambda part: on(part, lift)
    try: v.face(brow, **k)
    finally: v.on = old
def mouth(*a, **k): on("Head", T((0, 0, .1))); v.mouth(*a, **k)
def tuft(*a): v.tuft(*a)


def ringed(m, r0, r1, y0, y1, col, n=10, bev=.012):
    for i in range(n):
        a0, a1 = math.tau * i / n, math.tau * (i + 1) / n; hull([(math.cos(a) * r, y, math.sin(a) * r) for a in (a0, a1) for r in (r0, r1) for y in (y0, y1)], col, bev, m)


def plate(m, r, y0, y1, col, n=8, bev=.02, k=.9, top=None): hull([(math.cos(math.tau * (i + .5) / n) * q, y, math.sin(math.tau * (i + .5) / n) * q) for y, q in ((y0, r), (y1, r * k)) for i in range(n)], col, bev, m, top)


def pouch(x, y, z, w, col=LEATHER, top=LEATHER_L, turn=0):
    m = T((x, y, z)) @ R(0, 0, turn); hull([(a * w / 2 * (k), b, c) for a in (-1, 1) for k, b, c in ((1, -.1, -.2), (1, .16, -.2), (.94, .16, .14), (.94, -.1, .16))], col, .045, m)
    hull([(a * w / 2 * 1.1, b, c) for a in (-1, 1) for b, c in ((-.12, .2), (.2, .17), (.22, .02), (.14, .0))], top, .035, m); hull([(a * .05, b, c) for a in (-1, 1) for b in (.2, .26) for c in (-.05, .06)], BRASS, .012, m)


def scout():
    legs(NAVY, NAVY_L); boots(LEATHER, LEATHER_L, LEATHER_D, high=1.06)
    for s, n in SIDES:                                                                                        # wrappings on the shins, a knee pad
        on(n + "LowerLeg"); x = s * .47
        for z, t in ((.56, 7), (.74, -8)): box((x, 0, z), (.8, .86, .11), STRAP, .03, (0, s * t, 0))
        box((x, .36, 1.12), (.5, .18, .4), LEATHER_D, .06, (0, 0, 0), LEATHER)
    on("LowerTorso")
    stack([(1.6, .84, .6, -.58, .26), (2.1, .9, .64, -.6, .28)], NAVY, .06, top=NAVY_L)
    for s in (-1, 1): hull([(s * x, y, z) for x, y, z in ((.04, .6, 2.1), (.82, .52, 2.1), (.12, .82, 1.4), (.98, .66, 1.44), (.1, .7, 1.4), (.96, .52, 1.44), (.5, .84, 1.24))], TEAL, .04, None, TEAL_L)   # tunic tails
    hull([(x, y, z) for x, y, z in ((-.8, -.52, 2.1), (.8, -.52, 2.1), (-.94, -.7, 1.4), (.94, -.7, 1.4), (-.92, -.58, 1.4), (.92, -.58, 1.4), (0, -.78, 1.3))], TEAL, .04, None, TEAL_L)
    stack([(1.98, .96, .7, -.66, .3), (2.24, .97, .71, -.67, .3)], STRAP, .04); frame((0, .76, 2.11), .46, .36, .1, .12, BRASS)
    pouch(-.6, .72, 1.94, .44, turn=16); pouch(.98, .1, 1.92, .4, turn=-90)
    # the grapple: a coil of rope at his left hip and a hook on it
    m = T((-1.02, -.1, 1.72)) @ R(0, 0, 90)
    for i, r in enumerate((.42, .37, .4)): ringed(m, r - .13, r, -.16 + i * .1, -.05 + i * .1, (CREAM, BONE_D, CREAM)[i], 10, .025)
    for a in (-34, 0, 34): bar(m @ V((0, .2, -.02)), m @ (R(0, a, 0) @ V((0, .22, -.5))), .1, .1, STEEL, .02); bar(m @ (R(0, a, 0) @ V((0, .22, -.48))), m @ (R(0, a * 1.7 + (0 if a else 0), 0) @ V((0, .38, -.42))), .1, .1, STEEL_L, .02, (0, 1, 0), .03, .03)
    on("UpperTorso")
    stack([(2.14, .84, .6, -.56, .26), (2.7, .92, .66, -.6, .28), (3.14, .9, .56, -.56, .28), (3.44, .52, .4, -.42, .18)], CREAM, .055, top=WHITE)
    for s in (-1, 1): hull([(s * x, y, z) for x, y, z in ((.1, .56, 2.16), (.92, .4, 2.16), (.2, .5, 3.3), (.92, .3, 3.2), (.12, .74, 2.2), (.96, .5, 2.3), (.34, .64, 3.2), (.16, .8, 2.7))], TEAL, .045, None, TEAL_L); hull([(s * x, y, z) for x in (.3, .94) for y, z in ((-.5, 2.16), (-.66, 2.2), (-.66, 3.1), (-.4, 3.3))], TEAL, .04, None, TEAL_L)
    for z in (2.36, 2.58, 2.8): bar((-.12, .8, z), (.12, .8, z + .06), .07, .05, STRAP, .012, (0, 1, 0))
    bar((.74, .52, 3.2), (-.86, .7, 2.3), .26, .13, STRAP, .03, (0, 1, .1)); frame((.12, .84, 2.84), .34, .32, .08, .1, BRASS, (0, 29, 0)); bar((.74, -.5, 3.2), (-.84, -.72, 2.3), .26, .13, STRAP, .03, (0, 1, 0))
    # the capelet, cut in points, and a short cloak behind
    n = 12; pt = lambda i, r, z, y=0: (math.sin(math.tau * i / n) * r * 1.0, math.cos(math.tau * i / n) * r * .82 - .02, z)
    for i in range(n):
        a, b = i, i + 1; low = 2.76 if i % 2 else 2.62
        hull([pt(q, r, z) for q in (a, b) for r, z in ((.56, 3.52), (.48, 3.42), (1.3, 3.3), (1.18, 3.2), (1.38, 2.98), (1.29, 2.98))] + [pt(a + .5, 1.36, low), pt(a + .5, 1.28, low)], (BLUE, BLUE)[i % 2], .02, None, BLUE_L)
    for i in range(4):
        x0, x1 = -.84 + i * .42, -.42 + i * .42; k = 1.22; low = (1.5, 1.2, 1.34, 1.1)[i]
        hull([(x0, -.8, 3.2), (x1, -.8, 3.2), (x0, -.7, 3.2), (x1, -.7, 3.2), (x0 * k, -1.0, 1.7), (x1 * k, -1.0, 1.7), (x0 * k, -.92, 1.7), (x1 * k, -.92, 1.7), ((x0 + x1) / 2 * k, -1.04, low), ((x0 + x1) / 2 * k, -.98, low)], BLUE_D if i % 2 else BLUE, .02, None, BLUE_L)
    disc(.78, .98, .19, .15, BRASS, 8, .03, (0, 3.2)); disc(.96, 1.03, .1, .08, SKY, 6, .012, (0, 3.2))
    upper(CREAM, WHITE); fore(CREAM)
    for s, n in SIDES:
        on(n + "LowerArm"); a, b = at(n + "LowerArm"), at(n + "Hand"); bar(a.lerp(b, .2), b, .56, .58, LEATHER, .05, (0, 1, 0), .5, .52)
        for t in (.36, .74): bar(a.lerp(b, t - .08), a.lerp(b, t + .08), .62, .64, STRAP, .025, (0, 1, 0))
    hands(LEATHER_D, LEATHER)
    face(GINGER, wide=(1.08, 1.08), look=(0, .1), brow_tilt=12, lift=-.02); mouth(.3, .24, 3.7)
    on("Head", T((0, 0, .1)))
    for x, z in ((-.62, 4.02), (-.48, 3.94), (.62, 4.02), (.48, 3.94)): box((x, .86, z + .04), (.07, .05, .07), GINGER, 0)
    for x, tx, tz, r in ((-.42, -.3, -.3, .26), (-.02, -.2, -.36, .3), (.4, .3, -.24, .28)): tuft(x, .72, 5.0, r, tx, .34, tz, GINGER, GINGER_L)
    # the hood: back, crown and two sides, folded back at the rim, and a point that hangs
    stack([(3.44, .84, .1, -.92, .3), (4.2, 1.14, .1, -1.06, .4), (4.9, 1.12, .1, -1.04, .4)], BLUE, .07, top=BLUE_L)
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((1.14, .74, 4.78), (1.12, -.96, 4.8), (.8, .8, 5.28), (.8, -.8, 5.4), (.1, .82, 5.46), (.3, -.3, 5.58))], BLUE, .07, None, BLUE_L)
    for s in (-1, 1): hull([(s * x, y, z) for x, y, z in ((.96, -.6, 3.5), (1.18, -.6, 3.7), (.84, .58, 3.42), (1.0, .62, 3.5), (1.04, .78, 4.1), (1.2, .74, 4.1), (1.04, .8, 4.84), (1.2, .74, 4.84), (1.2, -.6, 4.9), (1.0, -.6, 4.9))], BLUE, .05, None, BLUE_L)
    for a, b in (((.92, .56, 3.44), (1.14, .68, 4.1)), ((1.14, .68, 4.06), (1.1, .72, 4.86)), ((1.12, .72, 4.8), (.78, .78, 5.28)), ((.82, .78, 5.24), (-.04, .8, 5.42))):
        for s in (-1, 1): bar((s * a[0], a[1], a[2]), (s * b[0], b[1], b[2]), .24, .2, SKY, .045, (0, 1, 0))
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.62, -.74, 5.36), (.6, -.9, 4.6), (.3, -1.3, 5.2), (.24, -1.3, 4.72))] + [(.0, -1.86, 4.6)], BLUE, .05, None, BLUE_L)
    # goggles, pushed up
    m0 = T((0, .8, 5.16)) @ R(28, 0, 0); hull([(a * 1.06, y, z) for a in (-1, 1) for y, z in ((-.12, -.1), (-.12, .1), (.02, -.08), (.02, .08))], STRAP, .02, m0)
    for s in (-1, 1): m = m0 @ T((s * .37, .04, 0)) @ R(0, 0, s * -8); plate(m, .37, -.14, .16, BRASS, 10, .03, .94, GOLD_L); plate(m, .28, .1, .185, DARK, 10, .01)
    box(m0 @ V((0, .06, 0)), (.2, .16, .14), BRASS, .03)
    on("HeadGlow", T((0, 0, .1)))
    for s in (-1, 1): m = m0 @ T((s * .37, .04, 0)) @ R(0, 0, s * -8); plate(m, .24, .12, .225, WHITE, 10, .02)


def sheriff():
    legs(JEAN, JEAN_L, .64); boots(LEATHER_D, LEATHER, LEATHER, toe=STRAP, high=1.0)
    for s, n in SIDES:                                                                                                # spurs
        on(n + "Foot"); x = s * .47; box((x, -.4, .34), (.74, .14, .13), BRASS, .025); bar((x, -.44, .34), (x, -.66, .4), .1, .1, BRASS, .02, (0, 0, 1))
        for i in range(6): m = T((x, -.7, .4)) @ R(i * 60, 0, 0); hull([(a, 0, 0) for a in (-.035, .035)] + [(a, b, .1) for a in (-.035, .035) for b in (-.05, .05)] + [(0, 0, .2)], GOLD_L, .004, m)
        # the duster's tails, one on each leg so he can run
        on(n + "UpperLeg")
        hull([(s * x, y, z) for x, y, z in ((.72, .5, 2.0), (.9, .3, 2.0), (.92, -.5, 2.0), (.8, .58, .84), (1.06, .4, .8), (1.1, -.66, .74), (.94, -.66, .74), (.8, -.42, 2.0))], RUST, .045, None, RUST_L)
        hull([(s * x, y, z) for x, y, z in ((.02, -.54, 2.0), (.9, -.46, 2.0), (.02, -.42, 2.0), (.04, -.88, .72), (1.08, -.72, .74), (.04, -.74, .72), (1.0, -.6, .74), (.5, -.92, .7))], RUST, .045, None, RUST_L)
        hull([(s * x, y, z) for x, y, z in ((.04, -.9, .7), (1.12, -.74, .72), (.04, -.74, .7), (1.02, -.58, .72), (.04, -.91, .86), (1.12, -.76, .88), (.5, -.95, .7), (.5, -.95, .86))], RUST_D, .02)
    on("LowerTorso")
    stack([(1.62, .82, .56, -.54, .24), (2.06, .84, .58, -.56, .26)], JEAN, .05, top=JEAN_L); stack([(1.92, .97, .66, -.68, .3), (2.18, .96, .66, -.68, .3)], RUST, .04)
    bar((-1.0, .52, 2.12), (.98, .64, 1.8), .3, .16, LEATHER_D, .035, (0, 1, 0)); frame((0, .76, 1.97), .5, .4, .11, .13, GOLD, (0, 9, 0)); box((0, .73, 1.97), (.26, .1, .18), DARK, .01, (0, 9, 0))
    for i in range(3):
        for s in (-1, 1): box((s * (.42 + i * .17), .72 - i * .04, 1.98 - s * (.42 + i * .17) * .16), (.1, .15, .26), GOLD_L, .025, (0, 9, 0))
    m = T((1.04, .12, 1.6)) @ R(8, 0, 0); hull([(x, y, z) for x in (-.13, .16) for y, z in ((-.26, .3), (.24, .3), (-.2, -.42), (.12, -.5), (.2, .0))], LEATHER, .05, m, LEATHER_L); hull([(x, y, z) for x in (-.16, .19) for y in (-.27, .25) for z in (.06, .18)], LEATHER_D, .025, m)
    on("UpperTorso")
    stack([(2.12, .8, .58, -.54, .26), (2.7, .86, .62, -.56, .28), (3.14, .84, .54, -.54, .26), (3.44, .5, .4, -.42, .18)], CREAM, .05, top=WHITE)
    for z in (2.32, 2.54, 2.76): box((0, .635, z), (.1, .07, .1), BRASS, .015)
    for s in (-1, 1):
        hull([(s * x, y, z) for x, y, z in ((.4, .56, 2.1), (1.02, .4, 2.1), (.36, .44, 3.36), (1.06, .3, 3.3), (.42, .74, 2.14), (1.06, .5, 2.2), (.48, .6, 3.3), (.4, .78, 2.7), (1.04, -.4, 2.1), (1.06, -.3, 3.3))], RUST, .05, None, RUST_L)
        hull([(s * x, y, z) for x, y, z in ((.3, .56, 3.36), (.62, .48, 3.42), (.3, .82, 2.96), (.76, .72, 3.06), (.6, .82, 2.94), (.42, .86, 2.42), (.34, .78, 2.42))], RUST_D, .035, None, RUST)                     # lapels
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((1.02, -.44, 2.1), (1.0, -.66, 2.12), (1.04, -.4, 3.24), (.96, -.68, 3.1), (.5, -.5, 3.46))], RUST, .05, None, RUST_L)
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((1.16, -.3, 3.3), (.6, -.3, 3.5), (1.1, -.84, 2.7), (1.14, -.4, 2.7), (.6, -.56, 3.46), (1.12, -.6, 3.2))], RUST_D, .05, None, RUST)                          # storm flap
    for s in (-1, 1): hull([(s * x, y, z) for x, y, z in ((.3, .4, 3.4), (.3, .6, 3.4), (.74, .28, 3.44), (.94, -.3, 3.44), (.4, .5, 3.72), (.9, .1, 3.78), (.96, -.4, 3.76), (.8, -.4, 3.76))], RUST, .04, None, RUST_L)                                        # collar
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.94, -.4, 3.4), (.96, -.44, 3.76), (.6, -.64, 3.4), (.6, -.7, 3.78))], RUST, .04, None, RUST_L)
    stack([(3.2, .66, .6, -.5, .24), (3.5, .56, .54, -.44, .2)], RED, .05, top=RED_L); hull([(-.5, .5, 3.4), (.5, .5, 3.4), (-.52, .74, 3.3), (.52, .74, 3.3), (0, .9, 2.76), (0, .72, 2.8), (0, .92, 3.2)], RED, .035, None, RED_L)
    # the star
    m = T((-.68, .86, 2.66)) @ R(-4, 0, 10) @ R(0, 0, 0); q = [(math.sin(math.tau * i / 10) * (.3 if i % 2 == 0 else .13), math.cos(math.tau * i / 10) * (.3 if i % 2 == 0 else .13)) for i in range(10)]
    for i in range(10): a, b = q[i], q[(i + 1) % 10]; hull([(a[0], -.08, a[1]), (b[0], -.08, b[1]), (0, -.08, 0), (0, .12, 0), (a[0], -.02, a[1]), (b[0], -.02, b[1])], GOLD_L if i % 2 else GOLD, 0, m)
    for i in range(0, 10, 2): box(m @ V((q[i][0], -.02, q[i][1])), (.1, .1, .1), GOLD_L, .025)
    upper(RUST, RUST_L, .6, .58); fore(RUST, .5, .54)
    for s, n in SIDES: on(n + "LowerArm"); a, b = at(n + "LowerArm"), at(n + "Hand"); bar(a.lerp(b, .56), a.lerp(b, .96), .66, .68, RUST_D, .045, (0, 1, 0), .7, .72); box(a.lerp(b, .76) + V((s * .35, 0, 0)), (.06, .12, .12), BRASS, .015)
    hands(LEATHER_D, LEATHER)
    v.SKIN, v.SKIN_L = TAN, TAN_L
    face(GREY, wide=(.92, .92), look=(0, 0), brow_tilt=-19, lift=-.16, blush=True); on("Head", T((0, 0, .1)))
    # a moustache you could sweep a floor with, side hair, stubbled chin
    for s in (-1, 1):
        for a, b, w0, w1 in (((.0, 1.04, 3.96), (.4, 1.04, 3.84), .34, .4), ((.34, 1.04, 3.86), (.74, .92, 3.62), .4, .32), ((.7, .94, 3.66), (.84, .86, 3.3), .32, .12)): bar((s * a[0], a[1], a[2]), (s * b[0], b[1], b[2]), w0, w0 * .8, GREY, .05, (0, 1, 0), w1, w1 * .8)
        hull([(s * x, y, z) for x in (.9, 1.08) for y, z in ((.3, 4.66), (-.6, 4.66), (.36, 3.94), (-.5, 3.6))], GREY, .05, None, GREY_L)
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.5, .6, 3.62), (.4, .94, 3.6), (.42, .6, 3.3), (.3, .98, 3.26), (.04, .9, 2.92), (.04, .74, 2.94))], GREY, .04, None, GREY_L)
    stack([(3.62, .8, -.4, -.88, .2), (4.7, .96, -.3, -.94, .26)], GREY, .06, None, GREY_L)
    # the hat: brim curled up at the sides, dented crown
    m = T((0, -.04, 4.82)) @ R(-5, 0, 0); n = 16; lift = lambda a: .46 * abs(math.sin(a)) ** 2.4 - .1 * abs(math.cos(a)); far = lambda a: 1.86 - .1 * abs(math.cos(a)) ** 2
    for i in range(n):
        a0, a1 = math.tau * i / n, math.tau * (i + 1) / n; p = lambda a, r, z: (math.sin(a) * r, math.cos(a) * r, z)
        hull([p(a, .8, z) for a in (a0, a1) for z in (.0, .16)] + [p(a, 1.4, z + lift(a) * .3) for a in (a0, a1) for z in (-.02, .12)], LEATHER, .012, m, LEATHER_L)
        hull([p(a, 1.36, z + lift(a) * .3) for a in (a0, a1) for z in (-.02, .12)] + [p(a, far(a), z + lift(a)) for a in (a0, a1) for z in (.0, .12)], LEATHER, .012, m, LEATHER_L)
    stack([(.04, 1.08, 1.0, -1.0, .42), (.66, .98, .9, -.92, .4)], LEATHER, .06, m, LEATHER_L); stack([(.12, 1.13, 1.05, -1.05, .44), (.36, 1.09, 1.01, -1.02, .43)], STRAP, .03, m)
    for s in (-1, 1): hull([(s * x, y, z) for x, y, z in ((.98, .84, .6), (.98, -.86, .6), (.06, .86, .6), (.06, -.88, .6), (.76, .42, 1.12), (.76, -.6, 1.08), (.36, .74, 1.2), (.32, -.76, 1.14), (.02, .62, 1.0), (.02, -.6, .98), (.6, 0, 1.24))], LEATHER, .06, m, LEATHER_L)
    plate(m @ T((0, 1.02, .24)), .17, 0, .1, GOLD, 8, .02, .8, GOLD_L)


def gunner():
    legs(IRON, STEEL_D, .64); boots(STEEL_D, STEEL, STEEL, sole=IRON, toe=STEEL, high=.96)
    for s, n in SIDES:
        x = s * .47; on(n + "LowerLeg"); hull([(x + a * q, y, z) for a in (-1, 1) for q, y, z in ((.28, .3, .5), (.3, .3, 1.0), (.0, .52, .54), (.0, .56, 1.02))], STEEL, .035, None, STEEL_L)
        on(n + "LowerLeg"); hull([(x + a * q, y, z) for a in (-1, 1) for q, y, z in ((.3, .24, .98), (.34, .22, 1.36), (.12, .52, 1.0), (.14, .52, 1.32), (.0, .62, 1.17))], STEEL_L, .035); box((x + s * .37, .06, 1.17), (.12, .34, .34), GOLD, .035)
        on(n + "UpperLeg"); hull([(s * q, y, z) for q, y, z in ((.12, .42, 1.98), (.86, .4, 1.98), (.94, -.3, 1.98), (.18, .48, 1.42), (.88, .46, 1.42), (.94, -.3, 1.44), (.5, .54, 1.44), (.5, .3, 1.9))], STEEL, .05, None, STEEL_L)
        for y in (.3, -.12): box((s * .93, y, 1.56), (.09, .11, .11), GOLD, .02)
    on("LowerTorso")
    stack([(1.6, .84, .6, -.58, .26), (2.1, .9, .64, -.6, .28)], IRON, .05); stack([(1.96, 1.0, .74, -.7, .32), (2.24, 1.0, .74, -.7, .32)], LEATHER_D, .04)
    disc(.72, .9, .24, .2, GOLD, 8, .03, (0, 2.1)); disc(.88, .95, .13, .1, GREEN_L, 6, .012, (0, 2.1))
    for y0, y1, z in ((.68, .8, 1.02), (-.66, -.78, 1.1)):                                                               # tabard, front and back
        hull([(x, y, q) for x, q in ((-.42, 2.02), (.42, 2.02), (-.46, 1.3), (.46, 1.3), (0, z)) for y in (y0, y1)], GREEN, .025, None, GREEN_L); f = y1 + (.02 if y1 > 0 else -.02)
        for a, b in (((-.42, 1.32), (0, z + .03)), ((0, z + .03), (.42, 1.32)), ((.42, 1.98), (.42, 1.3)), ((-.42, 1.98), (-.42, 1.3))): bar((a[0], f, a[1]), (b[0], f, b[1]), .09, .07, GOLD, .015, (0, 1, 0))
    hull([(x, y, z) for x, z in ((0, 1.78), (.17, 1.58), (0, 1.34), (-.17, 1.58)) for y in (.78, .85)], GOLD_L, .015)
    pouch(-1.0, .1, 1.9, .42, GREEN_D, GREEN, 90); pouch(1.0, .1, 1.9, .42, GREEN_D, GREEN, -90)
    on("UpperTorso")
    stack([(2.14, .84, .6, -.58, .28), (2.6, .96, .74, -.66, .32), (3.06, 1.0, .7, -.68, .32), (3.4, .66, .46, -.5, .24)], STEEL, .06, top=STEEL_L)
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.0, .9, 2.86), (.06, .84, 3.2), (.5, .74, 3.18), (.72, .72, 2.8), (.5, .72, 2.5), (.0, .84, 2.34))], GREEN, .04, None, GREEN_L)
    stack([(3.24, .76, .62, -.6, .28), (3.52, .7, .56, -.56, .26)], STEEL_D, .05, top=STEEL)
    # two belts of rounds, crossed
    for s in (-1, 1):
        a, b = V((s * .78, .66, 3.12)), V((-s * .84, .78, 2.3)); mid = V((0, .98, 2.7))
        for p, q in ((a, mid), (mid, b)): bar(p, q, .26, .1, STRAP, .02, (0, 1, 0))
        k = 9
        for i in range(k):
            t = (i + .5) / k; c = (a.lerp(mid, t * 2) if t < .5 else mid.lerp(b, t * 2 - 1)) + V((0, .08 + (.05 if s > 0 else 0), 0)); d = R(0, s * -44, 0).to_3x3(); 
            if s < 0 and .36 < t < .64: continue
            bar(c - d @ V((0, 0, .17)), c + d @ V((0, 0, .1)), .1, .1, GOLD, .02, (0, 1, 0)); bar(c + d @ V((0, 0, .09)), c + d @ V((0, 0, .22)), .09, .09, rgb(200, 108, 62), .012, (0, 1, 0), .03, .03)
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.5, -.6, 2.3), (.56, -.6, 3.1), (.44, -1.0, 2.36), (.48, -1.0, 3.02))], LEATHER_D, .05, None, LEATHER)                             # drum of spare rounds on his back
    for z in (2.52, 2.84): box((0, -.82, z), (1.16, .46, .1), GOLD, .025)
    upper(IRON, STEEL_D, .5, .52)
    for s, n in SIDES:
        on(n + "UpperArm"); m = T(at(n + "UpperArm") + V((s * .1, 0, .12))) @ R(0, s * 20, 0)                               # shoulders: three plates and a gold edge
        for z, r, h, c in ((-.44, .5, .26, STEEL_D), (-.22, .57, .28, STEEL), (.02, .62, .4, STEEL)): stack([(z, r, r * .98, -r * .98, .2), (z + h * .6, r * .96, r * .94, -r * .94, .2), (z + h, r * .55, r * .6, -r * .6, .16)], c, .045, m, STEEL_L)
        stack([(-.0, .65, .64, -.64, .21), (.1, .65, .64, -.64, .21)], GOLD, .03, m)
        for y in (-.32, 0, .32): hull([(s * (.42 + a * .1), y + b * .1, .22) for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1))] + [(s * .56, y, .5)], STEEL_L, .012, m)
        on(n + "LowerArm"); a, b = at(n + "LowerArm"), at(n + "Hand"); bar(a + V((0, 0, .12)), b, .46, .48, IRON, .05, (0, 1, 0)); bar(a.lerp(b, .16), b, .56, .58, STEEL, .05, (0, 1, 0), .68, .7); bar(a.lerp(b, .8), a.lerp(b, .98), .74, .76, GOLD, .03, (0, 1, 0)); box(a + V((s * .24, 0, 0)), (.16, .36, .32), STEEL_L, .05)
    hands(STEEL_D, STEEL)
    on("Head", T((0, 0, .1)))
    stack([(3.38, .72, .66, -.6, .3), (3.7, .94, .88, -.8, .38), (4.5, 1.0, .92, -.9, .42), (4.98, .84, .74, -.76, .38), (5.22, .4, .34, -.38, .18)], STEEL, .07, top=STEEL_L)
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.98, .5, 4.2), (.96, .5, 4.5), (.12, 1.02, 4.2), (.12, 1.02, 4.5))], DARK, .01)                                                     # the slit
    for s in (-1, 1):
        hull([(s * x, y, z) for x, y, z in ((.0, 1.06, 4.5), (.0, .8, 4.5), (.94, .6, 4.5), (1.02, .3, 4.5), (.0, 1.12, 4.74), (.98, .66, 4.76), (1.04, .3, 4.76), (.0, .8, 4.8), (.8, .5, 4.84))], STEEL_L, .04)              # visor brow
        hull([(s * x, y, z) for x, y, z in ((.0, 1.14, 4.22), (.0, .8, 4.22), (.96, .6, 4.22), (1.04, .3, 4.22), (.0, 1.24, 3.98), (.0, 1.0, 3.42), (.6, .74, 3.4), (.94, .5, 3.6), (1.0, .3, 3.62))], STEEL, .045, None, STEEL_L)
        for i in range(3):
            for k in range(2): x = .26 + i * .18; box((s * x, 1.09 - x * .52 - k * .06, 3.9 - k * .17), (.1, .1, .08), DARK, .012, (0, 0, s * -28))
        plate(T((s * 1.0, .1, 4.36)) @ R(0, 0, s * -90), .24, -.04, .12, GOLD, 8, .025, .8, GOLD_L)
    bar((0, 1.13, 4.8), (0, 1.27, 3.98), .15, .12, GOLD, .025, (0, 1, 0)); bar((0, 1.26, 4.02), (0, 1.04, 3.44), .15, .12, GOLD, .025, (0, 1, 0)); bar((0, 1.12, 4.76), (0, .5, 5.2), .15, .12, GOLD, .025, (0, 0, 1))
    plate(T((0, -.05, 5.2)) @ R(90, 0, 0), .2, -.1, .2, GOLD, 8, .02, .8)
    n = 9                                                                                                             # a crest of feathers, front to back
    for i in range(n):
        a = math.radians(38 - i * 21); a1 = math.radians(38 - (i + 1.25) * 21); o = V((0, -.1, 4.36)); p = lambda q, r: o + V((0, math.sin(q) * r * 1.02, math.cos(q) * r)); h = .5 + .34 * math.sin(math.pi * (i + 1) / (n + 1))
        hull([p(q, .8) + V((k * .15, 0, 0)) for q in (a, a1) for k in (-1, 1)] + [p(q, .88 + h * .62) + V((k * .14, 0, 0)) for q in (a, a1) for k in (-1, 1)] + [p(a1 - .12, .9 + h) + V((k * .05, 0, 0)) for k in (-1, 1)], (GREEN, GREEN_L)[i % 2], .035, None, LIME)
    on("HeadGlow", T((0, 0, .1)))
    for s in (-1, 1): hull([(s * x, y, z) for x, y, z in ((.2, 1.08, 4.27), (.2, 1.08, 4.39), (.66, .84, 4.27), (.72, .8, 4.46), (.2, .8, 4.3), (.6, .5, 4.4))], WHITE, .01)


def warlock():
    """Something is under the hood. It is mostly eyes."""
    for s, n in SIDES:                                                                                                  # the robe is split between the legs so it swings
        b, c = at(n + "LowerLeg"), at(n + "Foot")
        on(n + "LowerLeg"); bar(b, c, .4, .42, NIGHT, .05); hull([(s * x, y, z) for x, y, z in ((.05, .5, 1.3), (.82, .44, 1.3), (.05, -.5, 1.3), (.82, -.44, 1.3), (.02, .72, .3), (1.04, .6, .3), (.02, -.78, .24), (1.04, -.66, .24), (1.12, 0, .3), (.5, .8, .28), (.5, -.86, .22))], PURPLE, .05, None, PURPLE)
        hull([(s * x, y, z) for x, y, z in ((.01, .74, .3), (1.05, .62, .3), (.01, -.8, .24), (1.05, -.68, .24), (1.14, 0, .3), (.5, .82, .28), (.5, -.88, .22), (.01, .72, .46), (1.03, .6, .46), (.01, -.77, .4), (1.03, -.65, .4), (1.11, 0, .46), (.5, .8, .44), (.5, -.85, .38))], GOLD, .025, None, GOLD_L)
        on(n + "UpperLeg"); hull([(s * x, y, z) for x, y, z in ((.04, .56, 2.06), (.84, .5, 2.06), (.04, -.54, 2.06), (.84, -.48, 2.06), (.03, .64, 1.1), (.94, .54, 1.1), (.03, -.68, 1.1), (.94, -.56, 1.1), (1.0, 0, 1.1), (.5, .7, 1.08), (.5, -.74, 1.08))], PURPLE, .06, None, PURPLE_L)
        on(n + "Foot"); x = s * .47; box((x, .22, .06), (.62, 1.16, .12), STRAP, .025); hull([(x + a * q, y, z) for a in (-1, 1) for q, y, z in ((.28, -.34, .1), (.28, -.3, .42), (.28, .5, .1), (.24, .4, .4), (.12, .8, .12), (.1, .76, .34))] + [(x, .98, .42)], NIGHT, .05, None, NIGHT_L)
    on("LowerTorso")
    stack([(1.66, .92, .68, -.66, .3), (2.1, .88, .64, -.62, .28)], PURPLE, .06, top=PURPLE_L)
    hull([(x, y, z) for x, z in ((-.34, 2.1), (.34, 2.1), (-.4, .92), (.4, .92), (0, .6)) for y in (.76, .86)], NIGHT, .025, None, NIGHT_L)                                                     # stole
    for a, b in (((-.35, 2.06), (-.39, .92)), ((.35, 2.06), (.39, .92)), ((-.38, .94), (0, .62)), ((.38, .94), (0, .62))): bar((a[0], .87, a[1]), (b[0], .87, b[1]), .09, .07, GOLD, .015, (0, 1, 0))
    ringed(T((0, .87, 1.34)), .15, .22, -.03, .04, GOLD_L, 8, .01); plate(T((0, .87, 1.34)), .08, -.02, .05, PURPLE_L, 4, .01)
    stack([(1.98, .97, .73, -.69, .31), (2.22, .97, .73, -.69, .31)], STRAP, .035)
    # a skull for a buckle, a potion, and the book he should not have
    m = T((0, .82, 2.12)); hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.2, -.1, .2), (.16, .12, .18), (.26, -.1, .02), (.22, .16, .02), (.14, .14, -.12), (.14, -.1, -.12))], BONE, .04, m); hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.12, 0, -.1), (.1, .13, -.1), (.1, 0, -.24), (.08, .12, -.24))], BONE_D, .02, m)
    for s in (-1, 1): plate(m @ T((s * .1, .1, .02)), .065, 0, .08, DARK, 6, .005)
    m = T((-1.06, .06, 1.72)) @ R(0, -7, 0); hull([(x, y, z) for x in (-.14, .14) for y in (-.3, .3) for z in (-.36, .36)], LEATHER_D, .035, m, LEATHER); hull([(x, y, z) for x in (-.1, .1) for y in (.2, .33) for z in (-.32, .32)], CREAM, .012, m)
    for y, z in ((.24, .3), (.24, -.3), (-.24, .3), (-.24, -.3)): hull([(x, y + a * .07, z + b * .07) for x in (-.17, .17) for a in (-1, 1) for b in (-1, 1)], GOLD, .015, m)
    plate(m @ R(0, 0, 90) @ T((0, 0, 0)), .14, .1, .19, PURPLE_L, 6, .02); bar((-.98, .06, 2.1), (-1.04, .06, 1.96), .12, .3, STRAP, .02, (0, 1, 0))
    m = T((.98, .24, 1.8)); stack([(-.26, .1, .1, -.1, .04), (-.1, .2, .2, -.2, .08), (.04, .19, .19, -.19, .08), (.14, .08, .08, -.08, .03)], LIME, .02, m, WHITE); stack([(.12, .08, .08, -.08, .03), (.26, .09, .09, -.09, .03)], LEATHER, .015, m)
    on("UpperTorso")
    stack([(2.14, .84, .6, -.58, .28), (2.7, .9, .66, -.6, .3), (3.14, .9, .56, -.58, .28), (3.46, .54, .44, -.46, .2)], PURPLE, .06, top=PURPLE_L)
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.34, .5, 2.16), (.34, .72, 2.16), (.3, .8, 2.74), (.22, .7, 3.2), (.2, .5, 3.3))], NIGHT, .03, None, NIGHT_L)
    for s in (-1, 1): bar((s * .35, .74, 2.16), (s * .31, .82, 2.74), .09, .07, GOLD, .015, (0, 1, 0)); bar((s * .31, .82, 2.72), (s * .22, .74, 3.2), .09, .07, GOLD, .015, (0, 1, 0))
    n = 12; pt = lambda i, r, z: (math.sin(math.tau * i / n) * r, math.cos(math.tau * i / n) * r * .84 - .02, z)                       # shoulder cape, gold along the hem
    for i in range(n):
        a, b = i, i + 1; low = 2.62; mid = a + .5
        if i in (0, n - 1): a, b = (a + .34, b) if i == 0 else (a, b - .34)
        hull([pt(q, r, z) for q in (a, b) for r, z in ((.6, 3.54), (.5, 3.44), (1.24, 3.26), (1.14, 3.2), (1.32, 2.98), (1.22, 2.98))] + [pt((a + b) / 2, r, low) for r in (1.3, 1.2)], PURPLE_D, .02, None, PURPLE)
        c = (a + b) / 2; bar(pt(a, 1.33, 3.0), pt(c, 1.32, low + .02), .1, .08, GOLD, .015, V(pt(c, 1, 0))); bar(pt(b, 1.33, 3.0), pt(c, 1.32, low + .02), .1, .08, GOLD, .015, V(pt(c, 1, 0)))
    for i in range(3):
        x0, x1 = -.72 + i * .48, -.24 + i * .48; k = 1.2; low = (.96, .66, .9)[i]
        hull([(x0, -.88, 3.1), (x1, -.88, 3.1), (x0, -.78, 3.1), (x1, -.78, 3.1), (x0 * k, -1.08, 1.4), (x1 * k, -1.08, 1.4), (x0 * k, -1.0, 1.4), (x1 * k, -1.0, 1.4), ((x0 + x1) / 2 * k, -1.12, low), ((x0 + x1) / 2 * k, -1.06, low)], (PURPLE_D, PURPLE)[i % 2], .02, None, PURPLE)
    plate(T((0, .78, 3.14)), .24, 0, .16, GOLD, 8, .03, .86, GOLD_L)
    upper(PURPLE, PURPLE_L, .56, .6); fore(NIGHT, .36, .34)
    for s, n in SIDES:                                                                                                   # bell sleeves
        on(n + "LowerArm"); a, b = at(n + "LowerArm"), at(n + "Hand"); bar(a + V((0, 0, .14)), a.lerp(b, .86), .56, .6, PURPLE, .05, (0, 1, 0), .84, .96); bar(a.lerp(b, .76), a.lerp(b, .92), .86, .98, GOLD, .035, (0, 1, 0), .9, 1.02); bar(a.lerp(b, .84), a.lerp(b, .935), .74, .86, NIGHT, .02, (0, 1, 0))
    hands(NIGHT_L, rgb(98, 76, 136))
    on("Head", T((0, 0, .1)))
    stack([(3.38, .66, .3, -.6, .28), (3.7, .86, .5, -.8, .34), (4.6, .9, .5, -.84, .36), (5.0, .6, .34, -.6, .26)], NIGHT, .06)                                                                 # nothing much in there
    stack([(3.42, .86, .0, -.92, .32), (4.2, 1.16, .0, -1.08, .42), (4.9, 1.14, .0, -1.04, .42)], PURPLE, .07, top=PURPLE_L)
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((1.14, .84, 4.74), (1.12, -.96, 4.8), (.74, .92, 5.3), (.76, -.8, 5.44), (.04, .98, 5.62), (.3, -.3, 5.78))], PURPLE, .07, None, PURPLE_L)
    for s in (-1, 1): hull([(s * x, y, z) for x, y, z in ((.96, -.6, 3.48), (1.18, -.6, 3.7), (.7, .7, 3.4), (.94, .74, 3.48), (1.04, .86, 4.1), (1.2, .82, 4.1), (1.04, .9, 4.84), (1.2, .84, 4.84), (1.2, -.6, 4.9), (1.0, -.6, 4.9))], PURPLE, .05, None, PURPLE_L)
    for a, b in (((.0, .72, 3.44), (.82, .7, 3.5)), ((.8, .68, 3.44), (1.12, .8, 4.1)), ((1.12, .8, 4.06), (1.1, .84, 4.84)), ((1.12, .84, 4.78), (.7, .92, 5.32)), ((.74, .92, 5.28), (-.0, .98, 5.6))):
        for s in (-1, 1): bar((s * a[0], a[1], a[2]), (s * b[0], b[1], b[2]), .22, .22, GOLD, .045, (0, 1, 0))
    for p, q, w0, w1 in (((0, -.4, 5.3), (0, -.9, 6.1), 1.2, .8), ((0, -.84, 6.02), (.2, -1.44, 6.36), .78, .5), ((.17, -1.36, 6.36), (.5, -1.96, 6.0), .5, .14)): bar(p, q, w0, w0 * .8, PURPLE, .06, (0, 0, 1), w1, w1 * .8)      # the point, flopped over
    box((.52, -2.02, 5.9), (.24, .24, .24), GOLD_L, .06, (45, 30, 0))
    for s in (-1, 1): hull([(s * x, y, z) for x, y, z in ((.1, .42, 4.5), (.1, .7, 4.48), (.78, .42, 4.9), (.74, .66, 4.86), (.12, .7, 4.6), (.76, .62, 5.0), (.12, .42, 4.64))], NIGHT_L, .03)                                         # brows
    on("HeadGlow", T((0, 0, .1)))
    for s, k in ((-1, 1.12), (1, .92)): hull([(s * .38 + s * x * k, y, 4.26 + z * k) for y in (.4, .6) for x, z in ((-.24, .06), (-.2, -.14), (.0, -.24), (.2, -.16), (.27, .06), (.22, .27), (-.14, .13))], WHITE, .025)
    for i, (x, z) in enumerate(((-.36, 3.84), (-.18, 3.78), (0, 3.76), (.18, 3.78), (.36, 3.84))): hull([(x + a * .075, y, z + b) for a in (-1, 1) for b in (0, .1) for y in (.4, .56)] + [(x, .5, z - .13 if i % 2 else z + .18)], WHITE, .01)            # a grin
    on("UpperTorsoGlow"); plate(T((0, .78, 3.14)), .13, .1, .24, WHITE, 6, .03, .7)


# how each stands at the shrine, and a stride, in turns about each limb's joint
STAND = {
    "Scout": {"UpperTorso": (-3, 0, -8), "Head": (2, 0, 10), "RightUpperArm": (14, -8, 0), "RightLowerArm": (62, 0, 14), "LeftUpperArm": (-8, 12, 0), "LeftLowerArm": (34, 0, -24), "RightUpperLeg": (-5, -5, 0), "LeftUpperLeg": (14, 5, 0), "LeftLowerLeg": (-14, 0, 0), "RightFoot": (5, 5, -10), "LeftFoot": (0, -5, 10)},
    "Sheriff": {"UpperTorso": (2, 0, 8), "Head": (-3, 0, -6), "RightUpperArm": (8, -8, 0), "RightLowerArm": (52, 0, 10), "LeftUpperArm": (-16, 20, 0), "LeftLowerArm": (40, 0, -50), "RightUpperLeg": (2, -7, 0), "LeftUpperLeg": (5, 7, 0), "LeftLowerLeg": (-8, 0, 0), "RightFoot": (-2, 7, -10), "LeftFoot": (3, -7, 12)},
    "Gunner": {"UpperTorso": (0, 0, 7), "Head": (0, 0, -4), "RightUpperArm": (12, -10, 0), "RightLowerArm": (60, 0, 20), "LeftUpperArm": (18, 14, 0), "LeftLowerArm": (52, 0, -34), "RightUpperLeg": (-3, -8, 0), "LeftUpperLeg": (6, 8, 0), "LeftLowerLeg": (-4, 0, 0), "RightFoot": (3, 8, -12), "LeftFoot": (-2, -8, 12)},
    "Warlock": {"UpperTorso": (0, 0, 6), "Head": (5, 0, -4), "RightUpperArm": (14, -8, 0), "RightLowerArm": (56, 0, 12), "LeftUpperArm": (26, 16, 0), "LeftLowerArm": (76, 0, -10), "RightUpperLeg": (2, -2, 0), "LeftUpperLeg": (2, 2, 0)},
    "Jester": {"UpperTorso": (-4, 7, 10), "Head": (2, -15, -8), "RightUpperArm": (16, -10, 0), "RightLowerArm": (64, 0, 14), "LeftUpperArm": (6, 46, 0), "LeftLowerArm": (22, 84, 0), "RightUpperLeg": (-4, -4, 0), "LeftUpperLeg": (22, 9, 0), "LeftLowerLeg": (-26, 0, 0), "RightFoot": (4, 4, -14), "LeftFoot": (4, -9, 18)},
    "BloodKnight": {"UpperTorso": (3, 0, -6), "Head": (-5, 0, 8), "RightUpperArm": (10, -12, 0), "RightLowerArm": (56, 0, 10), "LeftUpperArm": (-10, 24, 0), "LeftLowerArm": (30, 0, -20), "RightUpperLeg": (2, -8, 0), "LeftUpperLeg": (4, 8, 0), "LeftLowerLeg": (-5, 0, 0), "RightFoot": (-2, 8, -12), "LeftFoot": (0, -8, 14)},
    "Zealot": {"UpperTorso": (1, 0, 7), "Head": (2, 0, -5), "RightUpperArm": (20, -26, 0), "RightLowerArm": (66, -6, 0), "LeftUpperArm": (-8, 14, 0), "LeftLowerArm": (20, 0, -18), "RightUpperLeg": (2, -9, 0), "LeftUpperLeg": (8, 9, 0), "LeftLowerLeg": (-10, 0, 0), "RightFoot": (-2, 9, -16), "LeftFoot": (2, -9, 18)},
}
RUN = {"UpperTorso": (-8, 0, 0), "Head": (6, 0, 0), "RightUpperArm": (90, 0, 0), "LeftUpperArm": (-38, 6, 0), "LeftLowerArm": (50, 0, 0), "RightUpperLeg": (48, 0, 0), "RightLowerLeg": (-50, 0, 0), "LeftUpperLeg": (-34, 0, 0), "LeftLowerLeg": (-46, 0, 0), "LeftFoot": (-20, 0, 0)}
ALL = {"Scout": scout, "Sheriff": sheriff, "Gunner": gunner, "Warlock": warlock}                                          # main adds the other three


GUN = {"Scout": ("Pistol", .5), "Sheriff": ("Revolver", .46), "Gunner": ("SMG", .56), "Warlock": ("Seekers", .5), "Jester": ("Revolver", .46), "BloodKnight": ("Shotgun", .5), "Zealot": ("SunAxe", 1)}       # what each holds at the shrine, and how big
FIST = (0, .03, -.25)                                                                                                    # from the wrist to the middle of the fist
turned = lambda p: (p[0], p[2], -p[1])                                                                                    # Blender's axes to Roblox's


def written(out):
    """{class: (its line, [(its mesh's line, those bytes, its piece's line)])} as they are in the files now."""
    index = open(os.path.join(out, "Index.luau"), encoding="utf8").read(); text = "".join(open(os.path.join(out, "Blob%02d.luau" % (i + 1)), encoding="utf8").read().split('"')[1] for i in range(int(re.search(r"Chunks = (\d+)", index).group(1)))); blob = base64.b64decode(text + "=" * (-len(text) % 4))
    meshes = [(m.group(0), blob[int(m.group(1)):int(m.group(1)) + int(m.group(2)) * 12 + int(m.group(3)) * 6]) for m in re.finditer(r'\t\t\{ Name = "\w+", Hash = "\w+", At = (\d+), Vertices = (\d+), Triangles = (\d+).*\n', index)]; out = {}
    for m in re.finditer(r'\t\t\{ Name = "(\w+)", Hash = "\w+", Pieces = \{\n(.*?)\t\t\} \},\n', index, re.S): out[m.group(1)] = (m.group(0).split("\n")[0] + "\n", [(*meshes[int(re.search(r"Mesh = (\d+)", l).group(1)) - 1], l + "\n") for l in m.group(2).strip("\n").split("\n")])
    return out


def write(data, out, config, keep=()):
    """ClassMeshData for ClassPublisher, and ClassBodyConfig: where the joints are and how each stands.
    No two runs give quite the same bytes, so the bodies in `keep` are left as the files have them."""
    os.makedirs(out, exist_ok=True); blob, meshes, bodies = bytearray(), [], []; had = written(out) if keep else {}
    vec = lambda p: "V(%.4f, %.4f, %.4f)" % tuple(x + 0.0 for x in p); ax = Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0)))
    table = lambda limbs, tab="\t": "".join('%s{ "%s", "%s", %s },\n' % (tab, n, p or "HumanoidRootPart", vec(turned(q))) for n, (p, q) in limbs.items())
    turn = lambda m: "R(" + ", ".join("%.5f" % (x + 0.0) for r in (ax @ m.to_3x3() @ ax.transposed()) for x in r) + ")"
    for w in ALL:
        rows, key = "", hashlib.sha1()
        if w in keep:
            first, pieces = had[w]
            for line, raw, piece in pieces: meshes.append(re.sub(r"At = \d+", "At = %d" % len(blob), line)); blob += raw; rows += re.sub(r"Mesh = \d+", "Mesh = %d" % len(meshes), piece)
            bodies.append(first + rows + "\t\t} },\n"); continue
        for limb, glow in [(b, k) for b in LIMBS for k in ("", "Glow")] + [("Pupils", "")]:
                faces = data.get(w + limb + glow); slides = limb == "Pupils"
                if not faces: continue
                pts = [[turned((p.x - SPOT[w], p.y, p.z)) for p in f[0]] for f in faces]; flat = [p for t in pts for p in t]; lo, hi = [min(p[k] for p in flat) for k in range(3)], [max(p[k] for p in flat) for k in range(3)]; mid = [(a + b) / 2 for a, b in zip(lo, hi)]; u = max(b - a for a, b in zip(lo, hi)) / 2 / 32000
                seen, vb, tb = {}, bytearray(), bytearray()
                for (_, n, cols), tri in zip(faces, pts):
                    for p, c, m in zip(tri, cols, n if isinstance(n, list) else [n] * 3):
                        k = (*[round((a - b) / u) for a, b in zip(p, mid)], *[round(x * 127) for x in turned(m)], *[round(min(max(x, 0), 1) * 255) for x in ((1, 1, 1) if glow and w not in PAINTED else c)])
                        if k not in seen: seen[k] = len(seen); vb += struct.pack("<hhhbbbBBB", *k)
                        tb += struct.pack("<H", seen[k])
                assert len(seen) < 60000 and len(faces) < 20000; h = hashlib.sha1(bytes(vb + tb)).hexdigest()[:12]; key.update(h.encode())
                meshes.append('\t\t{ Name = "%s", Hash = "%s", At = %d, Vertices = %d, Triangles = %d, Unit = %.12f },\n' % (w + "_" + limb + glow, h, len(blob), len(seen), len(faces), u)); blob += vb + tb
                j = turned(joints(w)["Head" if slides else limb][1]); rows += '\t\t\t{ Limb = "%s", Mesh = %d, Offset = %s%s%s },\n' % ("Head" if slides else limb, len(meshes), vec([a - b for a, b in zip(mid, j)]), ", Glow = Color3.fromRGB(%d, %d, %d)" % ((255, 255, 255) if w in PAINTED else GLOWS[w]) if glow or slides else "", ', Name = "Pupils"' if slides else "")
                key.update(rows.encode())
        bodies.append('\t\t{ Name = "%s", Hash = "%s", Pieces = {\n%s\t\t} },\n' % (w, key.hexdigest()[:12], rows))
    for q in os.listdir(out):
        if q.endswith(".luau"): os.remove(os.path.join(out, q))
    text = base64.b64encode(bytes(blob)).decode().rstrip("="); size = 190000; chunks = [text[i:i + size] for i in range(0, len(text), size)]
    for i, t in enumerate(chunks): open(os.path.join(out, "Blob%02d.luau" % (i + 1)), "w", newline="\n").write('return "%s"\n' % t)
    open(os.path.join(out, "Index.luau"), "w", newline="\n").write("-- Written by tools/blender_classes.py. See ClassPublisher.\nlocal V = Vector3.new\nreturn {\n\tChunks = %d,\n\tMeshes = {\n%s\t},\n\tBodies = {\n%s\t},\n}\n" % (len(chunks), "".join(meshes), "".join(bodies)))
    c = "--!strict\n--[[\n\tClassBodyConfig — where the classes' bodies bend, and how each stands at its shrine.\n\n\tWritten by tools/blender_classes.py. Places are in studs from the floor under the body;\n\tturns are about the joint. Limbs are listed parents first.\n]]\n\nlocal V, R = Vector3.new, function(...: number): CFrame\n\treturn CFrame.new(0, 0, 0, ...)\nend\n\nlocal ClassBodyConfig = {}\n\nClassBodyConfig.Limbs = { -- name, what it hangs from, where it turns\n"
    c += table(LIMBS) + "} :: { { any } }\n\n-- The same for anyone who does not bend where the rest do.\nClassBodyConfig.LimbsOf = {\n" + "".join("\t%s = {\n%s\t},\n" % (w, table(q, "\t\t")) for w, q in OWN.items()) + "} :: { [string]: { { any } } }\n\n-- From the right wrist to the middle of the fist.\nClassBodyConfig.Fist = %s\n\nClassBodyConfig.Stands = {\n" % vec(turned(FIST))
    for w, stand in STAND.items():
        low = min(p.z for n, fs in posed({n: f for n, f in data.items() if n.startswith(w)}, lambda _: stand).items() for f in fs for p in f[0]); hand = Matrix.Identity(4)
        for b in ("UpperTorso", "RightUpperArm", "RightLowerArm", "RightHand"): hand = hand @ R(*stand.get(b, (0, 0, 0)))
        c += '\t%s = {\n\t\tDrop = %.4f, Gun = "%s", GunSize = %.4f,%s Hold = %s,\n\t\tPose = {\n' % (w, low, *GUN[w], ' Grip = V(0.0000, -0.3800, 0.1200),' if w == "Zealot" else '', turn(hand.inverted() @ (R(-3, 27, 12) @ R(0, 0, -90) if w == "Zealot" else R(8, 0, 14)))) + "".join("\t\t\t%s = %s,\n" % (b, turn(R(*r))) for b, r in stand.items()) + "\t\t},\n\t},\n"
    open(config, "w", newline="\n", encoding="utf8").write(c + "} :: { [string]: any }\n\nreturn ClassBodyConfig\n"); return "%d meshes, %d chunks" % (len(meshes), len(chunks))


def write_axe(axe, out):
    """The Zealot's axe for GunPublisher: bytes of a vertex are three shorts and a spare, its normal, its colour."""
    os.makedirs(out, exist_ok=True); said = []
    for f in os.listdir(out): os.remove(os.path.join(out, f))
    for name, faces in axe.items():
        seen, vb, tb = {}, bytearray(), bytearray()
        for pts, ns, cols in faces:
            for p, n, c in zip(pts, ns, cols):
                k = (*[round(x * 4000) for x in turned(p)], *[round(x * 127) for x in turned(n)], *[round(min(max(x, 0), 1) * 255) for x in c])
                if k not in seen: seen[k] = len(seen); vb += struct.pack("<hhhbbbBBB", *k)
                tb += struct.pack("<H", seen[k])
        b64 = lambda b: base64.b64encode(bytes(b)).decode().rstrip("="); text = '-- Generated by tools/blender_classes.py. Do not edit by hand.\nreturn {\n\tPainted = true,\n\tVertices = "%s",\n\tTriangles = "%s",\n}\n' % (b64(vb), b64(tb))
        assert len(text) < 199000, name + " is too long for one script"; open(os.path.join(out, name + ".luau"), "w", newline="\n").write(text); said.append("%s %d" % (name, len(faces)))
    return "axe " + ", ".join(said)


def posed(
data, turns):
    """The same faces with each limb turned about its joint."""
    out = {}
    for name, faces in data.items():
        w = next(k for k in ALL if name.startswith(k)); limb = name[len(w):].replace("Glow", "").replace("Pupils", "Head"); pose = turns(w); chain = []; limbs = joints(w)
        while limb: chain.append(limb); limb = limbs[limb][0]
        m = Matrix.Identity(4)
        for b in reversed(chain): p = T(V(limbs[b][1])); m = m @ p @ R(*pose.get(b, (0, 0, 0))) @ p.inverted()
        x = T((SPOT[w], 0, 0)); m = x @ m @ x.inverted(); q = m.to_3x3(); out[name] = [([m @ p for p in f[0]], [q @ k for k in f[1]] if isinstance(f[1], list) else q @ f[1], f[2]) for f in faces]
    return out


def picture(data, path, wide):
    g.GLOWS = set()
    sc = bpy.context.scene
    def tweak():
        for n in data:
            if n.endswith("Glow"):
                c = GLOWS[next(k for k in ALL if n.startswith(k))]; b = bpy.data.materials[n].node_tree.nodes["Principled BSDF"]; b.inputs["Emission Color"].default_value = (*[(x / 255) ** 2.2 for x in c], 1); b.inputs["Emission Strength"].default_value = 1.1; b.inputs["Base Color"].default_value = (0, 0, 0, 1)
        for loc in ((-14, 30, 26), (22, 26, 10)): l = bpy.data.lights.new("s", "SUN"); l.energy = 1.7; o = bpy.data.objects.new("s", l); o.location = loc; o.rotation_euler = (-V(loc)).to_track_quat("-Z", "Y").to_euler(); sc.collection.objects.link(o)
    across = wide * 4.6 + 1.2; g.CENTRE, g.FAR, g.LENS, g.SHAPE = 3.05, 3, 36 / max(across, 7) * 33, (1700, 700) if wide > 2 else (900, 900)
    g.render(data, path, tweak)


def main():
    global who
    a = sys.argv[sys.argv.index("--") + 1:]; bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.preferences.addon_enable(module="cycles"); opt = dict(zip(a[::2], a[1::2])); log = opt.get("--log")
    try:
        import blender_new_classes as more
        ALL.update(Jester=more.jester, BloodKnight=more.blood_lord, Zealot=None); OWN["Zealot"] = {n: (p, tuple(x * more.DOWN for x in q)) for n, (p, q) in more.TALL.items()}
        want = opt["--only"].split(",") if "--only" in opt else list(ALL)
        for i, w in enumerate(want): who = w; SPOT[w] = (i - (min(len(want), 4) - 1) / 2) * 4.6; v.SKIN, v.SKIN_L = SKIN, SKIN_L; ALL[w] and ALL[w]()
        g.pieces[:] = [p for p in g.pieces if p[3].verts]; g.BRIGHT |= {WHITE, v.WHITE, v.TOOTH, CREAM, GOLD_L, more.PORC, more.SILV_L}; g.GLOWS = {w + b + "Glow" for w in ALL for b in LIMBS}; g.PLAIN = set(g.GLOWS); data = g.finish() if g.pieces else {}; axe = None
        if "Zealot" in want: his, axe = more.zealot(); data.update({"Zealot" + n: [([p + V((SPOT["Zealot"], 0, 0)) for p in f[0]], *f[1:]) for f in fs] for n, fs in his.items()})
        msg = "tris %d\n%s" % (sum(map(len, data.values())), {w: sum(len(f) for n, f in data.items() if n.startswith(w)) for w in want})
        if "--out" in opt: src = opt["--out"]; msg += "\n" + write(data, os.path.join(src, "server", "ClassMeshData"), os.path.join(src, "shared", "Config", "ClassBodyConfig.luau"), opt.get("--keep", "").split(",") if "--keep" in opt else ()) + "\n" + write_axe(axe, os.path.join(src, "server", "GunMeshData", "SunAxe"))
        if "--render" in opt: pose = opt.get("--pose", "stand"); picture(posed(data, lambda w: {"stand": STAND[w], "run": RUN, "rest": {}}[pose]), opt["--render"], len(want))
    except Exception: msg = traceback.format_exc()
    if log: open(log, "w").write(msg)
    print(msg)


if __name__ == "__main__": sys.modules["blender_classes"] = sys.modules["__main__"]; main()                               # so the other file gets this one, not a second copy
