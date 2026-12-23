"""
The skeleton mage, built in Blender with blender_goblin.py's tools and style.

    blender -b --python tools/blender_skeleton.py -- [--render DIR] [--out DIR]

Same axes: (x = its right, y = forward, z = up). It hovers, so the ground is
z = 0 and nothing touches it. Orb, EyeGlow and Rune are painted by the game.
Bolt is the haunted skull it throws, modelled round its own joint.
"""
import bpy, bmesh, math, sys, os, traceback
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blender_goblin as g
from blender_goblin import V, R, rgb, hull, box, bar, disc, stack, frame, poly, on, Matrix

ROBE, ROBE_L, ROBE_D = rgb(58, 62, 116), rgb(92, 98, 164), rgb(34, 36, 68)
BONE, BONE_L, BONE_D, HOLE = rgb(214, 202, 172), rgb(242, 234, 212), rgb(158, 142, 118), rgb(30, 22, 38)
GOLD, GOLD_D, WOOD, WOOD_L, PAGE, PATCH = rgb(226, 170, 74), rgb(150, 100, 48), rgb(92, 60, 48), rgb(136, 92, 62), rgb(236, 224, 190), rgb(150, 56, 84)
g.J = {
    "Hips": ("Root", "Hips", (0, 0, 1.95)), "Waist": ("Hips", "Chest", (0, 0, 2.2)), "Head": ("Chest", "Skull", (0, 0, 3.5)),
    "Jaw": ("Skull", "Jaw", (0, .12, 4.0)), "Hat": ("Skull", "Hat", (0, -.1, 4.9)), "HatTip": ("Hat", "HatTip", (.12, -.3, 6.05)), "EyeGlow": ("Skull", "EyeGlow", (0, .98, 4.36)),
    "ShoulderR": ("Chest", "RightUpperArm", (.92, 0, 3.16)), "ElbowR": ("RightUpperArm", "RightLowerArm", (1.42, -.24, 2.56)), "WristR": ("RightLowerArm", "RightHand", (1.68, .4, 2.36)),
    "Grip": ("RightHand", "Staff", (1.72, .72, 2.34)), "Orb": ("Staff", "Orb", (1.72, .72, 5.1)),
    "ShoulderL": ("Chest", "LeftUpperArm", (-.92, 0, 3.16)), "ElbowL": ("LeftUpperArm", "LeftLowerArm", (-1.42, -.2, 2.56)), "WristL": ("LeftLowerArm", "LeftHand", (-1.5, .46, 2.5)),
    "SkirtF": ("Hips", "SkirtF", (0, .46, 2.0)), "SkirtB": ("Hips", "SkirtB", (0, -.46, 2.0)), "SkirtR": ("Hips", "SkirtR", (.6, 0, 2.0)), "SkirtL": ("Hips", "SkirtL", (-.6, 0, 2.0)),
    "LegR": ("Hips", "LegR", (.34, .04, 1.8)), "LegL": ("Hips", "LegL", (-.34, .04, 1.8)),
    "Book": ("Root", "Book", (-1.62, 1.1, 3.3)), "Rune": ("Root", "Rune", (.5, 2.1, 3.1)), "Bolt": ("Root", "Bolt", (0, 6, 3)),
}
g.GLOWS = {"Orb", "EyeGlow", "Rune"}; g.PLAIN = {"Orb", "EyeGlow", "Rune", "Staff", "Book", "Bolt", "Hat", "Skull"}; g.CENTRE = 3.45; g.LENS = 48
at = lambda k: V(g.J[k][2])


def tube(a, b, ra, rb, col, n=8, bev=.03, sq=1.0, top=None, off=.5):
    """Tapered n-sided post from a to b. sq flattens it front to back."""
    a, b = V(a), V(b); m = (b - a).to_track_quat("Z", "Y").to_matrix(); L = (b - a).length
    hull([a + m @ V((math.cos(math.tau * (i + off) / n) * r, math.sin(math.tau * (i + off) / n) * r * sq, z)) for z, r in ((0, ra), (L, rb)) for i in range(n)], col, bev, None, top)


def skull():
    on("Skull")
    stack([(4.98, .78, .62, -.72, .3), (4.7, 1.02, .9, -.95, .36), (4.3, 1.06, .96, -.96, .38), (4.02, .86, .9, -.7, .3)], BONE, .05, top=BONE_L)
    stack([(4.12, .7, .98, .2, .16), (3.86, .56, .98, .2, .14)], BONE, .04, top=BONE_L)                                                        # snout
    stack([(3.98, .5, .3, -.5, .15), (3.4, .26, .16, -.26, .08)], BONE_D, .04)                                                                    # neck
    for s in (-1, 1):
        m = Matrix.Translation((s * .47, .93, 4.38)) @ R(3, 0, s * -9)                                                                         # socket, slanted
        hull([(s * x, y, z) for x, z in ((-.29, -.18), (-.2, -.27), (.24, -.27), (.35, -.1), (.35, .2), (.18, .28), (-.29, .06)) for y in (-.14, .055)], HOLE, .015, m)
        hull([(s * x, y, z) for x, y, z in ((.1, .84, 4.52), (.1, 1.12, 4.55), (.12, .82, 4.66), (.12, 1.1, 4.72), (.98, .74, 4.78), (.92, .98, 4.8), (.96, .7, 4.94), (.9, .92, 4.95))], BONE_L, .035)  # brow
        hull([(s * x, y, z) for x, y, z in ((.34, .82, 4.1), (.36, 1.08, 4.08), (.96, .6, 4.1), (.92, .9, 4.12), (.4, .84, 3.94), (.42, 1.02, 3.96), (.88, .6, 3.92), (.84, .8, 3.94))], BONE, .035, top=BONE_L)  # cheek
        hull([(s * x, y, z) for x, z in ((.03, 4.08), (.13, 4.06), (.05, 4.27)) for y in (.9, 1.045)], HOLE, .008)
    for i in range(5): box(((i - 2) * .2, .93, 3.8), (.17, .17, .2 if i % 2 else .26), BONE_L, .025)
    hull([(x, y, z) for x, z in ((.5, 4.9), (.62, 4.92), (.72, 4.62), (.66, 4.6)) for y in (.84, .93)], HOLE, .005)                                  # crack
    on("EyeGlow")
    for s in (-1, 1):
        m = Matrix.Translation((s * .49, 1.0, 4.36)) @ R(3, 0, s * -9)
        hull([(s * x, y, z) for x, z in ((-.17, -.1), (-.02, -.17), (.15, -.12), (.2, .06), (.06, .11), (-.14, .02)) for y in (-.05, .045)], (1, 1, 1), 0, m)
    on("Jaw")
    hull([(s * x, y, z) for s in (-1, 1) for x, y, z in ((.5, .3, 3.86), (.6, .3, 3.66), (.5, .92, 3.62), (.42, .96, 3.46), (.4, .4, 3.4), (.3, .98, 3.4), (.5, .9, 3.64))], BONE, .04, top=BONE_L)
    for s in (-1, 1): bar((s * .62, .12, 4.02), (s * .56, .42, 3.6), .13, .3, BONE_D, .03, (0, 1, 0))
    for i in range(4): box(((i - 1.5) * .2, .86, 3.7), (.16, .15, .18), BONE_L, .025)


def hat():
    on("Hat"); m = Matrix.Translation((0, -.08, 4.95)) @ R(5, -5, 0); n = 10
    w = lambda i: 1 + (.09, -.05, .06, -.03, .1, -.06, .03, .08, -.05, 0)[i % n]
    dip = lambda i: (-.12, .04, .1, .02, -.1, -.14, .02, .08, .04, -.12)[i % n]
    for i in range(n):                                                                                                                             # floppy brim, in wedges
        a0, a1 = math.tau * i / n, math.tau * (i + 1) / n
        p = lambda a, k, r, z: (math.cos(a) * r * w(k) * 1.05, math.sin(a) * r * w(k), z + dip(k) * (r - .8))
        hull([p(a0, i, .78, 0), p(a1, i + 1, .78, 0), p(a0, i, 1.62, -.04), p(a1, i + 1, 1.62, -.04), p(a0, i, .78, .13), p(a1, i + 1, .78, .13), p(a0, i, 1.6, .06), p(a1, i + 1, 1.6, .06)], ROBE, .02, m, ROBE_L)
        hull([p(a0, i, 1.56, -.06), p(a1, i + 1, 1.56, -.06), p(a0, i, 1.7, -.05), p(a1, i + 1, 1.7, -.05), p(a0, i, 1.56, .1), p(a1, i + 1, 1.56, .1), p(a0, i, 1.7, .07), p(a1, i + 1, 1.7, .07)], GOLD, .015, m)
    tube((0, -.09, 4.98), (.04, -.14, 5.5), 1.0, .86, ROBE, 8, .05, 1, ROBE_L); tube((0, -.1, 5.06), (.03, -.13, 5.32), 1.05, .98, PATCH, 8, .035)
    tube((.03, -.13, 5.44), (.12, -.3, 6.1), .84, .56, ROBE, 8, .05, 1, ROBE_L)
    frame((0, .92, 5.2), .52, .44, .1, .14, GOLD, (-6, 0, 0)); box((0, .9, 5.2), (.18, .16, .18), GOLD, .03, (0, 45, 0))
    box((-.5, .5, 5.72), (.34, .1, .34), PATCH, .02, (-18, -14, 38)); 
    for x, z in ((-.62, 5.84), (-.42, 5.6)): box((x, .62 + (5.72 - z) * .3, z), (.05, .05, .16), GOLD, .008, (-18, 40, 38))
    on("HatTip")
    tube((.12, -.28, 5.98), (.3, -.62, 6.56), .56, .36, ROBE, 8, .05, 1, ROBE_L); tube((.29, -.6, 6.5), (.3, -1.1, 6.82), .36, .2, ROBE, 8, .04, 1, ROBE_L); tube((.3, -1.04, 6.8), (.26, -1.52, 6.66), .2, .07, ROBE, 8, .02, 1, ROBE_L)
    tube((.2, -.44, 6.22), (.24, -.52, 6.36), .53, .49, GOLD, 8, .02)
    hull([(.26 + a * .17, -1.58 + b * .17, 6.52 + c * .2) for a, b, c in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))], GOLD, .025)


def body():
    on("Chest")
    stack([(2.5, .5, .3, -.5, .14), (3.24, .7, .34, -.54, .18)], HOLE, .02)                                                                           # hollow inside
    for z in (2.16, 2.34, 2.52): box((0, .1, z), (.32, .4, .15), BONE, .035, (0, 0, 0), BONE_L)                                                     # spine
    box((0, .54, 2.98), (.2, .16, .62), BONE, .04, (-4, 0, 0), BONE_L)
    for i, (z, w) in enumerate(((3.14, .66), (2.9, .7), (2.66, .6))):
        for s in (-1, 1): bar((s * .06, .56, z - .02), (s * w * .74, .5, z + .05), .15, .13, BONE, .03, (0, 1, 0)); bar((s * w * .7, .51, z + .05), (s * w, .1, z + .1), .15, .13, BONE_D, .03, (s, 0, 0))
    for s in (-1, 1):                                                                                                                               # open robe
        hull([(s * x, y, z) for x, y, z in ((.5, .56, 3.3), (.92, .42, 3.34), (.96, -.5, 3.3), (.42, .66, 2.12), (.86, .5, 2.1), (.84, -.5, 2.1), (.62, .44, 3.3), (.6, .5, 2.12), (.66, -.5, 3.3))], ROBE, .045, None, ROBE_L)
        hull([(s * x, y, z) for x, y, z in ((.4, .56, 3.36), (.56, .56, 3.36), (.4, .68, 3.32), (.58, .66, 3.32), (.34, .62, 2.12), (.48, .62, 2.12), (.34, .74, 2.14), (.5, .72, 2.14))], GOLD, .025)
        hull([(s * x, y, z) for x, y, z in ((.3, .1, 3.4), (.98, .0, 3.44), (.36, .62, 3.36), (.9, .5, 3.3), (.98, -.5, 3.38), (.4, -.62, 3.4), (.3, 0, 3.56), (.74, 0, 3.58), (.7, -.4, 3.56))], ROBE_D, .05, None, ROBE)   # mantle
        hull([(s * x, y, z) for x, y, z in ((.42, -.28, 3.4), (.5, -.18, 3.4), (1.0, -.72, 4.02), (1.06, -.6, 4.0), (.3, -.62, 3.4), (.3, -.78, 3.42), (.6, -1.02, 4.22), (.64, -.9, 4.24))], ROBE, .025, None, ROBE_L)  # collar
    hull([(x, y, z) for x, z in ((-.88, 3.34), (.88, 3.34), (-.82, 2.1), (.82, 2.1)) for y in (-.4, -.62)], ROBE, .04, None, ROBE_L)
    hull([(.0 + a * .2, .7 + b * .1, 3.34 + c * .24) for a, b, c in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))], PATCH, .02); bar((-.42, .6, 3.4), (.42, .6, 3.4), .1, .1, GOLD, .02)
    for i in range(7):                                                                                                                              # moon on the back
        a, b = math.radians(50 + i * 37), math.radians(87 + i * 37); q = lambda t, r: ((math.cos(t) * r) + .05, math.sin(t) * r + 2.74); th = lambda k: .17 * math.sin(math.pi * k / 7) + .015
        hull([(x, y, z) for x, z in (q(a, .38), q(a, .38 - th(i)), q(b, .38), q(b, .38 - th(i + 1))) for y in (-.6, -.67)], GOLD, 0)
    box((.18, -.635, 2.8), (.16, .07, .16), GOLD, .01, (0, 45, 0))
    for s in (-1, 1): hull([(s * x, y, z) for x, z in ((.78, 3.3), (.9, 3.3), (.72, 2.12), (.84, 2.12)) for y in (-.56, -.66)], GOLD, .02)
    on("Hips")
    stack([(1.7, .56, .4, -.42, .18), (2.0, .7, .52, -.52, .2)], ROBE_D, .04)
    stack([(1.92, .8, .62, -.6, .24), (2.2, .82, .64, -.62, .24)], g.LEATHER_D, .035); frame((0, .68, 2.06), .5, .4, .1, .14, GOLD); box((0, .66, 2.06), (.26, .1, .18), BONE_L, .03)
    box((.62, .6, 1.84), (.26, .24, .34), rgb(214, 70, 190), .06, (0, 0, -30)); box((.62, .6, 2.05), (.16, .15, .12), WOOD_L, .02, (0, 0, -30))                       # potion
    tube((-.92, .5, 1.8), (-.46, .78, 1.74), .13, .13, PAGE, 6, .02); tube((-.76, .6, 1.79), (-.62, .68, 1.77), .155, .155, PATCH, 6, .015)                     # scroll


def skirts():
    def panel(name, yaw, r, w0, w1, teeth, L=1.12):
        p = at(name); on(name, Matrix.Translation((0, 0, 2.0)) @ R(0, 0, yaw)); f = lambda x, d, k=0: (x, r + d * .42 + .05 * k, -d)
        hull([f(s * w, d, k) for s in (-1, 1) for w, d in ((w0 / 2, -.04), ((w0 + w1) / 4, L * .5), (w1 / 2, L)) for k in (-1, 1)], ROBE, .025, None, ROBE_L)
        n = len(teeth); s = w1 / n
        for i, t in enumerate(teeth):
            x = -w1 / 2 + s * (i + .5); hull([f(x + a * s * .5, L - .06, k) for a in (-1, 1) for k in (-.95, .95)] + [f(x + a * s * .34, L + t * .55, k) for a in (-1, 1) for k in (-.9, .9)] + [f(x + s * .12, L + t, k * .5) for k in (-1, 1)], ROBE, .012, None, ROBE_D)
        hull([f(q * (w1 * .5 - .0), d, k) for q in (-1, 1) for d in (L - .2, L - .08) for k in (-1.7, 1.7)], GOLD, .015)
    panel("SkirtF", 0, .5, .62, .74, (.2, .38, .16)); panel("SkirtB", 180, .5, 1.1, 1.75, (.3, .16, .42, .2, .34), 1.2)
    panel("SkirtR", -84, .62, .95, 1.4, (.34, .14, .3, .2)); panel("SkirtL", 84, .62, .95, 1.4, (.18, .36, .12, .32))
    on("SkirtF"); m = Matrix.Translation((0, .84, 1.42)) @ R(-22, 0, 0)
    for a in (0, 60, 120): hull([(x, y, z) for x in (-.03, .03) for y in (-.05, .06) for z in (-.17, .17)], GOLD, .008, m @ R(0, a, 0))


def legs():
    for s, k in ((1, "LegR"), (-1, "LegL")):
        on(k); h = at(k); kn, an = h + V((s * .06, .2, -.62)), h + V((s * .08, -.08, -1.2))
        bar(h, kn, .2, .2, BONE, .04, (0, 1, 0)); box(kn, (.32, .32, .26), BONE_L, .06); bar(kn, an, .17, .17, BONE, .035, (0, 1, 0), .15, .15); box(an, (.26, .26, .18), BONE_L, .05)
        m = Matrix.Translation(an + V((0, .02, -.05))) @ R(-34, 0, -s * 8)
        for i in (-1, 0, 1): hull([(i * .1 + a * .055 + i * y * .12, y, z) for a in (-1, 1) for y, z in ((-.12, .02), (-.12, -.12), (.48, -.1), (.42, .03))], BONE, .02, m, BONE_L)


def hand(name, m, side, curl):
    on(name, m)
    hull([(x, y, z) for x, y, z in ((-.2, -.24, -.12), (.2, -.24, -.12), (-.26, .1, -.12), (.26, .1, -.12), (-.18, -.24, .08), (.18, -.24, .08), (-.24, .1, .08), (.24, .1, .08))], BONE, .04, None, BONE_L)
    for i in range(4):
        x = (i - 1.5) * .15; a = V((x, .08, -.02)); q = a
        for L, ang in curl:
            e = q + V((x * .12, math.cos(math.radians(ang)) * L, math.sin(math.radians(ang)) * L)); bar(q, e, .11, .12, BONE_L if q == a else BONE, .025, (0, 0, 1), .1, .1); q = e
    a = V((side * -.22, -.08, 0)); e = a + V((side * -.16, .2, .14)); bar(a, e, .13, .13, BONE, .03, (0, 0, 1)); bar(e, e + V((side * .06, .2, .1)), .11, .11, BONE_L, .025, (0, 0, 1))


def arms():
    for s, k, side in ((1, "R", "Right"), (-1, "L", "Left")):
        sh, el, wr = at("Shoulder" + k), at("Elbow" + k), at("Wrist" + k); d = (el - sh).normalized(); f = (wr - el).normalized()
        on(side + "UpperArm")
        bar(sh - d * .12, el + d * .06, .58, .6, ROBE, .06, (0, 1, 0), .5, .52)
        m = Matrix.Translation(sh + V((s * .12, 0, .16))) @ R(0, s * 32, 0)
        hull([(x, y, z) for x, y, z in ((-.42, -.4, .1), (-.42, .4, .1), (.42, -.44, .1), (.42, .44, .1), (-.26, -.3, .3), (-.26, .3, .3), (.24, -.32, .26), (.24, .32, .26), (.46, -.46, -.1), (.46, .46, -.1), (-.4, -.42, -.1), (-.4, .42, -.1))], ROBE, .045, m, ROBE_L)
        hull([(x, y, z) for x in (-.4, .5) for y in (-.49, .49) for z in (-.17, -.04)], GOLD, .025, m)
        on(side + "LowerArm")
        bar(el, wr, .17, .17, BONE, .035, (0, 0, 1)); box(wr - f * .02, (.24, .24, .22), BONE_L, .05)
        u = (V((0, 0, 1)) - f * f.z).normalized(); w = f.cross(u); L = (wr - el).length
        ring = lambda t, r, dr: [el + f * L * t + w * a * r + u * b for a, b in ((-1, r * .55), (-.6, r * .9), (.6, r * .9), (1, r * .55), (1, -r * .6), (.5, -r - dr), (-.5, -r - dr), (-1, -r * .6))]
        hull(ring(-.12, .29, 0) + ring(.5, .36, .12) + ring(.76, .44, .3), ROBE, .04, None, ROBE_L)
        hull(ring(.7, .47, .32) + ring(.82, .5, .36), GOLD, .025); hull(ring(.8, .4, .28) + ring(.835, .4, .28), HOLE, .0)
    G = at("Grip")
    on("RightHand", Matrix.Translation(G))                                                                                                           # fist round the staff
    hull([(x, y, z) for x in (-.2, .2) for y, z in ((-.34, -.24), (-.34, .22), (-.1, .26), (-.1, -.26))], BONE, .05, None, BONE_L)
    for i in range(4):
        z = .2 - i * .135; bar((.17, -.16, z), (.2, .16, z), .12, .12, BONE_L, .03, (0, 0, 1)); bar((.2, .14, z), (-.16, .19, z - .01), .11, .12, BONE, .03, (0, 0, 1))
    bar((-.18, -.2, .1), (-.2, .14, .24), .13, .13, BONE_L, .03, (0, 0, 1))
    hand("LeftHand", Matrix.Translation(at("WristL") + V((-.0, .24, .02))) @ R(16, 0, 4), -1, ((.2, 22), (.17, 62), (.13, 95)))


def staff():
    G = at("Grip"); on("Staff", Matrix.Translation(G))
    P = [(.03, .02, -2.0), (-.04, 0, -1.25), (.04, .02, -.5), (0, 0, .35), (.06, -.03, 1.1), (-.03, .0, 1.75), (0, 0, 2.2)]; W = [.09, .13, .125, .12, .14, .13, .17]
    for i in range(len(P) - 1): tube(P[i], V(P[i + 1]) + (V(P[i + 1]) - V(P[i])).normalized() * .05, W[i], W[i + 1], WOOD, 6, .02, 1, WOOD_L)
    tube((.03, .02, -2.08), (.02, .02, -1.82), .07, .16, GOLD, 6, .02)
    for z in (-.36, .32, .44): tube((0, 0, z), (0, 0, z + .09), .165, .165, PATCH if z > 0 else GOLD, 6, .015)
    box((.15, .06, 1.32), (.14, .12, .3), WOOD, .03, (0, 40, 0), WOOD_L); tube((0, 0, 2.1), (0, 0, 2.32), .2, .28, GOLD, 6, .03)
    for i in range(3):                                                                                                                              # claws round the orb
        a = math.tau * (i / 3 + .083); r = lambda q, z: V((math.cos(a) * q, math.sin(a) * q, z)); t = V((-math.sin(a), math.cos(a), 0)); c = [r(.18, 2.24), r(.52, 2.5), r(.58, 2.86), r(.4, 3.2), r(.16, 3.42)]; w = [.2, .19, .17, .13, .03]
        for k in range(4): bar(c[k], c[k + 1], w[k], w[k] * .9, WOOD if k else WOOD_L, .02, t, w[k + 1], w[k + 1] * .9)
    bar((.1, .1, 2.1), (.26, .22, 1.72), .05, .03, PATCH, .008); hull([(.28 + a * .09, .24 + b * .06, 1.62 + c * .14) for a, b, c in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))], GOLD, .01)
    on("Orb"); c = at("Orb")
    hull([c + V((math.cos(math.tau * (i + o) / 7) * r, math.sin(math.tau * (i + o) / 7) * r, z)) for z, r, o in ((-.38, .1, 0), (-.24, .3, .5), (.02, .38, 0), (.24, .29, .5), (.38, .08, 0)) for i in range(7)], (1, 1, 1), 0)


def book():
    m = Matrix.Translation(at("Book")) @ R(-38, 0, 24)
    for s in (-1, 1):
        n = m @ R(0, s * -16, 0); on("Book", n)
        box((s * .42, 0, -.03), (.84, 1.06, .09), PATCH, .02); box((s * .39, 0, .07), (.72, .94, .13), PAGE, .02); box((s * .8, .48, -.0), (.16, .16, .13), GOLD, .02); box((s * .8, -.48, 0), (.16, .16, .13), GOLD, .02)
        for i in range(4): box((s * .4 + (.05 if i == 3 else 0), .3 - i * .19, .14), (.5 - .12 * (i == 3), .055, .02), rgb(120, 70, 130), 0)
    on("Book", m); box((0, 0, -.06), (.14, 1.08, .12), GOLD_D, .02); bar((.05, -.5, .1), (.1, -.84, .02), .09, .02, PATCH, .004, (0, 0, 1))


def rune():
    on("Rune", Matrix.Translation(at("Rune"))); n = 24; t = []; P = lambda a, r: (math.cos(a) * r, 0, math.sin(a) * r)
    def ring(r0, r1, n=n):
        for i in range(n): a, b = math.tau * i / n, math.tau * (i + 1) / n; t.append([P(a, r0), P(a, r1), P(b, r1), P(b, r0)])
    ring(1.3, 1.4); ring(1.02, 1.07); ring(.3, .36, 12)
    for tri in (0, .5):                                                                                                                             # six-pointed star
        for i in range(3):
            a, b = math.tau * (i + tri) / 3 + math.pi / 2, math.tau * (i + 1 + tri) / 3 + math.pi / 2; t.append([P(a, 1.02), P(b, 1.02), P(b, .93), P(a, .93)])
    for i in range(12): a = math.tau * i / 12; t.append([P(a - .05, 1.11), P(a - .05, 1.26), P(a + (.05 if i % 2 else .1), 1.26), P(a + .02, 1.11)])
    poly(t + [q[::-1] for q in t], (1, 1, 1))


def bolt():
    c = at("Bolt"); on("Bolt", Matrix.Translation(c)); A, B, D = rgb(255, 206, 255), rgb(236, 120, 255), rgb(60, 12, 92)
    stack([(.42, .3, .26, -.34, .12), (.18, .46, .42, -.46, .17), (-.1, .44, .44, -.4, .17), (-.24, .32, .44, -.2, .12)], A, .03, None, (1, .95, 1)); stack([(-.36, .26, .42, -.05, .08), (-.52, .2, .36, .02, .07)], A, .025, Matrix.Translation((0, .0, .04)) @ R(-14, 0, 0))
    for s in (-1, 1): bar((s * .3, .02, -.1), (s * .235, .14, -.46), .11, .24, A, .02, (0, 1, 0))                                                   # hinges the jaw on
    for s in (-1, 1): hull([(s * x, y, z) for x, z in ((.06, -.05), (.32, -.09), (.35, .12), (.08, .04)) for y in (.3, .465)], D, .01)
    hull([(x, y, z) for x, z in ((-.05, -.16), (.05, -.16), (0, -.07)) for y in (.3, .465)], D, 0)
    for i in range(4): box(((i - 1.5) * .12, .4, -.27), (.09, .09, .11), (1, 1, 1), .012)
    for x, z, L, r in ((0, .3, 1.25, .2), (.26, .1, .95, .17), (-.26, .12, 1.05, .17), (.12, -.14, .8, .14), (-.14, -.1, .75, .14)):                          # flames streaming back
        hull([(x + a * r, -.28 + b, z + k * r) for a, b, k in ((1, 0, 0), (-1, 0, 0), (0, 0, 1), (0, 0, -1), (0, .15, 0))] + [(x * 1.5, -.28 - L, z * 1.3 + .1)], B, .012, None, A)


def main():
    a = sys.argv[sys.argv.index("--") + 1:]; bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.preferences.addon_enable(module="cycles"); opt = dict(zip(a[::2], a[1::2])); data = {}
    try:
        for group in ((skull, hat, body, skirts, legs, arms, staff), (book,), (rune,), (bolt,)):                                                       # things that move freely are shaded apart
            g.pieces.clear()
            for f in group: f()
            data.update(g.finish())
        msg = "tris %d %s" % (sum(map(len, data.values())), {k: len(v) for k, v in data.items()})
        if "--out" in opt: g.export(data, opt["--out"])
        if "--render" in opt: g.render({k: v for k, v in data.items() if k not in ("Rune", "Bolt")}, opt["--render"], tint)
    except Exception: msg = traceback.format_exc()
    if "--log" in opt: open(opt["--log"], "w").write(msg)
    print(msg)


def tint():
    for k in ("Orb", "EyeGlow"): b = bpy.data.materials[k].node_tree.nodes["Principled BSDF"]; b.inputs["Emission Color"].default_value = (.75, .08, 1, 1); b.inputs["Emission Strength"].default_value = 3


if __name__ == "__main__": main()
