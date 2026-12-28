"""
The Alpha, the wolves' boss, built on the war wolf's body with blender_goblin.py's tools.

    blender -b --python tools/blender_alpha.py -- [--render DIR] [--out DIR]

Same axes and the same joints as the wolf, in the wolf's size; the game makes it
bigger. EyeGlow is painted by the game. Tag is the skull on its collar.
"""
import bpy, math, random, sys, os, traceback
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blender_fine as f, blender_goblin as g
from blender_fine import sweep, ring, smooth, lathe
import blender_wolf as w
from blender_goblin import V, R, rgb, hull, box, bar, frame, on, Matrix
from blender_wolf import at, BIG
w.tuft = f.lock


def tuft(p, d, L, wide, col, t=.16, top=None, up=(0, 0, 1)):
    """A lock of fur, or one curved spike if it is bone."""
    if col != BONE: return f.lock(p, d, L, wide, col, t, top, up)
    p, d = V(p), V(d).normalized(); u = V(up); u = (u - d * u.dot(d)).normalized(); sweep(smooth([p - d * .16, p + d * L * .3 - u * L * .04, p + d * L * .68, p + d * L + u * L * .2], 4), [wide * .5 * k for k in (.9, 1.05, 1.08, 1.0, .92, .84, .75, .65, .55, .43, .3, .16, 0)], BONE, 12, BONE_L, u, .8)


OPT = os.environ.get("OPT", "1"); STAGE = int(OPT)

w.FUR, w.FUR_L, w.FUR_D = rgb(58, 57, 72), rgb(98, 98, 118), rgb(36, 35, 48)
w.MANE, w.MANE_L, w.PALE, w.PALE_L = rgb(176, 184, 204), rgb(236, 240, 248), rgb(150, 154, 172), rgb(214, 218, 228)
w.SCAR = rgb(206, 58, 50)
if STAGE == 2: w.FUR, w.FUR_L, w.FUR_D, w.MANE, w.MANE_L = rgb(44, 38, 46), rgb(84, 68, 78), rgb(28, 24, 32), rgb(118, 48, 46), rgb(240, 128, 78)
if STAGE == 3: w.FUR, w.FUR_L, w.FUR_D, w.MANE, w.MANE_L, w.PALE, w.PALE_L, w.NOSE = rgb(54, 124, 176), rgb(130, 214, 246), rgb(34, 72, 128), rgb(110, 206, 246), (.92, 1, 1), rgb(92, 180, 226), rgb(206, 246, 255), rgb(24, 50, 92)
BONE, BONE_L, HOLE = rgb(214, 202, 172), rgb(242, 234, 212), rgb(34, 24, 32)
IRON, IRON_L = rgb(78, 80, 98), rgb(136, 144, 166)
f.HARD |= {IRON, IRON_L}; g.GLOWS = {"EyeGlow", "Glow"}; g.EDGE = {}


def small_skull(m, k=1.0):
    """What is left of someone who came too close."""
    q = m @ Matrix.Scale(k, 4)
    g.stack([(.26, .17, .16, -.2, .06), (.1, .27, .24, -.26, .09), (-.08, .22, .24, -.18, .08)], BONE, .025, q, BONE_L)
    hull([(x, y, z) for x in (-.13, .13) for y in (.02, .22) for z in (-.24, -.06)], BONE, .02, q)
    for s in (-1, 1): hull([(s * x, y, z) for x, z in ((.05, .0), (.18, -.02), (.19, .11), (.06, .1)) for y in (.16, .262)], HOLE, .008, q)
    for i in (-1, 0, 1): hull([(i * .075 + a * .012, y, z) for a in (-1, 1) for y in (.2, .235) for z in (-.23, -.12)], HOLE, 0, q)


def link(m, col=IRON, r=.17, t=.055):
    """One chain link, longer than it is wide."""
    ring(m @ R(90) @ Matrix.Diagonal((1, 1.45, 1, 1)), r, t, col, 18, 7, IRON_L if col == IRON else None)


def chain(points, r=.17):
    for i, (a, b) in enumerate(zip(points, points[1:])):
        a, b = V(a), V(b); link(Matrix.Translation(a.lerp(b, .5)) @ (b - a).to_track_quat("Z", "Y").to_matrix().to_4x4() @ R(0, 0, 90 * (i % 2)), r=r)


def sword(m, L=.9):
    """Left in it by a guard."""
    hull([(x, y, z) for x, y, z in ((-.09, 0, -.5), (.09, 0, -.5), (0, .035, -.5), (0, -.035, -.5), (-.1, 0, L), (.1, 0, L), (0, .04, L), (0, -.04, L))], g.PALE, .008, m)
    q = m @ Matrix.Translation((0, 0, L)); hull([(x, y, z) for x in (-.3, .3) for y in (-.07, .07) for z in (0, .12)], g.BRASS, .02, q)
    hull([(x, y, z) for x in (-.055, .055) for y in (-.055, .055) for z in (.1, .46)], g.STRAP, .015, q); hull([(x, y, z) for x in (-.1, .1) for y in (-.09, .09) for z in (.44, .6)], g.BRASS, .03, q)


def arrow(p, d, L=.8):
    p, d = V(p), V(d).normalized(); e = p + d * L; bar(p - d * .3, e, .06, .06, g.TAN, .01, (1, 0, 0)); s = d.cross(V((1, 0, 0))).normalized()
    for v in (s, d.cross(s)): hull([e - d * q + v * k + n for q, k in ((.32, .04), (.24, .15), (0, .15), (.04, -.15), (.28, -.15), (.32, -.04)) for n in (d.cross(v) * .01, d.cross(v) * -.01)], g.RED, 0)


def mane():
    M, L, D = w.MANE, w.MANE_L, w.PALE
    on("Neck")                                                                                                          # two more rows, wider than the wolf's whole ruff
    for y, z, r, n, off, long, wide in ((.98, 3.3, 1.02, 13, .5, 1.12, .62), (.55, 3.06, 1.06, 13, 0, 1.2, .66)):
        for i in range(n):
            a = math.radians(-78 + (i + off) * 336 / n); x, u = math.cos(a), math.sin(a)
            tuft((x * r, y - u * .16, z + u * r * .92), (x * .74, -.8, u * .72), long, wide, M if i % 3 else D, .24, L, (x, 0, u))
    on("Hackles")                                                                                                       # a crest down the back
    for y, z, h, t in ((.75, 3.95, 1.25, .74), (.35, 3.98, 1.35, .78), (-.05, 3.92, 1.2, .72), (-.4, 3.8, 1.0, .64)):
        tuft((0, y, z), (0, -.72, .9), h, t, M, .3, L)
        for s in (-1, 1): tuft((s * .42, y - .08, z - .12), (s * .5, -.82, .58), h * .82, t * .74, D, .22, L, (s * .5, 0, 1))
    on("Hips")
    for y, h in ((-.2, .95), (-.65, .85), (-1.1, .75), (-1.55, .62)): tuft((0, y, 3.55), (0, -.86, .62), h, .52, M, .24, L)
    on("Chest")                                                                                                         # shaggy shoulders and breast
    for s in (-1, 1):
        for y, z, x in ((.75, 3.42, .92), (.3, 3.3, .98), (-.1, 3.12, .94)): tuft((s * x, y, z), (s * .5, -.8, -.42), .85, .5, M, .2, L, (s, 0, .3))
    for x, z, h in ((0, 2.42, .95), (-.36, 2.62, .8), (.36, 2.62, .8), (-.2, 2.05, .75), (.2, 2.05, .75)): tuft((x, 1.5, z), (x * .4, .34, -1), h, .46, M, .2, L, (0, 1, 0))
    on("Tail3")
    c = at("Tail3")
    for s in (-1, 1): tuft(c + V((s * .32, -.1, .05)), (s * .4, -1, .12), 1.3, .5, M, .26, L)
    tuft(c + V((0, -.3, .3)), (0, -1, .42), 1.3, .52, M, .26, L)
    for s in (-1, 1): on("RightForearm" if s > 0 else "LeftForearm"); e = at("ElbowR" if s > 0 else "ElbowL"); tuft(e + V((0, -.2, .05)), (0, -.8, -.6), .72, .42, M, .18, L, (0, -1, 0))


def head():
    on("Head", BIG)
    for s in (-1, 1):                                                                                                   # sabre teeth
        x, y = s * .255, 3.6; sweep(smooth([(x, y, 3.68), (x + s * .03, y + .07, 3.4), (x + s * .045, y + .05, 3.1), (x + s * .03, y - .06, 2.76)], 4), [.1, .108, .112, .112, .108, .102, .095, .086, .075, .062, .047, .028, 0], w.TOOTH, 12, w.TOOTH, (0, 1, 0))
        for y2, z, L, d in ((2.3, 3.95, .95, -.05), (2.1, 3.62, 1.0, -.4), (2.2, 4.25, .8, .35)): tuft((s * .8, y2, z), (s * .8, -.75, d), L, .42, w.MANE, .18, w.MANE_L, (s, .4, 0))
    # bone crest over the brow: the last alpha's muzzle, tied on
    hull([(s * x, y, z) for s in (-1, 1) for x, y, z in ((.5, 2.5, 4.62), (.36, 2.95, 4.36), (.2, 3.3, 4.16), (.46, 2.2, 4.84), (.2, 3.2, 4.34), (.3, 2.7, 4.68), (.36, 1.95, 4.95), (.12, 2.4, 4.96))], BONE, .04, None, BONE_L)
    for y, z, h in ((2.86, 4.6, .5), (2.52, 4.86, .72), (2.12, 5.0, .92)): tuft((0, y, z), (0, -.62, .85), h, .3, BONE, .24, BONE_L)
    for s in (-1, 1):
        for x, y, z, h in ((.36, 2.42, 4.82, .5), (.42, 2.02, 4.94, .62)): tuft((s * x, y, z), (s * .5, -.62, .8), h, .24, BONE, .18, BONE_L)
        bar((s * .5, 2.2, 4.72), (s * .95, 1.7, 4.1), .1, .05, g.STRAP, .012, (s, 0, 0))
        bar((s * .36, 2.92, 4.42), (s * .44, 2.72, 4.6), .035, .05, HOLE, 0, (0, 1, 1))
    on("EarLeft", BIG); m = Matrix.Translation((-1.0, 1.84, 5.02)) @ R(0, 0, 10)
    link(m @ Matrix.Diagonal((1, 1, .7, 1)), g.BRASS, .13, .03); link(m @ Matrix.Translation((.02, -.02, -.2)) @ Matrix.Diagonal((1, 1, .7, 1)) @ R(0, 0, 90), g.BRASS, .1, .025)


def trophies():
    g.pieces[:] = [p for p in g.pieces if p[0] != "Tag"]
    on("Neck")                                                                                                          # iron collar over the leather one, and what hangs from it
    m = Matrix.Translation((0, 1.8, 3.5)) @ R(-38, 0, 0) @ R(90); ring(m, 1.05, .07, IRON, 48, 10, IRON_L, 1.9)
    for z in (-.11, .11): ring(m @ Matrix.Translation((0, 0, z)), 1.09, .04, IRON, 48, 8, IRON_L)
    p = at("Tag"); on("Tag"); link(Matrix.Translation(p + V((0, .1, -.06))), r=.13); small_skull(Matrix.Translation(p + V((0, .16, -.52))) @ R(-6, 0, 0), 1.15)
    on("Neck")
    for s in (-1, 1): q = p + V((s * .56, -.12, .2)); link(Matrix.Translation(q) @ R(0, s * 16, 0), r=.11); small_skull(Matrix.Translation(q + V((s * .06, .04, -.4))) @ R(-4, s * 12, -s * 34), .84)
    on("Chest")                                                                                                         # it has been hunted before
    sword(Matrix.Translation((-.42, .12, 3.7)) @ R(-22, -26, 14)); arrow((.62, -.12, 3.5), (.62, -.5, .75)); arrow((.86, .3, 3.2), (.95, -.35, .5), .7)
    on("Hips"); arrow((-.5, -1.35, 3.35), (-.5, -.55, .8), .75)
    for s in (-1, 1):                                                                                                   # big old scars down the flank
        for i in range(3): bar((s * .79, -.45 - i * .24, 3.2), (s * .83, -.78 - i * .24, 2.62), .06, .06, w.SCAR, .012, (1, 0, 0), .02)
    on("RightArm"); s = 1                                                                                               # one stolen shoulder plate
    m = Matrix.Translation((.98, .86, 2.96)) @ R(0, 58, 0)
    hull([(x, y, z) for x, y, z in ((-.46, -.5, 0), (-.46, .5, 0), (.52, -.42, 0), (.52, .42, 0), (-.3, -.34, .24), (-.3, .34, .24), (.34, -.28, .22), (.34, .28, .22))], IRON, .045, m, IRON_L)
    for x, y in ((-.02, -.18), (-.02, .2), (.3, 0)): hull([(x + a * .13, y + b * .13, .2) for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1))] + [(x, y, .62)], IRON_L, .012, m)
    for y in (-.3, .3): bar((.6, .86 + y * .9, 3.36), (1.12, .86 + y, 2.4), .13, .06, g.STRAP, .015, (1, 0, 0))
    on("LeftForearm"); wr = at("WristL")                                                                                # the shackle it broke out of
    c = Matrix.Translation(wr + V((0, -.04, .34))); ring(c, .4, .065, IRON, 30, 10, IRON_L, 2.0)
    for z in (-.12, .12): ring(c @ Matrix.Translation((0, 0, z)), .43, .035, IRON, 30, 8, IRON_L)
    c = wr + V((-.42, -.1, .3)); chain([c, c + V((-.16, -.06, -.24)), c + V((-.2, -.2, -.5)), c + V((-.22, -.52, -.68))], .12)


def ball(c, r, col, top=None): hull([V(c) + V((math.cos(math.tau * (i + o) / 9) * q * r[0], math.sin(math.tau * (i + o) / 9) * q * r[1], z * r[2])) for z, q, o in ((-.85, .5, 0), (-.3, .95, .5), (.35, .94, 0), (.88, .46, .5)) for i in range(9)], col, .02, None, top)


def face():
    """A long, lean snarl. Replaces the wolf's blocks and keeps its teeth, nose and eyes."""
    F, L, D, P, PL = w.FUR, w.FUR_L, w.FUR_D, w.PALE, w.PALE_L; soft = (F, D, P, PL, w.MANE, w.MANE_L)
    g.pieces[:] = [p for p in g.pieces if not (p[0] in ("Head", "Jaw") and p[1] in soft and (p[4] > 0 or p[6] is True)) and not p[0].startswith("Ear")]
    on("Head", BIG); ball((0, 1.95, 4.14), (.8, .8, .64), F, L)
    sweep(smooth([(0, 2.2, 3.98), (0, 2.7, 3.9), (0, 3.15, 3.82), (0, 3.52, 3.78), (0, 3.78, 3.77)], 3), [.56, .54, .5, .45, .41, .375, .34, .32, .3, .285, .27, .24, .17], P, 16, PL, (0, 0, 1), .86)
    sweep(smooth([(0, 2.1, 4.7), (0, 2.55, 4.42), (0, 3.0, 4.18), (0, 3.4, 4.05), (0, 3.68, 3.99)], 3), [.4, .37, .33, .28, .24, .21, .19, .175, .165, .155, .15, .14, .1], F, 12, L, (0, 0, 1), .8)
    for s in (-1, 1):
        sweep(smooth([(s * .13, 3.74, 3.7), (s * .28, 3.45, 3.68), (s * .37, 3.05, 3.72), (s * .5, 2.6, 3.66), (s * .62, 2.25, 3.62)], 3), [.06, .08, .09, .095, .1, .1, .1, .11, .12, .13, .14, .14, .1], P, 10, PL)          # lip, drawn up
        for y in (3.42, 3.2, 2.98): sweep(smooth([(s * .14, y + .1, 4.1), (s * .27, y + .02, 4.0), (s * .37, y - .1, 3.8)], 3), [0, .05, .062, .066, .06, .045, 0], P, 8, PL)                                               # snarl folds
        sweep(smooth([(s * .5, 2.72, 3.9), (s * .78, 2.4, 3.92), (s * .84, 2.0, 4.0), (s * .7, 1.6, 4.0)], 3), [.12, .19, .23, .25, .26, .26, .25, .22, .16, .1], F, 10, L)                                                   # cheekbone
        sweep(smooth([(s * .04, 3.0, 4.18), (s * .3, 2.96, 4.36), (s * .62, 2.72, 4.55), (s * .94, 2.28, 4.8)], 4), [.07, .11, .13, .14, .145, .145, .14, .13, .12, .1, .08, .05, 0], F, 12, L, (0, 0, 1), .8)                  # brow
        n = "EarRight" if s > 0 else "EarLeft"; on(n, BIG)
        sweep(smooth([(s * .5, 1.82, 4.42), (s * .6, 1.86, 4.84), (s * .72, 1.8, 5.26), (s * .84, 1.66, 5.78)], 4), [.3, .35, .37, .37, .365, .345, .315, .275, .23, .18, .125, .065, 0], F, 14, L, (0, 1, 0), .34)
        sweep(smooth([(s * .5, 1.94, 4.6), (s * .6, 1.97, 4.92), (s * .71, 1.9, 5.24), (s * .8, 1.75, 5.6)], 4), [.12, .2, .225, .23, .225, .21, .19, .165, .135, .105, .07, .035, 0], w.INNER, 12, None, (0, 1, 0), .24)
        for k in (0, 1): w.tuft((s * (.42 + k * .2), 1.96, 4.62), (s * .15, .1, 1), .42 - k * .08, .2, P, .1, PL, (0, 1, 0))
        on("Head", BIG)
    on("Jaw", BIG); sweep(smooth([(0, 2.05, 3.36), (0, 2.6, 3.32), (0, 3.1, 3.3), (0, 3.45, 3.33), (0, 3.6, 3.37)], 3), [.42, .43, .42, .39, .36, .33, .3, .28, .26, .24, .21, .17, .09], P, 14, PL, (0, 0, 1), .46)


def muscle():
    """Shape under the fur, so that melting it together leaves something to see."""
    F, L, D = w.FUR, w.FUR_L, w.FUR_D
    for s, n in ((1, "Right"), (-1, "Left")):
        k = n[0]; sh, el, wr, hp, kn, hk = [at(j + k) for j in ("Shoulder", "Elbow", "Wrist", "Hip", "Knee", "Hock")]
        on("Chest"); ball((s * .76, .72, 2.95), (.38, .6, .7), F, L)
        for i in range(4): sweep(smooth([(s * .7, -.1 - i * .2, 3.3), (s * .9, .0 - i * .2, 2.9), (s * .78, .1 - i * .2, 2.4)], 3), [.0, .05, .07, .075, .07, .05, 0], F, 8, L, (s, 0, 0), 1, 1)
        on(n + "Arm"); ball(sh.lerp(el, .35) + V((s * .06, .12, 0)), (.26, .36, .56), F, L)
        on(n + "Forearm"); sweep(smooth([el + V((0, -.1, .1)), el.lerp(wr, .3) + V((0, .02, 0)), wr + V((0, 0, .05))], 4), [.28, .31, .32, .31, .285, .26, .24, .225, .215], F, 12, L)
        g.pieces[:] = [p for p in g.pieces if not (p[0] == n + "Forearm" and p[1] == g.LEATHER)]; d = (wr - el).normalized()
        for t, r in ((.5, .3), (.66, .275), (.82, .26)): ring(Matrix.Translation(el + d * t) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4() @ R(t * 14 - 8, 4), r, .045, g.LEATHER, 26, 8, g.TAN, 1.7)
        on("Hips"); ball((s * .5, -1.35, 2.98), (.4, .72, .58), F, L)
        g.pieces[:] = [p for p in g.pieces if not (p[0] in (n + "Thigh", n + "Shin", n + "Forearm") and p[1] in (F, D) and p[4] == 2)]; on(n + "Thigh")          # legs drawn afresh: heavy at the top, lean below
        sweep(smooth([hp + V((s * .06, -.1, .42)), hp.lerp(kn, .3) + V((s * .1, -.12, 0)), hp.lerp(kn, .7) + V((s * .05, .0, 0)), kn + V((0, .06, -.12))], 4), [.42, .54, .6, .62, .61, .57, .52, .47, .42, .38, .35, .31, .22], F, 14, L, (0, 1, 0), 1)
        on(n + "Shin"); d = hk - kn; sweep(smooth([kn + V((0, .04, .1)), kn + d * .4, hk + V((0, .03, .05)), hk + V((0, .02, -.12))], 4), [.24, .28, .29, .28, .26, .235, .21, .19, .175, .175, .17, .15, .1], F, 12, L)
        on(n + "Foot"); sweep(smooth([hk + V((0, -.02, .12)), hk + V((0, .1, -.32)), V((hk.x, hk.y + .3, .3))], 4), [.13, .18, .19, .18, .175, .175, .18, .19, .2], D, 12, F)
        on(n + "Forearm"); sweep([el + V((0, -.06, .16)), el + V((0, -.05, 0)), el.lerp(wr, .3)], [.2, .3, .3], F, 12, L)
    on("Neck"); ball((0, 1.35, 3.05), (.6, .6, .7), w.PALE, w.PALE_L)


def sculpt(skin):
    fur = {w.FUR, w.FUR_L, w.FUR_D, w.MANE, w.PALE, w.PALE_L}; soft = lambda p: p[1] in fur and (p[4] > 0 or p[6] is True or id(p) in skin)
    for b, v, n in (("Hips", .06, 2600), ("Chest", .06, 3600), ("Neck", .06, 1800), ("Head", .036, 7000), ("Jaw", .033, 2000), ("EarRight", .03, 1200), ("EarLeft", .03, 1200), ("Tail1", .05, 700), ("Tail2", .05, 800), ("Tail3", .05, 900)): f.fuse(b, soft, v, 4 if b in ("Head", "Jaw") else 2 if b[0] == "E" else 7, n)
    for q in ("Right", "Left"):
        for b, v, n in (("Arm", .045, 1500), ("Forearm", .04, 1100), ("Paw", .03, 2300), ("Thigh", .05, 1500), ("Shin", .035, 800), ("Foot", .03, 2300)): f.fuse(q + b, soft, v, 5 if b in ("Paw", "Foot") else 7, n)


def coat():
    """Short fur lying back along the body, so skin does not look like plastic."""
    r = random.Random(5); F, L = w.FUR, w.FUR_L
    for b, n, k in (("Hips", 46, .42), ("Chest", 34, .4), ("RightThigh", 26, .34), ("LeftThigh", 26, .34), ("RightArm", 16, .3), ("LeftArm", 16, .3), ("RightShin", 8, .2), ("LeftShin", 8, .2), ("Tail1", 14, .36), ("Tail2", 16, .4), ("Head", 26, .24)):
        bm = next((p[3] for p in g.pieces if p[0] == b and isinstance(p[6], f.np.ndarray)), None)
        if not bm: continue
        fs = [q for q in bm.faces if q.normal.z > -.55 and (b != "Head" or q.calc_center_median().y < 2.75) and (b != "Chest" or q.normal.z < .8)]; on(b); got = []
        for q in r.choices(fs, [q.calc_area() for q in fs], k=n * 6):
            c, m = q.calc_center_median(), q.normal
            if len(got) >= n or any((c - o).length < k * .55 for o in got): continue
            got.append(c.copy()); d = V((r.uniform(-.15, .15), -1, -.5)); d = (d - m * d.dot(m)).normalized() + m * .2; e = d.normalized(); s2 = k * r.uniform(.8, 1.2)
            sweep([c - e * s2 * .3 - m * .05, c + e * s2 * .1 + m * .012, c + e * s2 * .5 + m * .03, c + e * s2 * .85 + m * .03, c + e * s2 * 1.1 + m * .06], [s2 * .16, s2 * .27, s2 * .25, s2 * .13, 0], F, 7, L, m, .34, 0, None, None, True)


def wounds():
    """Old scars burning, or the light inside it."""
    on("Glow")
    for q in ([(.88, -.5, 3.3), (.94, -.72, 2.95), (.92, -.6, 2.6), (.9, -.95, 2.3)], [(.86, -1.0, 3.2), (.98, -1.2, 2.8), (.98, -1.05, 2.45)], [(1.0, 1.0, 3.3), (1.12, .8, 2.95), (1.1, 1.0, 2.6)]):
        for s in (-1, 1): sweep([(s * (x + .04), y, z) for x, y, z in q], [.02] + [.06] * (len(q) - 2) + [.0], (1, 1, 1), 8)


def tint():
    f.glow("EyeGlow", {1: (1, .05, .03), 2: (1, .3, .02), 3: (.7, 1, 1)}[STAGE], 2.2); f.glow("Glow", (1, .2, .01) if STAGE == 2 else (.6, 1, 1), 1.6)
    if STAGE == 3:
        for m in bpy.data.materials: b = m.node_tree.nodes["Principled BSDF"]; b.inputs["Alpha"].default_value = .8; (f.glow(m.name, (.05, .35, .8), .25) if m.name not in g.GLOWS else None)


def main():
    global hull
    opt = f.start()
    try:
        for q in (w.body, w.neck, w.head, w.legs, w.tail): q()
        real_lock, f.lock = f.lock, lambda *k, **q: None; w.tuft = f.lock; was = list(g.pieces); n0 = {id(p) for p in was}; muscle(); face(); skin = {id(p) for p in g.pieces if id(p) not in n0 and p[4] == 0}; held = list(g.pieces); f.lock = w.tuft = real_lock
        trophies(); mane()
        if STAGE == 3: real = hull; hull = lambda pts, col, *k, **q: None if col == BONE else real(pts, col, *k, **q); keep = link, bar; globals().update(link=lambda *k, **q: None, bar=lambda *k, **q: None); head(); hull = real; globals().update(link=keep[0], bar=keep[1])
        else: head()
        if STAGE == 3: gone = (IRON, IRON_L, g.STRAP, g.LEATHER, g.TAN, g.RED, g.BRASS, g.PALE, g.STEEL, BONE, HOLE); g.pieces[:] = [p for p in g.pieces if p[1] not in gone]
        if STAGE == 2: g.pieces[:] = [p for p in g.pieces if not (p[0] == "LeftForearm" and p[1] == IRON)]
        sculpt(skin); coat()
        if STAGE > 1: wounds()
        data = g.finish(); msg = OPT + " " + f.count(data); f.export(data, opt["--out"]) if "--out" in opt else f.render(data, opt["--render"], tint, dict(quarter=(-4, 10.2, 1.8), side=(11, 1.0, 1)) if STAGE == 1 else dict(quarter=(-4, 10.2, 1.8)), 2.9, 38)
    except Exception: msg = traceback.format_exc()
    open(opt["--log"], "w").write(msg); print(msg)


if __name__ == "__main__": main()
