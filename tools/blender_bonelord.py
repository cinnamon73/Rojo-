"""
The giant flying skull and its two hands, the skeletons' boss. Built with blender_goblin.py's tools.

    OPT=1 blender -b --python tools/blender_bonelord.py -- --render DIR --log FILE

OPT: 1, 2, 3 are its stages, s is stage 1 shooting. Same axes as every body. It never
lands, and its hands are not joined to it. Glow, Flame and FlameIn are painted by the game.
"""
import bpy, math, os, sys, traceback, random, inspect
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blender_fine as f, blender_goblin as g
from blender_fine import sweep, lathe, ring, smooth
from blender_goblin import V, R, rgb, hull, box, bar, stack, on, Matrix
OPT = os.environ.get("OPT", "1"); STAGE = int(OPT) if OPT.isdigit() else 1
VIEWS = dict(quarter=(-4.4, 10, .6), back=(-5.5, -9.4, 2.6)) if OPT == "1" else dict(quarter=(-4.4, 10, .6))
T, S, I = Matrix.Translation, lambda k: Matrix.Scale(k, 4), Matrix.Identity(4)
BONE, BONE_L, BONE_D, HOLE = rgb(216, 200, 164), rgb(246, 236, 210), rgb(150, 126, 100), rgb(30, 18, 26)
TOOTH = rgb(236, 222, 186)
HORN, HORN_L, SEAM = rgb(122, 94, 74), rgb(190, 160, 124), rgb(132, 108, 84)
GOLD, GOLD_L, GEM, WAX, WAX_L = rgb(218, 160, 62), rgb(255, 216, 118), rgb(190, 34, 48), rgb(200, 62, 58), rgb(240, 120, 100)
RAG, RAG_L, RAG_D, IRON, IRON_L = rgb(92, 34, 58), rgb(142, 58, 84), rgb(54, 20, 38), rgb(76, 80, 98), rgb(144, 152, 176)
g.GLOWS = {"Glow", "Flame", "FlameIn"}; g.PLAIN = {"Glow", "Flame", "FlameIn"}; g.EDGE = {}
OCT = ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)); LUMP = OCT + ((.62, .62, .5), (-.62, .62, .5), (.62, -.62, .5), (-.62, -.62, .5), (.62, .62, -.5), (-.62, .62, -.5), (.62, -.62, -.5), (-.62, -.62, -.5))
f.HARD |= {GOLD, GEM, IRON}
rnd = random.Random(11)


def gem(c, r, col, bev=.0, m=None, top=None, pts=LUMP): r = r if hasattr(r, "__len__") else (r, r, r); hull([(c[0] + a * r[0], c[1] + b * r[1], c[2] + d * r[2]) for a, b, d in pts], col, bev, m, top)
def egg(c, r, col, bev, top, n=10): hull([(c[0] + math.cos(math.tau * (i + o) / n) * q * r[0], c[1] + math.sin(math.tau * (i + o) / n) * q * r[1], c[2] + z * r[2]) for z, q, o in ((-.8, .6, 0), (-.35, .94, .5), (.15, 1, 0), (.6, .8, .5), (.92, .42, 0)) for i in range(n)], col, bev, None, top)


def curve(pts, w0, w1, col=BONE, top=None, up=(0, 1, 0), flat=1, bev=.03):
    P = smooth(pts, 3); n = len(P) - 1; sweep([P[0] - (P[1] - P[0]).normalized() * w0 * .22] + P + [P[-1] + (P[-1] - P[-2]).normalized() * w1 * .22], [w0 * .3] + [(w0 + (w1 - w0) * i / n) * .56 for i in range(n + 1)] + [w1 * .3], col, 12, top, up, flat)


BONEY = [(-.06, 0), (-.045, .3), (.0, .52), (.08, .62), (.17, .56), (.28, .42), (.42, .34), (.56, .34), (.7, .42), (.82, .56), (.92, .62), (1.0, .52), (1.045, .3), (1.06, 0)]
def bone(a, b, w, col=BONE, top=BONE_L, n=12): lathe(a, b, [(q, r * w) for q, r in BONEY], col, n, top)


def aim(p, d): return T(p) @ V(d).normalized().to_track_quat("Z", "Y").to_matrix().to_4x4()


def tongue(M, k, h, lean=(0, 0), deep=True):
    """One curling tongue of fire, with a paler one inside showing at the front."""
    r = rnd.uniform(-1, 1)
    for name, q, l, o in (("Flame", 1, 1, 0), ("FlameIn", .6, .62, .46)):
        if name == "FlameIn" and not deep: return
        on(name, M); n = 9; Z = [i / (n - 1) for i in range(n)]
        sweep([(lean[0] * z * h + math.sin(z * 4.2 + r) * k * .34 * z, o * k + lean[1] * z * h + math.cos(z * 3.6 + r * 2) * k * .2 * z, z * h * l) for z in Z], [k * q * f.along([(0, .5), (.12, .88), (.26, 1), (.45, .8), (.7, .42), (1, 0)], z) for z in Z], (1, 1, 1), 9)


def inner(M, k, h): on("FlameIn", M); sweep([(math.sin(z * 4) * k * .3 * z, 0, z * h) for z in [i / 8 for i in range(9)]], [k * f.along([(0, .5), (.26, 1), (.5, .72), (1, 0)], i / 8) for i in range(9)], (1, 1, 1), 9)


def skull(M, jaw=18):
    on("Skull", M)
    egg((0, -.12, .34), (1.04, 1.12, .98), BONE, .05, BONE_L)
    stack([(.42, .84, .98, .1, .3), (-.06, .86, .98, .0, .3)], BONE, .05, top=BONE_L)                                          # face
    hull([(s * x, y, z) for s in (-1, 1) for x, y, z in ((.5, .98, 0), (.62, .4, 0), (.5, 1.1, -.4), (.4, 1.12, -.56), (.56, .3, -.5))], BONE, .05, None, BONE_L)
    gem((0, -.95, -.2), (.6, .36, .34), BONE_D, .06, None, BONE)
    for s in (-1, 1):
        on("Cut", M)                                                                                                          # socket, carved in
        hull([(s * x, y, z) for x, z in ((-.24, -.04), (-.18, -.26), (.05, -.36), (.27, -.29), (.33, -.06), (.3, .19), (.12, .26), (-.2, .09)) for y in (-.42, .5)], HOLE, .05, T((s * .43, 1.0, .12)) @ R(4, 0, s * -13))
        hull([(s * x, y, z) for x, z in ((.035, -.1), (.17, -.22), (.14, -.31), (.05, -.27), (.045, .08)) for y in (.8, 1.3)], HOLE, .02)
        gem((s * 1.16, .12, .16), (.2, .34, .26), HOLE); on("Skull", M)
        hull([(s * x, y, z) for x, y, z in ((.03, .86, .14), (.05, 1.28, .06), (.08, .84, .42), (.08, 1.18, .38), (.94, .62, .48), (.88, 1.06, .46), (1.0, .5, .84), (.88, .8, .84), (.5, 1.27, .24), (.48, 1.02, .62), (1.1, .3, .74))], BONE, .06, None, BONE_L)   # brow
        curve([(s * .46, 1.0, -.3), (s * .86, .8, -.28), (s * 1.06, .36, -.14), (s * 1.0, -.2, .02)], .38, .22, BONE, BONE_L, (0, 0, 1), .8, .045)                     # cheekbone, standing clear
        curve([(s * .16, .98, -.02), (s * .13, 1.12, .16), (s * .1, 1.04, .4)], .2, .22, BONE, BONE_L)                         # bridge of the nose
        for x in (.12, .34, .53): curve([(s * x, 1.06 - x * x * .5, -.26), (s * x, 1.1 - x * x * .6, -.4), (s * x, 1.08 - x * x * .6, -.56)], .15, .17)   # roots of its teeth
    for a, b, c in ((-.62, .5, .2), (.55, -.3, .16), (.2, .9, .12)): pass
    n = 8                                                                                                                      # teeth round an arc, one gold, one lost
    for i in range(n):
        a = (i - 3.5) * .27; c, d = math.sin(a), math.cos(a); L = (.3, .4, .27, .3, .28, .3, .42, .26)[i]
        if i == 5: continue
        sweep([V((c * .56, .56 + d * .56, -.46)) + V((math.sin(i * 5) * .03 * q, .02 * q, -L * q)) for q in (0, .25, .55, .85, 1.0, 1.04)], [k * (1.12 if i in (1, 6) else 1) for k in (.07, .085, .092, .078, .045, 0)], GOLD if i == 2 else TOOTH, 10, None if i == 2 else BONE_L, (c, d, 0), .8)
    f.fuse("Skull", lambda p: p[1] in (BONE, BONE_L, BONE_D), .036, 5, 11000, HOLE)
    on("Glow", M)                                                                                                              # eyes: burning coals, narrow and slanted
    for s in (-1, 1): hull([(s * x, y, z) for x, z in ((-.14, -.05), (-.06, -.2), (.12, -.23), (.25, -.1), (.24, .06), (-.0, .05)) for y in (-.26, -.1)], (1, 1, 1), .04, T((s * .43, 1.0, .12)) @ R(4, 0, s * -13))
    on("FlameIn", M)
    for s in (-1, 1): hull([(s * x, y, z) for x, z in ((-.05, -.06), (.02, -.14), (.12, -.13), (.15, -.04), (.08, .02)) for y in (-.14, -.045)], (1, 1, 1), .03, T((s * .43, 1.0, .12)) @ R(4, 0, s * -13))
    if STAGE < 3:
        J = M @ T((0, -.1, -.22)) @ R(-jaw) @ T((0, .1, .22)); on("Jaw", J)
        for s in (-1, 1):
            sweep(smooth([(s * .8, -.16, .06), (s * .83, -.06, -.36), (s * .78, .16, -.76), (s * .62, .6, -.96), (s * .34, .95, -1.03), (s * -.08, 1.06, -1.04)], 3), [.14, .24, .28, .3, .31, .32, .32, .3, .28, .27, .26, .26, .27, .28, .28, .28], BONE, 12, BONE_L, (s, 0, 0), .72)
            gem((s * .82, -.14, .06), (.17, .2, .16), BONE_L, .02)
        hull([(s * x, y, z) for s in (-1, 1) for x, y, z in ((.38, .98, -.82), (.36, .7, -.84), (.42, .96, -1.02), (.22, 1.16, -1.22), (.24, .8, -1.2), (.2, 1.14, -.86))], BONE, .05, None, BONE_L)
        f.fuse("Jaw", lambda p: True, .035, 5, 4200)
        for i in range(6): a = (i - 2.5) * .31; L = (.42, .28, .3, .27, .3, .46)[i]; c, d = math.sin(a), math.cos(a); sweep([V((c * .54, .56 + d * .5, -.92)) + V((math.sin(i * 7) * .03 * q, .02 * q, L * q)) for q in (0, .3, .6, .88, 1.0, 1.04)], [.075, .088, .085, .06, .035, 0], TOOTH, 10, BONE_L, (c, d, 0), .8)
        on("Glow", J); gem((0, .42, -.76), (.42, .44, .15), (1, 1, 1), .02)
    for s in (-1, 1):                                                                                                          # horns sweeping back and up, ridged; one is broken
        P = smooth([(s * .78, -.12, .6), (s * 1.42, -.2, .72), (s * 1.86, -.42, 1.12), (s * 1.96, -.62, 1.78), (s * 1.66, -.62, 2.36)], 12); n = len(P); cut = n if s > 0 else 35; W = [.3 * (1 - i / (n - 1)) ** .75 for i in range(n)]
        on("Horns", M); sweep(P[:cut], [w * (1 + .11 * (1 - (i % 3) / 1.5)) for i, w in enumerate(W[:cut])], HORN, 14, HORN_L, (0, 1, 0))
        if s < 0: e, d = P[cut - 1], (P[cut - 1] - P[cut - 3]).normalized(); hull([e + V((x, y, z)) * W[cut] * .9 for x, y, z in LUMP] + [e + d * .3 + V((.06, .05, 0)), e + d * .16 + V((-.1, -.05, 0))], BONE_D, .01)
        for k in (7, 21): d = (P[k + 1] - P[k - 1]).normalized(); ring(T(P[k]) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4(), W[k] + .03, .06, GOLD, 26, 8, GOLD_L, 1.7)
    on("Skull", M); sweep([(-.72, .62, 1.0), (-.6, .82, .84), (-.68, .88, .74), (-.5, 1.12, .6), (-.58, 1.2, .46), (-.46, 1.27, .34), (-.5, 1.26, .22)], [.0, .03, .034, .036, .034, .028, 0], HOLE, 7, None, (0, 1, .5), .8)
    Q = lambda x, z, y=0: V((x, -.12 + 1.12 * math.sqrt(max(0, 1 - (x / 1.04) ** 2 - ((z - .34) / .98) ** 2)), z))
    for s in (-1, 1):                                                                                                          # seams in the bone, chips and pits
        P = [(s * 1.03 * math.cos(a), .16 + .05 * (-1) ** i, .34 + .97 * math.sin(a)) for i, a in enumerate([.45 + .14 * k for k in range(8)])]; sweep(P, [.012] + [.022] * 6 + [.012], SEAM, 6)
        for x, z, k in ((.62, .74, .05), (.3, .98, .035), (.16, .62, .03)): gem(Q(s * x + .05, z), (k, k * .35, k), SEAM, .004)
        for z, x in ((-.36, .3), (-.42, .56)): sweep([(s * x, 1.09 - x * .1, z + .1), (s * (x + .01), 1.12 - x * .1, z), (s * x, 1.1 - x * .1, z - .1)], [.0, .025, 0], SEAM, 6)


def candles(M):
    for x, y, h, w in ((-.4, .3, .44, .17), (.02, .06, .84, .2), (.42, .22, .58, .17), (-.3, -.42, .62, .17), (.34, -.46, .34, .16)):
        z = .36 + .96 * math.sqrt(max(0, 1 - (x / 1.04) ** 2 - ((y + .12) / 1.12) ** 2)); on("Candles", M); ring = lambda r, z, n=7: [(x + math.cos(math.tau * i / n) * r, y + math.sin(math.tau * i / n) * r, z) for i in range(n)]
        sweep([(x, y, q) for q in (z - .2, z - .1, z, z + .1, z + h * .5, z + h - .05, z + h, z + h - .02, z + h - .05)], [w * k for k in (2.1, 2.0, 1.62, 1.12, 1.0, 1.04, .94, .7, 0)], WAX, 20, WAX_L, (0, 1, 0), 1, 0, None, lambda i, a: 1 + (.16 * math.sin(a * 5 + x * 9) if i < 3 else .03 * math.sin(a * 3)))
        for t, L in ((x * 9 + 1.4, .3), (x * 9 + 3.6, .5), (x * 9 + 2.4, .22), (x * 9 + 5.2, .38)): L = min(L, h * .8); c, d = math.cos(t), math.sin(t); sweep([(x + c * w * q, y + d * w * q, z + h - v * L) for q, v in ((.7, -.08), (1.0, .0), (1.04, .3), (1.05, .7), (1.06, .92), (1.0, 1.1))], [.03, .05, .045, .05, .07, 0], WAX, 8, WAX_L)
        sweep([(x, y, z + h - .06), (x, y, z + h + .04), (x + .02, y, z + h + .13)], [.022, .02, .014], HOLE, 6); tongue(M @ T((x, y, z + h + .05)), .13, .46, (.05, -.16))


JOINTS = {}  # where each finger bends, filled in by hand()


def hand(M, side, k, curl, spread=.3, rig=False):
    part = (lambda n, p=None: (on(n, M @ S(k)), JOINTS.__setitem__(n, tuple(M @ S(k) @ p)) if p else None)) if rig else (lambda n, p=None: None)
    on("RightHand" if side > 0 else "LeftHand", M @ S(k))
    for x, y, r in ((-.17, -.44, .14), (.0, -.46, .15), (.17, -.44, .14), (-.1, -.32, .13), (.11, -.32, .13)): gem((x, y, 0), (r, r * .9, r * .95), BONE_D, .02, None, BONE)   # wrist bones
    for i in range(4):
        part("Palm"); x = (i - 1.5); bone((x * .12, -.32, .02), (x * .24, .26 - abs(x - .2) * .05, .05), .22); q = V((x * .24, .27 - abs(x - .2) * .05, .05)); d = V((x * spread, 1, 0)).normalized(); L = (.36, .42, .4, .32)[i]
        for j, a in enumerate(curl):
            if j < 2: part("F%d%s" % (i + 1, "ab"[j]), q)
            r = math.radians(a + x * 3); l = L * (1, .8, 1.05)[j]; w = d * math.cos(r) - V((0, 0, 1)) * math.sin(r); e = q + w * l
            if j < 2: bone(q, e, .2 - j * .02)
            else: up = w.cross(V((1, 0, 0))); sweep([q - w * .02, q + w * .05, q + w * l * .3, q + w * l * .62 - up * .02 * side * 0, q + w * l * .86, e - V((0, 0, .05))], [.05, .085, .08, .06, .03, 0], HORN, 10, HORN_L)
            q = e
        if i in (1, 3):
            part("F%da" % (i + 1), V((x * .24, .27 - abs(x - .2) * .05, .05)))
            r = math.radians(curl[0]); w = d * math.cos(r) - V((0, 0, 1)) * math.sin(r); e = V((x * .24, .26, .05)) + w * L * .5; m = T(e) @ w.to_track_quat("Z", "Y").to_matrix().to_4x4(); ring(m, .098, .034, GOLD, 22, 8, GOLD_L, 1.7); n = w.cross(V((1, 0, 0))); n = n if n.z > 0 else -n
            m2 = T(e + n * .15) @ n.to_track_quat("Z", "Y").to_matrix().to_4x4(); ring(m2, .065, .02, GOLD, 16, 6, GOLD_L); hull([m2 @ V((math.cos(o) * q2, math.sin(o) * q2, z)) for q2, z in ((.062, 0), (.04, .055)) for o in [math.tau * v / 8 for v in range(8)]], GEM, .006)
    a = V((side * -.24, -.28, -.02)); b = a + V((side * -.3, .32, -.1)); c = b + V((side * -.04, .4, -.22)); part("T1a", a); bone(a, b, .24); part("T1b", b); bone(b, b.lerp(c, .55), .2); w = (c - b).normalized(); q = b.lerp(c, .55); sweep([q - w * .02, q + w * .06, q + w * .16, q + w * .3 - V((0, 0, .03))], [.05, .085, .06, 0], HORN, 10, HORN_L)


def floating(M, side, k, curl, trail=(0, 0), rig=False):
    """A hand with no arm: a broken shackle at the wrist and fire where the arm would be."""
    hand(M, side, k, curl, rig=rig); m = M @ S(k); on("Palm" if rig else "RightHand" if side > 0 else "LeftHand", m)
    for x in (-.1, .1): bone((x, -.46, 0), (x * 1.3, -.95, .02), .24)
    c = T((0, -.66, 0)) @ R(90); ring(c, .3, .055, IRON, 30, 10, IRON_L, 2.1); ring(c @ T((0, 0, .1)), .33, .035, IRON, 30, 8, IRON_L); ring(c @ T((0, 0, -.1)), .33, .035, IRON, 30, 8, IRON_L)
    for i in range(6): a = math.tau * i / 6; gem(c @ V((math.cos(a) * .36, math.sin(a) * .36, 0)), .035, GOLD, .005)
    for i in range(5): a = math.tau * i / 5; tongue(m @ T((math.cos(a) * .13, -.9, math.sin(a) * .11)) @ R(90 + math.sin(a) * 10, 0, 0) @ R(0, math.cos(a) * 12, 0), .14, .75 + .25 * (i % 2), (0, trail[1]))


def shot(c, d, k):
    """A ball of fire on its way."""
    c, d = V(c), V(d).normalized(); m = T(c) @ (-d).to_track_quat("Z", "Y").to_matrix().to_4x4()
    on("FlameIn"); gem(c, .5 * k, (1, 1, 1)); on("Flame")
    for i in range(7): a = math.tau * i / 7; q = m @ T((math.cos(a) * .42 * k, math.sin(a) * .42 * k, -.1 * k)) @ R(0, 0, math.degrees(a)) @ R(0, -10, 0); tongue(q, .26 * k, (1.7 + .5 * (i % 3)) * k, (0, 0), False)
    tongue(m, .4 * k, 2.6 * k, (0, 0), False)


def mane(M, h, k, up, rows):
    """Fire off the top and back of the skull. up is how much it stands rather than streams."""
    for r in range(rows):
        n = 17 - r * 3; q = 1 - r * .24
        for i in range(n):
            a = math.radians(-30 + i * 240 / (n - 1)); x, z = math.cos(a), math.sin(a)
            tongue(M @ aim((x * .86 * q, -.42 - r * .24, .32 + z * .74 * q), (x * (.5 + up * .5), -1.2 + up, z * (.5 + up * .5) + .25 + up * .4)), k, h * (.8 + .5 * ((i * 7 + r * 3) % 5) / 4), (0, 0), False)
            if r == 0 and i % 2 == 0: inner(M @ aim((x * .84, -.12, .34 + z * .8), (x * (.5 + up * .5), -1.0 + up, z * (.5 + up * .5) + .25 + up * .4)), k * .75, h * (.42 + .3 * ((i * 5) % 4) / 3))


def cracks(M):
    """The fire inside showing through."""
    on("FlameIn", M); Q = lambda x, z: V((x, -.12 + 1.12 * math.sqrt(max(0, 1.0 - (x / 1.04) ** 2 - ((z - .34) / .98) ** 2)) + .01, z))
    for L in ([(-.9, .6), (-.7, .74), (-.62, .98), (-.4, 1.06), (-.28, 1.22)], [(-.62, .98), (-.72, 1.1)], [(.86, .8), (.66, .92), (.6, 1.08), (.36, 1.12)], [(.66, .92), (.5, .78)], [(-.1, .74), (.06, .94), (-.04, 1.12), (.1, 1.26)], [(.06, .94), (.22, .88)]):
        P = [Q(*c) for c in L]
        sweep(P, [.012] + [.036] * (len(P) - 2) + [.004], (1, 1, 1), 7, None, (0, 1, .5), .8)


def rest():
    """In pieces for the game: nothing turned, mouth shut. OPT x1 to x3 is the skull, xr and xl its hands."""
    global STAGE
    if OPT in ("xr", "xl"): floating(I, 1 if OPT == "xr" else -1, 1, (6, 12, 14), rig=True); return
    STAGE = int(OPT[1]); skull(I, 0)
    if STAGE == 3:
        mane(I, 1.5, .3, .9, 3); cracks(I)
        for i in range(7): x = (i - 3) * .2; tongue(aim((x, .75 - abs(i - 3) * .12, -.6), (x * .5, -.5, -1)), .15, .5 + .22 * (i % 2))
    elif STAGE == 2: mane(I, 1.0, .25, .35, 2); candles(I); cracks(I)
    else: candles(I); mane(I, .6, .2, 0, 2)


def build():
    if OPT == "s": M = T((0, -.6, 4.9)) @ R(-3, 0, 3) @ S(2.0)
    elif STAGE == 1: M = T((0, .1, 4.7)) @ R(-6, 4, 5) @ S(2.1)
    elif STAGE == 2: M = T((0, .1, 4.6)) @ R(-4, -8, 6) @ S(2.2)
    else: M = T((0, .1, 4.4)) @ R(-4, -10, 6) @ S(2.2)
    skull(M, {"s": 44, "2": 34}.get(OPT, 16))
    if STAGE == 3:
        mane(M, 1.5, .3, .9, 3); cracks(M)
        for i in range(7): x = (i - 3) * .2; tongue(M @ aim((x, .75 - abs(i - 3) * .12, -.6), (x * .5, -.5, -1)), .15, .5 + .22 * (i % 2))
    elif STAGE == 2: mane(M, 1.0, .25, .35, 2); candles(M); cracks(M)
    else: candles(M); mane(M, .6, .2, 0, 2)
    if OPT == "s":                                                                                                             # shooting: from its mouth and both palms
        shot((-.55, 3.4, 2.95), (-.4, 1, -.1), .85);
        for s, z in ((1, 3.6), (-1, 5.0)):
            floating(T((s * 4.7, .6, z)) @ R(64, s * 6, -s * 6), s, 2.0, (-4, 8, 30)); shot((s * 4.7 - .5, 2.4, z + .5), (-.3, 1, -.05), .62)
    elif STAGE == 1:
        floating(T((4.5, 1.5, 3.2)) @ R(24, -14, 16), 1, 2.0, (4, 34, 64)); floating(T((-4.6, 1.0, 5.2)) @ R(74, 6, 6), -1, 2.0, (4, 28, 54))


def tint():
    hot = STAGE == 3; f.glow("Glow", (.1, .5, 1) if hot else (1, .3, .02), 1.6); f.glow("Flame", (.03, .22, 1) if hot else (1, .13, .005), 1.0); f.glow("FlameIn", (.35, .85, 1) if hot else (1, .55, .06), 1.15)


def main():
    opt = f.start()
    try:
        rest() if "--out" in opt else build(); data = g.finish(); msg = OPT + " " + f.count(data) + (" JOINTS " + repr({k: tuple(round(x, 4) for x in v) for k, v in JOINTS.items()}) if JOINTS else ""); f.export(data, opt["--out"]) if "--out" in opt else f.render(data, opt["--render"], tint, VIEWS, 5.2, {"1": 25, "s": 24}.get(OPT, 27))
    except Exception: msg = traceback.format_exc()
    open(opt["--log"], "w").write(msg); print(msg)


if __name__ == "__main__": main()
