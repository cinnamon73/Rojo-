"""
The bone warlock and the bonelings he raises, built with the goblin's toolkit.

    blender -b --python tools/blender_warlock.py -- --who warlock|boneling [--render DIR] [--out DIR]

Same axes and pipeline as blender_goblin.py. The warlock is exported at the size
written here and the uploader makes him SCALE times bigger. He floats and has no
legs, only the end of his spine (Tail1, Tail2). SkullA, B and C circle him and are
what he throws. Everything in GLOWS is painted by the game.
"""
import bpy, math, sys, os, traceback
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blender_goblin as g
import blender_skeleton as sk
from blender_goblin import V, R, rgb, hull, box, bar, stack, frame, poly, on, Matrix
from blender_skeleton import tube, BONE, BONE_L, BONE_D, HOLE

SCALE = 1.35
ROBE, ROBE_L, ROBE_D = rgb(84, 40, 92), rgb(132, 70, 138), rgb(46, 24, 56)
LINING, IRON, IRON_L = rgb(40, 74, 58), rgb(66, 62, 80), rgb(108, 104, 128)
GOLD, GOLD_D, PAGE = rgb(206, 160, 82), rgb(132, 92, 50), rgb(228, 220, 186)
HORN, HORN_L = rgb(74, 60, 66), rgb(150, 128, 112)
WOOD, WOOD_L = rgb(74, 48, 44), rgb(116, 78, 60)
MIST, FLAME, DEEP = rgb(226, 255, 214), rgb(104, 232, 104), rgb(14, 66, 40)
WHITE = (1, 1, 1)

WARLOCK = {
    "Hips": ("Root", "Hips", (0, 0, 2.2)), "Waist": ("Hips", "Chest", (0, 0, 2.45)), "Head": ("Chest", "Skull", (0, .06, 3.75)),
    "Jaw": ("Skull", "Jaw", (0, .18, 4.25)), "EyeGlow": ("Skull", "EyeGlow", (0, 1.04, 4.61)), "Soul": ("Chest", "Soul", (0, .2, 3.05)), "Hood": ("Skull", "Hood", (0, -.4, 4.0)), "Ribs": ("Chest", "Ribs", (0, -.6, 3.5)),
    "ShoulderR": ("Chest", "RightUpperArm", (1.14, 0, 3.42)), "ElbowR": ("RightUpperArm", "RightLowerArm", (1.76, -.28, 2.74)),
    "WristR": ("RightLowerArm", "RightHand", (2.02, .46, 2.54)), "Grip": ("RightHand", "Staff", (2.06, .78, 2.52)), "Orb": ("Staff", "Orb", (2.06, .78, 5.9)),
    "ShoulderL": ("Chest", "LeftUpperArm", (-1.14, 0, 3.42)), "ElbowL": ("LeftUpperArm", "LeftLowerArm", (-1.74, -.2, 2.74)),
    "WristL": ("LeftLowerArm", "LeftHand", (-1.86, .56, 2.9)), "PalmFire": ("LeftHand", "PalmFire", (-1.88, 1.02, 3.34)),
    "SkirtF": ("Hips", "SkirtF", (0, .5, 2.2)), "SkirtB": ("Hips", "SkirtB", (0, -.5, 2.2)), "SkirtR": ("Hips", "SkirtR", (.66, 0, 2.2)), "SkirtL": ("Hips", "SkirtL", (-.66, 0, 2.2)),
    "Tail1": ("Hips", "TailUpper", (0, 0, 1.9)), "Tail2": ("TailUpper", "TailLower", (0, -.06, 1.2)),
    "Cape1": ("Chest", "CapeUpper", (0, -.62, 3.5)), "Cape2": ("CapeUpper", "CapeLower", (0, -.98, 2.1)),
    "Book": ("Root", "Book", (-2.75, 1.0, 2.35)), "Rune": ("Root", "Rune", (0, 0, .1)),
    "SkullA": ("Root", "SkullA", (2.55, -.7, 5.0)), "SkullB": ("Root", "SkullB", (-2.55, -.7, 5.0)), "SkullC": ("Root", "SkullC", (0, -1.0, 7.0)),
}
BONELING = {
    "Pelvis": ("Root", "Hips", (0, 0, 1.12)), "Waist": ("Hips", "Chest", (0, 0, 1.26)), "Head": ("Chest", "Skull", (0, .04, 2.06)),
    "Jaw": ("Skull", "Jaw", (0, .12, 2.42)), "EyeGlow": ("Skull", "EyeGlow", (0, .71, 2.67)), "Wisp": ("Skull", "Wisp", (0, -.05, 3.0)), "Rag": ("Hips", "Rag", (0, .22, 1.16)),
    "ShoulderR": ("Chest", "RightUpperArm", (.5, 0, 1.9)), "ElbowR": ("RightUpperArm", "RightLowerArm", (.8, -.16, 1.52)),
    "WristR": ("RightLowerArm", "RightHand", (.9, .24, 1.36)), "Grip": ("RightHand", "Club", (.92, .4, 1.36)),
    "ShoulderL": ("Chest", "LeftUpperArm", (-.5, 0, 1.9)), "ElbowL": ("LeftUpperArm", "LeftLowerArm", (-.82, -.12, 1.5)), "WristL": ("LeftLowerArm", "LeftHand", (-.88, .2, 1.24)),
    "HipR": ("Hips", "RightUpperLeg", (.23, 0, 1.06)), "KneeR": ("RightUpperLeg", "RightLowerLeg", (.29, .12, .64)), "AnkleR": ("RightLowerLeg", "RightFoot", (.31, -.03, .2)),
    "HipL": ("Hips", "LeftUpperLeg", (-.23, 0, 1.06)), "KneeL": ("LeftUpperLeg", "LeftLowerLeg", (-.29, .12, .64)), "AnkleL": ("LeftLowerLeg", "LeftFoot", (-.31, -.03, .2)),
}
at = lambda k: V(g.J[k][2])


def moved(m, f):
    """Runs one of the skeleton's builders somewhere else."""
    sk.on = lambda name, p=None: on(name, m @ (p or Matrix.Identity(4)))
    f(); sk.on = on


def spike(p, tip, r, col, bev=.012):
    p, t = V(p), V(tip) - V(p); q = t.normalized().to_track_quat("Z", "Y")
    hull([p + t * u + q @ V((a * r * k, b * r * k, 0)) for u, k in ((0, 1), (.55, .66)) for a, b in ((1, 1), (-1, 1), (-1, -1), (1, -1))] + [p + t], col, bev)


def flame(c, h, r, lean=(0, 0)):
    """A teardrop of fire with two smaller licks. Always a glow, so it is white."""
    for x, y, k, u in ((0, 0, 1, 0), (.62, .2, .6, .5), (-.55, -.3, .66, 1)):
        o = V(c) + V((x * r, y * r, 0)); n = 6
        hull([o + V((math.cos(math.tau * (i + u) / n) * r * k * w + lean[0] * z, math.sin(math.tau * (i + u) / n) * r * k * w + lean[1] * z, z * h * k)) for z, w in ((-.32, .3), (-.08, .92), (.18, .82), (.5, .42)) for i in range(n)] + [o + V((lean[0] + x * r * .4, lean[1], h * k))], WHITE, 0)


def mini_skull(m, a=BONE, b=BONE_D, d=HOLE):
    """Little trophy skull, about .6 across, looking along +y."""
    hull([m @ V((s * x, y, z)) for s in (-1, 1) for x, y, z in ((.2, -.2, .3), (.3, -.1, .14), (.28, .16, .16), (.17, .18, .3), (.22, -.16, -.06), (.24, .2, -.04), (.15, .26, -.02))], a, .025, None, BONE_L if a == BONE else None)
    hull([m @ V((s * x, y, z)) for s in (-1, 1) for x, y, z in ((.13, .02, -.04), (.13, .27, -.02), (.11, .02, -.22), (.1, .25, -.2))], b, .015)
    for s in (-1, 1): hull([m @ V((s * x, y, z)) for x, z in ((.05, .02), (.17, .0), (.19, .12), (.06, .09)) for y in (.1, .262)], d, .006)


# ------------------------------------------------------------------ the warlock

def head():
    moved(Matrix.Translation((0, .06, .25)), sk.skull)
    on("Skull")
    for s in (-1, 1):
        spike((s * .34, 1.02, 4.12), (s * .37, 1.14, 3.74), .075, BONE_L); spike((s * .98, .66, 4.3), (s * 1.42, .82, 4.02), .12, BONE)                   # fangs, cheek spurs
        P = [(.84, .1, 5.0), (1.34, -.04, 5.36), (1.84, .02, 5.28), (2.06, .26, 4.86), (1.96, .56, 4.46), (1.66, .84, 4.32)]; W = [.4, .38, .33, .26, .18, .03]   # ram's horns
        if s < 0: P, W = P[:5], [.4, .38, .33, .26, .2]                                                                                       # one is snapped off
        P = [V((s * x, y, z)) for x, y, z in P]
        for i in range(len(P) - 1):
            d = (P[i + 1] - P[i]).normalized(); tube(P[i] - d * .05, P[i + 1] + d * .03, W[i], W[i + 1], HORN if i < 3 else HORN_L, 7, .025, 1, HORN_L)
            for u in (.3, .75):
                if i < 3: c = P[i].lerp(P[i + 1], u); w = W[i] + (W[i + 1] - W[i]) * u + .035; tube(c - d * .045, c + d * .045, w, w, HORN_L, 7, .012)
        if s < 0: tube(P[4] - d * .02, P[4] + d * .045, .15, .13, BONE_L, 7, .01)
        c = P[0].lerp(P[1], .55); d = (P[1] - P[0]).normalized(); tube(c - d * .08, c + d * .08, .455, .445, GOLD, 7, .02)
    on("Hood")                                                                                                                              # an arch of cloth behind the face
    n = 9; f = lambda t, r, y, dz=0: (math.cos(t) * r * 1.02, y, 4.55 + math.sin(t) * r * (1.12 if math.sin(t) > 0 else .95) + dz)
    for i in range(n):
        a, b = [math.radians(-48 + 276 * k / n) for k in (i, i + 1)]; pk = lambda t: .3 * max(0, math.sin(t)) ** 6
        hull([f(t, r, y, pk(t) * q) for t in (a, b) for r, y, q in ((1.2, .52, 1), (1.34, .46, 1), (1.32, -.3, .7), (1.2, -.3, .7))], ROBE, .025, None, ROBE_L)
        hull([f(t, r, y, pk(t) * q) for t in (a, b) for r, y, q in ((1.32, -.26, .7), (1.2, -.26, .7), (.86, -1.08, 0), (.74, -1.0, 0))], ROBE, .025, None, ROBE_L)
        hull([f(t, r, y, pk(t)) for t in (a, b) for r in (1.17, 1.4) for y in (.46, .58)], GOLD, .015)
    hull([(math.cos(math.tau * (i + .5) / 8) * r, y, 4.55 + math.sin(math.tau * (i + .5) / 8) * r) for r, y in ((.92, -.98), (.6, -1.2)) for i in range(8)], ROBE, .03, None, ROBE_L)
    on("Skull"); hull([(x, y, z) for x, z in ((-.17, 5.04), (.17, 5.04), (0, 5.3), (0, 4.8)) for y in (.86, .99)], GOLD, .02)                                      # setting for the third eye
    on("EyeGlow"); hull([(x, y, z) for x, z in ((-.09, 5.04), (.09, 5.04), (0, 5.2), (0, 4.9)) for y in (.95, 1.04)], WHITE, 0)
    on("Jaw")
    for s in (-1, 1): spike((s * .42, .96, 3.8), (s * .46, 1.12, 4.2), .07, BONE_L)
    for x, y, z in ((0, .98, 3.3), (-.24, .92, 3.36), (.24, .92, 3.36)): spike((x, .9, 3.7), (x * 1.2, y + .08, z - (.12 if x == 0 else 0)), .11, BONE_D)          # bone beard


def body():
    on("Chest")
    stack([(2.6, .5, .1, -.5, .14), (3.5, .66, .14, -.54, .18)], HOLE, .02)                                                                        # hollow, the soul burns in it
    for z in (2.42, 2.62, 2.82): box((0, .02, z), (.34, .36, .16), BONE, .035, (0, 0, 0), BONE_L)
    box((0, .66, 3.3), (.24, .16, .5), BONE, .04, (-4, 0, 0), BONE_L)
    for z, w in ((3.46, .74), (3.2, .82), (2.94, .78), (2.7, .62)):
        for s in (-1, 1):
            a, b, c = V((s * .07, .66, z - .02)), V((s * w * .72, .56, z + .03)), V((s * w, .1, z + .1))
            if z < 3: a = V((s * .24, .64, z - .08))                                                                                       # the lower ones do not meet
            bar(a, b, .14, .14, BONE, .03, (0, 1, 0)); bar(b, c, .14, .14, BONE_D, .03, (s, 0, 0))
    for s in (-1, 1):
        hull([(s * x, y, z) for x, y, z in ((.72, .52, 3.6), (1.08, .4, 3.62), (1.12, -.5, 3.6), (.56, .62, 2.3), (.92, .5, 2.28), (.9, -.5, 2.28), (.8, .46, 3.6), (.7, .5, 2.3), (.8, -.5, 3.6))], ROBE, .045, None, ROBE_L)
        hull([(s * x, y, z) for x, y, z in ((.62, .54, 3.62), (.78, .54, 3.62), (.62, .66, 3.58), (.8, .64, 3.58), (.46, .6, 2.3), (.6, .6, 2.3), (.46, .72, 2.32), (.62, .7, 2.32))], GOLD, .025)
        hull([(s * x, y, z) for x, y, z in ((.34, .1, 3.68), (1.16, 0, 3.7), (.42, .6, 3.62), (1.06, .5, 3.56), (1.16, -.5, 3.64), (.46, -.64, 3.68), (.34, 0, 3.86), (.86, 0, 3.86), (.82, -.4, 3.84))], ROBE_D, .05, None, ROBE)
    hull([(x, y, z) for x, z in ((-1.04, 3.62), (1.04, 3.62), (-.9, 2.28), (.9, 2.28)) for y in (-.4, -.62)], ROBE, .04, None, ROBE_L)
    on("Ribs")                                                                                                                              # great ribs standing up behind his shoulders
    for s in (-1, 1):
        for x, dx, h, w in ((.42, .34, 1.0, .17), (.76, .72, 1.25, .19), (1.02, .98, .82, .16)):
            q = [V((s * x, -.6, 3.5)), V((s * (x + dx * .55), -.98, 3.5 + h * .5)), V((s * (x + dx), -1.0, 3.5 + h)), V((s * (x + dx * 1.08), -.78, 3.5 + h * 1.42))]; r = [w, w * .9, w * .68, .02]
            for i in range(3): d = (q[i + 1] - q[i]).normalized(); tube(q[i] - d * .03, q[i + 1] + d * .02, r[i], r[i + 1], BONE if i else BONE_D, 6, .02, 1, BONE_L)
    on("Chest")
    for i in range(9):                                                                                                                      # chain of little skulls
        t = i / 8 - .5; p = V((t * 1.7, .66 + .14 * math.cos(t * 3), 3.52 - .34 * math.cos(t * math.pi)))
        if i in (2, 4, 6): mini_skull(Matrix.Translation(p + V((0, .06, -.12))) @ Matrix.Scale(.62 if i == 4 else .46, 4))
        else: box(p, (.16, .09, .1), IRON_L, .02, (0, -t * 60, 0))
    on("Soul"); flame(at("Soul") + V((0, 0, -.12)), .62, .26)
    on("Hips")
    stack([(1.84, .5, .38, -.42, .18), (2.2, .76, .54, -.56, .2)], ROBE_D, .04)
    stack([(2.14, .88, .68, -.66, .26), (2.44, .9, .7, -.68, .26)], IRON, .035, top=IRON_L); mini_skull(Matrix.Translation((0, .68, 2.28)) @ Matrix.Scale(1.05, 4))
    for s in (-1, 1): frame((s * .56, .66, 2.29), .22, .26, .06, .12, GOLD, (0, 0, -s * 24))
    for x, L in ((.62, 3), (-.66, 4)):                                                                                                       # trophies on chains
        for i in range(L): box((x + (i % 2) * .02, .68, 2.06 - i * .15), (.1 if i % 2 else .05, .05 if i % 2 else .1, .15), IRON_L, .012)
        mini_skull(Matrix.Translation((x, .68, 1.96 - L * .15)) @ R(0, 0, -x * 26) @ Matrix.Scale(.62, 4))


def skirts():
    def panel(name, yaw, r, w0, w1, teeth, L):
        on(name, Matrix.Translation((0, 0, 2.2)) @ R(0, 0, yaw)); f = lambda x, d, k=0: (x, r + d * .36 + .05 * k, -d)
        hull([f(s * w, d, k) for s in (-1, 1) for w, d in ((w0 / 2, -.04), ((w0 + w1) / 4, L * .5), (w1 / 2, L)) for k in (-1, 1)], ROBE, .025, None, ROBE_L)
        n = len(teeth); s = w1 / n
        for i, t in enumerate(teeth):
            x = -w1 / 2 + s * (i + .5); hull([f(x + a * s * .5, L - .06, k) for a in (-1, 1) for k in (-.95, .95)] + [f(x + a * s * .32, L + t * .55, k) for a in (-1, 1) for k in (-.9, .9)] + [f(x + s * .14, L + t, k * .5) for k in (-1, 1)], ROBE, .012, None, ROBE_D)
        hull([f(q * w1 * .5, d, k) for q in (-1, 1) for d in (L - .24, L - .12) for k in (-1.7, 1.7)], GOLD, .015)
    panel("SkirtB", 180, .54, 1.2, 1.9, (.34, .62, .26, .7, .4), 1.25); panel("SkirtR", -80, .66, 1.0, 1.55, (.62, .24, .5, .3), 1.2); panel("SkirtL", 80, .66, 1.0, 1.55, (.3, .56, .2, .6), 1.2)
    on("SkirtF")                                                                                                                             # split, so the spine shows
    for s in (-1, 1):
        f = lambda x, d, k=0: (s * x, .58 + d * .36 + .05 * k, 2.2 - d)
        hull([f(x, d, k) for x, d in ((.22, -.04), (.5, -.04), (.42, 1.1), (.86, 1.1)) for k in (-1, 1)], ROBE, .025, None, ROBE_L); hull([f(x, d, k) for x, d in ((.18, -.02), (.28, -.02), (.37, 1.12), (.48, 1.12)) for k in (-1.7, 1.7)], GOLD, .015)
        for x, t in ((.53, .3), (.74, .52)): hull([f(x + a * .11, 1.06, k) for a in (-1, 1) for k in (-.95, .95)] + [f(x + .04, 1.1 + t, k * .5) for k in (-1, 1)], ROBE, .012, None, ROBE_D)
    def spine(name, a, b, n, w0, w1):
        on(name)
        for i in range(n):
            t = (i + .5) / n; p = V(a).lerp(V(b), t); w = w0 + (w1 - w0) * t
            box(p, (w, w * .95, .17), BONE, .035, (0, 0, 0), BONE_L); hull([p + V((s * x, y, z)) for s in (-1, 1) for x, y, z in ((w * .4, -.05, -.04), (w * .4, .07, .04), (w * .86, -.06, .03))], BONE_D, .012); spike(p + V((0, -w * .4, 0)), p + V((0, -w * .95, -.05)), .055, BONE_D)
    spine("TailUpper", (0, .02, 1.94), (0, -.06, 1.2), 4, .4, .32); spine("TailLower", (0, -.06, 1.2), (0, .1, .56), 4, .3, .16); on("TailLower"); spike((0, .08, .6), (0, .26, .24), .07, BONE_L)


def cape():
    def panel(name, z0, z1, y0, y1, w0, w1, ragged):
        on(name); n = 5
        for i in range(n):
            a, b = i / n - .5, (i + 1) / n - .5; e = .012; cur = lambda t, y: y + abs(t) ** 2 * 1.1
            low = z1 - ((.42, .12, .58, .2, .5)[i] if ragged else -.0)
            pts = [(t * w0, cur(t, y0) + k, z0) for t in (a - e, b + e) for k in (0, .09)] + [(t * w1, cur(t, y1) + k, low + (.2 if ragged else 0)) for t in (a - e, b + e) for k in (0, .09)]
            if ragged: m = (a + b) / 2; pts += [(m * w1, cur(m, y1) + k, low - .15) for k in (0, .09)]
            hull(pts, ROBE_D if i % 2 else ROBE, .02, None, ROBE)
    panel("CapeUpper", 3.62, 2.08, -.74, -1.08, 2.1, 2.7, False); panel("CapeLower", 2.12, .95, -1.08, -1.38, 2.7, 3.2, True)
    on("CapeUpper"); mini_skull(Matrix.Translation((0, -.86, 2.9)) @ R(-12, 0, 180) @ Matrix.Diagonal((1.9, .8, 1.9, 1)), GOLD, GOLD_D, HOLE)
    tube((0, -.6, 3.5), (0, -.62, 4.05), .72, .66, ROBE, 8, .03, .6, ROBE_L)


def arms():
    for s, k, side in ((1, "R", "Right"), (-1, "L", "Left")):
        sh, el, wr = at("Shoulder" + k), at("Elbow" + k), at("Wrist" + k); d = (el - sh).normalized(); f = (wr - el).normalized()
        on(side + "UpperArm"); bar(sh - d * .12, el + d * .06, .6, .62, ROBE, .06, (0, 1, 0), .54, .56)
        m = Matrix.Translation(sh + V((s * .2, .04, .2))) @ R(-4, s * 22, -s * 24)                                                               # a skull on each shoulder
        hull([(q * x, y, z) for q in (-1, 1) for x, y, z in ((.3, -.44, .28), (.46, -.3, .02), (.44, .24, .06), (.28, .2, .42), (.36, -.4, -.16), (.36, .34, -.1), (.24, .44, -.02))], BONE, .045, m, BONE_L)
        hull([(q * x, y, z) for q in (-1, 1) for x, y, z in ((.22, .1, -.06), (.24, .62, -.04), (.2, .1, -.28), (.19, .6, -.22))], BONE_D, .03, m)
        for q in (-1, 1):
            hull([(q * x, y, z) for x, z in ((.08, .02), (.27, -.02), (.32, .18), (.1, .14)) for y in (.2, .425)], HOLE, .01, m); spike(m @ V((q * .32, -.16, .26)), m @ V((q * .62, -.3, .72)), .1, HORN_L)
            box(m @ V((q * .1, .6, -.24)), (.1, .1, .14), BONE_L, .015)
        on(side + "LowerArm"); bar(el, wr, .18, .18, BONE, .035, (0, 0, 1)); box(wr - f * .02, (.26, .26, .24), BONE_L, .05)
        u = (V((0, 0, 1)) - f * f.z).normalized(); w = f.cross(u); L = (wr - el).length
        ring = lambda t, r, dr: [el + f * L * t + w * a * r + u * b for a, b in ((-1, r * .55), (-.6, r * .9), (.6, r * .9), (1, r * .55), (1, -r * .6), (.5, -r - dr), (-.5, -r - dr), (-1, -r * .6))]
        hull(ring(-.12, .31, 0) + ring(.46, .38, .16) + ring(.74, .47, .46), ROBE, .04, None, ROBE_L); hull(ring(.69, .5, .48) + ring(.8, .53, .54), GOLD, .025); hull(ring(.78, .43, .42) + ring(.815, .43, .42), HOLE, 0)
        for q in (-.5, 0, .5): p = el + f * L * .74 - u * .9 + w * q * .6; spike(p + u * .14, p - u * (.26 if q else .42) - f * .06, .1, ROBE)                    # torn hem
    G = at("Grip"); on("RightHand", Matrix.Translation(G))
    hull([(x, y, z) for x in (-.21, .21) for y, z in ((-.35, -.25), (-.35, .23), (-.1, .27), (-.1, -.27))], BONE, .05, None, BONE_L)
    for i in range(4): z = .21 - i * .14; bar((.17, -.16, z), (.21, .17, z), .125, .125, BONE_L, .03, (0, 0, 1)); bar((.21, .15, z), (-.17, .2, z - .01), .115, .125, BONE, .03, (0, 0, 1))
    bar((-.18, -.2, .1), (-.2, .14, .25), .135, .135, BONE_L, .03, (0, 0, 1))
    sk.hand("LeftHand", Matrix.Translation(at("WristL") + V((0, .24, .04))) @ R(20, 0, 4) @ Matrix.Scale(1.15, 4), -1, ((.22, 18), (.2, 52), (.2, 84)))
    on("PalmFire"); flame(at("PalmFire"), .8, .25)


def staff():
    G = at("Grip"); on("Staff", Matrix.Translation(G))                                                                                       # three long bones bound together
    Z = [-2.1, -.55, .55, 2.05]
    for i in range(3):
        a, b = Z[i], Z[i + 1]; col = BONE_D if i % 2 else BONE; tube((0, 0, a + .1), (0, 0, (a + b) / 2), .13, .1, col, 6, .02, 1, BONE_L); tube((0, 0, (a + b) / 2), (0, 0, b - .1), .1, .13, col, 6, .02, 1, BONE_L)
        for z in (a + .08, b - .08):
            for s in (-1, 1): box((s * .08, 0, z), (.17, .2, .17), col, .05)
    for z in Z[1:3]: tube((0, 0, z - .1), (0, 0, z + .1), .2, .2, ROBE, 6, .025); tube((0, 0, z - .03), (0, 0, z + .03), .215, .215, GOLD, 6, .01)
    spike((0, 0, -2.1), (0, 0, -2.42), .1, IRON); tube((0, 0, 1.92), (0, 0, 2.12), .18, .26, GOLD, 6, .025)
    bar((.12, .06, .5), (.3, .1, .06), .13, .03, ROBE, .008, (0, 1, 0), .07); bar((-.12, .06, .5), (-.24, .14, -.04), .11, .03, ROBE_L, .008, (0, 1, 0), .06)
    m = Matrix.Translation((0, 0, 2.42)) @ Matrix.Scale(1.35, 4)                                                                             # a horned skull, its lid off
    mini_skull(m); 
    for s in (-1, 1):
        q = [V((s * .24, 0, 2.62)), V((s * .62, 0, 2.7)), V((s * .84, .04, 3.06)), V((s * .74, .06, 3.5)), V((s * .5, .06, 3.78))]; r = [.17, .15, .12, .08, .02]
        for i in range(4): d = (q[i + 1] - q[i]).normalized(); tube(q[i] - d * .03, q[i + 1] + d * .02, r[i], r[i + 1], HORN if i < 2 else HORN_L, 6, .018, 1, HORN_L)
        d = (q[1] - q[0]).normalized(); tube(q[0].lerp(q[1], .4) - d * .05, q[0].lerp(q[1], .4) + d * .05, .19, .19, GOLD, 6, .012)
    on("Orb"); flame(at("Orb") + V((0, 0, -.32)), 1.05, .33)


def book():
    m = Matrix.Translation(at("Book")) @ R(-40, 0, 26)
    for s in (-1, 1):
        n = m @ R(0, s * -18, 0); on("Book", n)
        box((s * .5, 0, -.04), (1.0, 1.24, .1), ROBE_D, .025); box((s * .46, 0, .09), (.86, 1.1, .17), PAGE, .02)
        for y in (-.56, .56): box((s * .94, y, -.01), (.2, .2, .16), GOLD, .025)
        for i in range(5): box((s * .46 + (.07 if i == 4 else 0), .38 - i * .19, .18), (.6 - .16 * (i == 4), .055, .02), rgb(52, 150, 78), 0)
        for i in range(4): spike((s * (.2 + i * .2), -.55, .05), (s * (.2 + i * .2), -.74, .1), .055, BONE)                                                 # it has teeth
    on("Book", m); box((0, 0, -.08), (.17, 1.26, .14), GOLD_D, .02); bar((.05, -.56, .12), (.12, -1.0, .0), .11, .025, FLAME, .004, (0, 0, 1))
    n = m @ R(0, 18, 0); on("Book", n); mini_skull(Matrix.Translation((-.5, 0, -.1)) @ R(90, 0, 0) @ R(0, 0, 0) @ Matrix.Scale(1.0, 4))


def rune():
    """The circle on the ground that bonelings climb out of. Two units across."""
    on("Rune", Matrix.Translation(at("Rune"))); t = []; P = lambda a, r: (math.cos(a) * r, math.sin(a) * r, 0)
    def ring(r0, r1, n=28):
        for i in range(n): a, b = math.tau * i / n, math.tau * (i + 1) / n; t.append([P(a, r0), P(a, r1), P(b, r1), P(b, r0)])
    ring(1.86, 2.0); ring(1.46, 1.53); ring(.44, .52, 14)
    for i in range(5): a, b = math.tau * i / 5 + math.pi / 2, math.tau * (i + 2) / 5 + math.pi / 2; w = V(P(a + math.pi / 2 + math.tau / 5, .04)); t.append([V(P(a, 1.46)) - w, V(P(b, 1.46)) - w, V(P(b, 1.46)) + w, V(P(a, 1.46)) + w])
    for i in range(15): a = math.tau * i / 15; t.append([P(a - .05, 1.6), P(a - (.02 if i % 3 else .07), 1.8), P(a + (.05 if i % 2 else .1), 1.8), P(a + .02, 1.6)])
    poly(t, WHITE)


def bolt(name):
    def f():
        m = Matrix.Translation(at(name)); on(name, m)
        stack([(.42, .3, .26, -.34, .12), (.18, .46, .42, -.46, .17), (-.1, .44, .44, -.4, .17), (-.24, .32, .44, -.2, .12)], MIST, .03, None, WHITE); stack([(-.36, .26, .42, -.05, .08), (-.52, .2, .36, .02, .07)], MIST, .025, R(-14, 0, 0))
        for s in (-1, 1):
            bar((s * .3, .02, -.1), (s * .235, .14, -.46), .11, .24, MIST, .02, (0, 1, 0)); hull([(s * x, y, z) for x, z in ((.06, -.05), (.32, -.09), (.35, .12), (.08, .04)) for y in (.3, .465)], DEEP, .01)
            spike((s * .34, -.04, .26), (s * .66, -.1, .62), .1, FLAME)                                                                          # horned, like him
        hull([(x, y, z) for x, z in ((-.05, -.16), (.05, -.16), (0, -.07)) for y in (.3, .465)], DEEP, 0)
        for i in range(4): box(((i - 1.5) * .12, .4, -.27), (.09, .09, .11), WHITE, .012)
        for x, z, L, r in ((0, .3, 1.25, .2), (.26, .1, .95, .17), (-.26, .12, 1.05, .17), (.0, -.14, .8, .15)): hull([(x + a * r, -.28 + b, z + k * r) for a, b, k in ((1, 0, 0), (-1, 0, 0), (0, 0, 1), (0, 0, -1), (0, .15, 0))] + [(x * 1.5, -.28 - L, z * 1.3 + .1)], FLAME, .012, None, MIST)
    return f


# ------------------------------------------------------------------ the bonelings

def small_body():
    k = .66; moved(Matrix.Translation((0, .06, 2.06 - 3.62 * k)) @ Matrix.Scale(k, 4), sk.skull)
    on("Chest"); box((0, .02, 1.6), (.2, .2, .74), BONE_D, .035)
    for z, w in ((1.9, .4), (1.7, .43), (1.5, .36)):
        for s in (-1, 1): bar((s * .04, .3, z - .02), (s * w * .78, .24, z + .02), .11, .1, BONE, .025, (0, 1, 0)); bar((s * w * .74, .25, z + .02), (s * w, -.02, z + .05), .11, .1, BONE_D, .025, (s, 0, 0)); bar((s * w, .0, z + .05), (s * .08, -.16, z + .06), .1, .09, BONE_D, .02, (0, 1, 0))
    box((0, .31, 1.76), (.13, .1, .42), BONE, .025, (0, 0, 0), BONE_L); bar((-.5, 0, 1.96), (.5, 0, 1.96), .13, .15, BONE, .035, (0, 1, 0))
    stack([(1.94, .42, .38, -.34, .16), (2.12, .36, .34, -.32, .15)], ROBE, .035, top=ROBE_L); hull([(x, y, z) for x, y, z in ((-.3, .32, 2.04), (.32, .32, 2.04), (-.26, .42, 1.98), (.28, .42, 1.98), (.1, .42, 1.6), (.12, .36, 1.6))], ROBE, .015, None, ROBE_L)  # a scrap of the master's robe
    on("Hips"); hull([(s * x, y, z) for s in (-1, 1) for x, y, z in ((.34, .1, 1.3), (.36, -.12, 1.28), (.16, .14, 1.0), (.18, -.12, .98), (.3, 0, 1.02))], BONE, .04, None, BONE_L); bar((-.36, .0, 1.2), (.36, .0, 1.16), .13, .38, g.LEATHER_D, .025, (0, 1, 0)); box((.02, .2, 1.17), (.18, .08, .16), GOLD, .02)
    on("Rag"); hull([(x, y, z) for x, y, z in ((-.22, .2, 1.16), (.22, .2, 1.16), (-.26, .28, .82), (.2, .28, .86), (-.22, .24, 1.16), (.22, .24, 1.16), (-.08, .3, .62), (-.04, .33, .64), (.2, .32, .84), (-.26, .32, .82))], ROBE, .012, None, ROBE_L)
    on("Wisp"); flame(at("Wisp") + V((0, 0, .06)), .62, .2, (0, -.12))


def small_limbs():
    for s, k, side in ((1, "R", "Right"), (-1, "L", "Left")):
        sh, el, wr, hp, kn, an = [at(n + k) for n in ("Shoulder", "Elbow", "Wrist", "Hip", "Knee", "Ankle")]
        on(side + "UpperArm"); box(sh, (.24, .25, .24), BONE_L, .06); bar(sh, el, .14, .14, BONE, .03, (0, 1, 0))
        on(side + "LowerArm"); box(el, (.2, .2, .2), BONE_L, .05); bar(el, wr, .13, .13, BONE, .03, (0, 1, 0), .15, .15)
        if s < 0: f = (wr - el); bar(el + f * .4, el + f * .85, .22, .22, ROBE, .025, (0, 1, 0))
        on(side + "UpperLeg"); box(hp, (.22, .22, .2), BONE_L, .05); bar(hp, kn, .15, .15, BONE, .03, (0, 1, 0))
        on(side + "LowerLeg"); box(kn, (.23, .23, .2), BONE_L, .05); bar(kn, an, .14, .14, BONE, .03, (0, 1, 0))
        on(side + "Foot", Matrix.Translation((an.x, an.y, 0)) @ R(0, 0, -s * 9)); box((0, 0, .14), (.22, .26, .2), BONE_L, .05)
        for i in (-1, 0, 1): hull([(i * .1 + a * .06 + i * y * .12, y, z) for a in (-1, 1) for y, z in ((-.06, .0), (-.06, .16), (.42, .0), (.36, .11))], BONE, .02, None, BONE_L)
    on("RightHand", Matrix.Translation(at("Grip"))); hull([(x, y, z) for x in (-.13, .13) for y, z in ((-.2, -.14), (-.2, .14), (-.04, .16), (-.04, -.16))], BONE, .035, None, BONE_L)
    for i in range(3): z = .11 - i * .11; bar((.12, -.1, z), (.14, .12, z), .1, .1, BONE_L, .022, (0, 0, 1)); bar((.14, .1, z), (-.12, .14, z), .09, .1, BONE, .022, (0, 0, 1))
    on("LeftHand", Matrix.Translation(at("WristL"))); box((0, .05, -.1), (.2, .24, .16), BONE, .04, (0, 0, 0), BONE_L)
    for i in range(3): y = .14 - i * .09; bar((-.02, y, -.14), (-.05, y + .02, -.28), .08, .08, BONE_L, .02, (0, 1, 0)); bar((-.05, y + .02, -.27), (.05, y + .04, -.38), .07, .07, BONE, .018, (0, 1, 0), .04, .04)


def club():
    """A heavy lump of bone, iron bands round it and spikes hammered in."""
    G = at("Grip"); on("Club", Matrix.Translation(G) @ R(-24, 0, 0))
    tube((0, 0, -.46), (0, 0, -.32), .1, .15, IRON, 6, .02, 1, IRON_L)
    tube((0, 0, -.36), (0, 0, .5), .085, .1, BONE, 6, .02, 1, BONE_L); tube((0, 0, .44), (0, 0, .78), .1, .22, BONE, 7, .02, 1, BONE_L); tube((0, 0, .74), (0, 0, 1.44), .22, .32, BONE, 7, .03, 1, BONE_L); tube((0, 0, 1.4), (0, 0, 1.6), .32, .2, BONE, 7, .03, 1, BONE_L)
    for z in (-.2, -.06, .08, .22): tube((0, 0, z), (0, 0, z + .1), .118, .118, ROBE if z < .2 else ROBE_L, 6, .014)
    for z, r in ((.78, .245), (1.3, .33)): tube((0, 0, z), (0, 0, z + .13), r, r + .02, IRON, 7, .018, 1, IRON_L)
    spike((0, 0, 1.55), (0, 0, 1.92), .1, IRON_L)
    for i in range(7):
        a = math.tau * i / 7; z = 1.02 if i % 2 else 1.18; d = V((math.cos(a), math.sin(a), .16)); spike(V((0, 0, z)) + d * .22, V((0, 0, z)) + d * .56, .085, BONE_L)


def main():
    a = sys.argv[sys.argv.index("--") + 1:]; bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.preferences.addon_enable(module="cycles"); opt = dict(zip(a[::2], a[1::2])); data = {}
    big = opt.get("--who", "warlock") == "warlock"
    try:
        g.J = WARLOCK if big else BONELING; g.GLOWS = {"Orb", "EyeGlow", "Rune", "Soul", "PalmFire", "Wisp"}; g.BRIGHT = {BONE_L, MIST, FLAME}
        g.PLAIN = g.GLOWS | {"Staff", "Book", "SkullA", "SkullB", "SkullC", "Club", "Skull", "Hood", "Ribs", "TailUpper", "TailLower"} | (set() if big else {n for _, n, _ in BONELING.values()})
        groups = ((head, body, skirts, cape, arms, staff), (book,), (rune,), (bolt("SkullA"),), (bolt("SkullB"),), (bolt("SkullC"),)) if big else ((small_body, small_limbs, club),)
        for group in groups:                                                                                                                # things that move freely are shaded apart
            g.pieces.clear()
            for f in group: f()
            data.update(g.finish())
        g.CENTRE, g.LENS = (3.7, 42) if big else (1.9, 88)
        msg = "tris %d %s" % (sum(map(len, data.values())), {k: len(v) for k, v in data.items()})
        if "--out" in opt: g.export(data, opt["--out"])
        if "--render" in opt: g.render(data, opt["--render"], tint)
    except Exception: msg = traceback.format_exc()
    if "--log" in opt: open(opt["--log"], "w").write(msg)
    print(msg)


def tint():
    for k in g.GLOWS:
        if k in bpy.data.materials: b = bpy.data.materials[k].node_tree.nodes["Principled BSDF"]; b.inputs["Emission Color"].default_value = (.12, 1, .16, 1); b.inputs["Emission Strength"].default_value = 2.5


if __name__ == "__main__": main()
