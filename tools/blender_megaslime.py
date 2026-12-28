"""
The Glutton, the slimes' boss, built with blender_slime.py's body and tools.

    blender -b --python tools/blender_megaslime.py -- [--render DIR] [--out DIR]

Same axes and bones as the slime, at the slime's size; the game makes it bigger.
Two bones more, EyeM and PupilM, for the third eye. Sword is the watchtower roof on
its head, Boot the cartwheel, Loot the chest, Arrows the spears, Buds the little
slimes about to come off it.
"""
import bpy, bmesh, random, math, sys, os, traceback
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blender_fine as f, blender_goblin as g
from blender_fine import sweep, ring, smooth, lathe
import blender_slime as s
from blender_goblin import V, R, rgb, hull, box, bar, disc, on, Matrix

OPT = os.environ.get("OPT", "1"); STAGE = int(OPT)
s.DEEP, s.MINT, s.LIP, s.GLOSS = (rgb(168, 26, 44), rgb(255, 164, 72), rgb(104, 14, 34), rgb(255, 240, 214)) if STAGE == 2 else (rgb(128, 34, 146), rgb(255, 138, 206), rgb(82, 20, 104), rgb(255, 232, 250))
s.PROFILE = [(0, 2.3), (.14, 2.56), (.44, 2.44), (.95, 2.16), (1.5, 1.98), (2.05, 1.72), (2.5, 1.3), (2.8, .8)]
q = smooth([(r, z, 0) for z, r in s.PROFILE], 6); s.PROFILE = [(p.y, p.x) for p in q]                                       # a curve, not corners
WOOD, WOOD_L, WOOD_D, SLATE, SLATE_L = rgb(122, 78, 50), rgb(168, 114, 70), rgb(76, 48, 38), rgb(70, 84, 124), rgb(112, 130, 172)
STONE, STONE_L = rgb(122, 120, 134), rgb(168, 168, 180)
f.HARD |= {WOOD, WOOD_L, WOOD_D, SLATE, SLATE_L, STONE, g.RED, g.AMBER}; f.KEEP.update({s.DEEP: .03})
for k, p in dict(EyeR=(.78, 1.72, 1.92), EyeL=(-.78, 1.72, 1.92), PupilR=(.78, 1.72, 1.92), PupilL=(-.78, 1.72, 1.92), BrowR=(.78, 1.68, 2.24), BrowL=(-.78, 1.68, 2.24), EyeM=(0, 1.42, 2.44), PupilM=(0, 1.42, 2.44),
                 Core=(.1, -.45, .95), Skull=(-1.3, .5, .85), Boot=(1.32, .1, .95), Loot=(0, -1.35, .95), Sword=(.05, -.25, 2.9), Arrows=(1.3, -.9, 1.75), Buds=(0, 0, 0)).items(): g.J[k] = ("Body", k, p)
g.GLOWS = {"Core", "Flame", "FlameIn"}; g.EDGE = {}
at = lambda k: V(g.J[k][2])


def body():
    """One smooth lump of goo, sagging, with drips running down it and bubbles inside."""
    on("Body"); bm = f.new(); N = 72; rows = []
    Z = [z for z, r in s.PROFILE]; zs = [Z[0] + (Z[-1] - Z[0]) * i / 26 for i in range(27)]
    drip = [(.75, 1.7, .1), (2.0, 1.2, .12), (2.65, 1.9, .09), (3.5, 1.4, .13), (4.3, 1.8, .1), (5.2, 1.3, .12), (5.75, 1.9, .09)]
    def r(a, z):
        e = s.radius(z) * s.lobe(a, z)
        for at_, low, k in drip: d = (a - at_ + math.pi) % math.tau - math.pi; e += k * math.exp(-(d / .13) ** 2) * max(0, min(1, (z - low) * 5 + 1)) * max(0, 1 - max(0, z - low) / 1.6) if z < 2.6 else 0
        return e
    for z in zs: rows.append([bm.verts.new((math.cos(a) * r(a, z), math.sin(a) * r(a, z) - max(0, z - 1.9) * .12, z)) for a in (math.tau * k / N for k in range(N))])
    rows.append([bm.verts.new((math.cos(math.tau * k / N) * .42 + .05, math.sin(math.tau * k / N) * .42 - .15, 2.98)) for k in range(N)])
    for a, b in zip(rows, rows[1:]):
        for k in range(N): j = (k + 1) % N; bm.faces.new((a[k], a[j], b[j], b[k]))
    tip = bm.verts.new((.08, -.2, 3.05))
    for k in range(N): bm.faces.new((rows[-1][k], rows[-1][(k + 1) % N], tip))
    bm.faces.new(rows[0][::-1]); f.add(bm, s.DEEP, s.MINT, 0, False, False)
    for u, z, a, b in ((-1.0, 2.16, .3, .11), (-1.24, 1.74, .12, .1), (1.0, 2.24, .18, .08), (2.5, 2.1, .3, .1), (-2.5, 1.7, .14, .17), (1.3, 1.2, .1, .2), (-1.6, .9, .09, .16)):                 # wet highlights
        p = out(u, z, -.005); n = V((p.x, p.y, .45)).normalized(); m = Matrix.Translation(p) @ n.to_track_quat("Z", "Y").to_matrix().to_4x4(); hull([(math.cos(math.tau * i / 12) * a * q, math.sin(math.tau * i / 12) * b * q, z2) for i in range(12) for q, z2 in ((1, 0), (.7, .035))], s.GLOSS, .01, m)
    on("Bubbles")
    for i in range(22): a, q, z = i * 2.4, .5 + .9 * ((i * 7) % 11) / 11, .5 + 1.9 * ((i * 5) % 13) / 13; q = min(q, s.radius(z) - .25); e = .05 + .07 * ((i * 3) % 5) / 4; ball((math.cos(a) * q, math.sin(a) * q, z), (e, e, e), s.MINT, s.GLOSS)


out = s.out
def ball(c, r, col, top=None, n=8): hull([V(c) + V((math.cos(math.tau * (i + o) / n) * q * r[0], math.sin(math.tau * (i + o) / n) * q * r[1], z * r[2])) for z, q, o in ((-.88, .5, 0), (-.36, .95, .5), (.36, .95, 0), (.88, .5, .5)) for i in range(n)], col, .01, None, top)


def mouth():
    wide = .8; n = 26; U = [-1.06 + 2.12 * i / n for i in range(n + 1)]; top = lambda u: 1.2 + .26 * u * u; low = lambda u: top(u) - .5 * math.sqrt(max(0, 1 - min(1, u * u * .9)))
    on("Maw"); bm = f.new(); q = []
    for u in U: q.append([bm.verts.new(out(u * wide, top(u) + (low(u) - top(u)) * k / 6, .03 - .16 * math.sin(math.pi * k / 6) * max(0, 1 - u * u))) for k in range(7)])
    for a, b in zip(q, q[1:]):
        for k in range(6): bm.faces.new((a[k], a[k + 1], b[k + 1], b[k]))
    f.add(bm, rgb(70, 14, 50), None, 0, False, False)
    thick = lambda u, k: k * (1 - .55 * abs(u) ** 6)
    on("MouthU"); sweep([out(u * wide, top(u) + .07, .05) for u in U], [thick(u, .125) for u in U], s.LIP, 12, s.DEEP)
    on("MouthD"); sweep([out(u * wide, low(u) - .07, .06) for u in U], [thick(u, .135) for u in U], s.LIP, 12, s.DEEP)
    for k in (-1, 1): ball(out(k * wide * 1.06, top(1.06) - .02, .05), (.17, .17, .17), s.LIP, s.DEEP)

    def tooth(bone, u, z0, z1, w):
        on(bone); a, b = out(u * wide, z0, .04), out(u * wide, z1, .16); o = V((a.x, a.y, 0)).normalized(); P = smooth([a, a.lerp(b, .5) + o * .07, b], 4); sweep(P, [w * x for x in (.95, 1.02, 1.0, .92, .8, .64, .46, .26, 0)], g.TUSK, 12, g.WHITE, o, .85)
    for k in (-1, 1):
        tooth("MouthD", k * .74, low(.74) - .05, low(.74) + .98, .16); tooth("MouthD", k * .42, low(.42) - .05, low(.42) + .34, .1); tooth("MouthD", k * .14, low(.14) - .05, low(.14) + .24, .085)
        tooth("MouthU", k * .54, top(.54) + .05, top(.54) - .4, .115); tooth("MouthU", k * .27, top(.27) + .05, top(.27) - .27, .095)
    tooth("MouthU", 0, top(0) + .05, top(0) - .32, .095)
    on("Maw"); c = out(0, .86, .0); sweep(smooth([(0, c.y - .3, .78), (0, c.y - .05, .87), (0, c.y + .13, .87), (.01, c.y + .27, .76)], 3), [.2, .27, .31, .32, .31, .29, .26, .2, .12, 0], rgb(224, 74, 112), 14, rgb(255, 140, 156), (0, 0, 1), .42)


def eye(k, m, q, sx):
    on("Eye" + k); e = lambda x, z, a, b, y0, y1, col, bulge=0, top=None: hull([(sx * (x + math.cos(math.tau * i / 16) * a * c), y0 + (y1 - y0) * h, z + math.sin(math.tau * i / 16) * b * c) for i in range(16) for h, c in ((0, 1), (.55, 1), (.85, .86), (1, .62))], col, .01, m, top)
    e(0, 0, .43 * q, .34 * q, -.16, .04, g.DARK); e(0, 0, .37 * q, .285 * q, -.1, .13, g.AMBER, 0, rgb(255, 226, 110)); on("Pupil" + k); e(-.07 * q, 0, .115 * q, .235 * q, .0, .158, g.PUPIL); e(.02 * q, .1 * q, .06 * q, .055 * q, .05, .18, g.WHITE)


def face():
    for x, k in ((1, "R"), (-1, "L")):
        m = Matrix.Translation(at("Eye" + k)) @ R(13, 0, -x * 24) @ R(0, -x * 7, 0); eye(k, m, 1.16, x)
        on("Brow" + k); sweep(smooth([m @ V((x * -.66, .06, .14)), m @ V((x * -.2, .16, .3)), m @ V((x * .3, .13, .5)), m @ V((x * .76, -.02, .62))], 4), [.1, .16, .19, .2, .2, .2, .2, .19, .18, .16, .13, .09, 0], s.LIP, 14, s.DEEP, (0, 0, 1), .95)
        on("Eye" + k); sweep(smooth([m @ V((x * -.5, .02, -.1)), m @ V((x * -.2, .06, -.37)), m @ V((x * .25, .05, -.38)), m @ V((x * .54, -.02, -.08))], 4), [0, .04, .06, .07, .08, .08, .08, .08, .08, .07, .06, .04, 0], s.LIP, 10, s.DEEP)   # bag under it
    m = Matrix.Translation(at("EyeM")) @ R(30, 0, 0); eye("M", m, .86, 1); on("EyeM")
    for z, d in ((.17, .27), (-.14, -.3)): sweep(smooth([m @ V((-.44, .0, z * .2)), m @ V((-.24, .07, d * .92)), m @ V((.24, .07, d * .92)), m @ V((.44, .0, z * .2))], 4), [.02, .06, .08, .1, .11, .12, .12, .12, .11, .1, .08, .06, .02], s.LIP, 12, s.DEEP)


def blob(c, r, squash=.86, n=8):
    """A small slime, or a wart."""
    c = V(c); hull([c + V((math.cos(math.tau * (i + o) / n) * q * r, math.sin(math.tau * (i + o) / n) * q * r, z * r * squash)) for z, q, o in ((-.9, .55, 0), (-.45, .95, .5), (.1, 1, 0), (.62, .76, .5), (1, .3, 0)) for i in range(n)], s.DEEP, .02, None, s.MINT)


def buds():
    on("Buds")
    for u, z, r in ((1.75, 1.5, .52), (-1.95, 1.05, .58), (2.75, 1.85, .44), (-1.35, 2.28, .34)):
        p = s.out(u, z, .06); blob(p, r); f = V((p.x, p.y, 0)).normalized(); m = Matrix.Translation(p + f * r * .86 + V((0, 0, r * .22))) @ f.to_track_quat("Y", "Z").to_matrix().to_4x4()
        for a in (-1, 1): [hull([(a * r * .34 + math.cos(math.tau * i / 12) * r * k * c, y0 + (y1 - y0) * h, math.sin(math.tau * i / 12) * r * k * 1.2 * c) for i in range(12) for h, c in ((0, 1), (.6, .96), (1, .6))], col, .006, m) for k, y0, y1, col in ((.24, -.08, .05, g.DARK), (.19, -.02, .085, g.AMBER), (.085, .02, .1, g.PUPIL))]


def tower():
    """The roof of a watchtower that got in its way, still flying a flag."""
    on("Sword", Matrix.Translation(at("Sword")) @ R(-7, 11, 20)); n = 6
    band = lambda r, z, o=0: [(math.cos(math.tau * (i + o) / n) * r, math.sin(math.tau * (i + o) / n) * r, z) for i in range(n)]
    hull(band(.78, -.42) + band(.78, -.05), STONE, .04, None, STONE_L)
    for i in range(n):
        a = math.tau * (i + .5) / n; hull([(math.cos(a) * r - math.sin(a) * t, math.sin(a) * r + math.cos(a) * t, z) for r in (.62, .86) for t in (-.19, .19) for z in (-.16, .14 if i % 3 else .02)], STONE, .035, None, STONE_L)
        if i != 4: b = math.tau * i / n; bar((math.cos(b) * .62, math.sin(b) * .62, -.05), (math.cos(b) * .62, math.sin(b) * .62, .72), .13, .13, WOOD, .02)
    hull(band(1.12, .62) + band(1.12, .7) , WOOD_D, .03); hull(band(1.0, .7) + band(.58, 1.16), SLATE, .02); hull(band(.6, 1.13) + band(.08, 1.74), SLATE, .02)
    rr = random.Random(3)
    for row in range(8):                                                                                                       # slates, laid one over the next
        z0 = .68 + row * .135; r0 = 1.1 - (z0 - .7) * .92; m0 = max(1, round(r0 * 4.6))
        for i in range(n):
            a0, a1 = math.tau * i / n, math.tau * (i + 1) / n; A, B = V((math.cos(a0) * r0, math.sin(a0) * r0, z0)), V((math.cos(a1) * r0, math.sin(a1) * r0, z0)); inn = -(A + B) / 2; inn.z = 0; inn = inn.normalized(); up = (inn * .92 + V((0, 0, 1))).normalized(); o = (V((0, 0, 1)) * .92 - inn).normalized(); q = m0 + (row % 2)
            for k in range(m0):
                c, d = A.lerp(B, (k + .06) / m0), A.lerp(B, (k + .94) / m0); t = rr.uniform(-.02, .03); hull([p + up * u + o * h for p in (c, d) for u, h in ((-.03 + t, .015), (-.03 + t, .06), (.17, .0), (.17, .03))], SLATE if rr.random() < .7 else SLATE_L, .012, None, SLATE_L)
    for i in range(n):
        b = math.tau * i / n; q = lambda r, z: (math.cos(b) * r, math.sin(b) * r, z); bar(q(1.08, .7), q(.12, 1.8), .09, .08, SLATE_L, .015, (0, 0, 1))
    bar((0, 0, 1.7), (0, 0, 2.55), .07, .07, WOOD_L, .015); hull([(x, y, z) for x, z in ((.03, 2.5), (.03, 2.08), (-.72, 2.34)) for y in (-.02, .02)], g.RED, .01); hull([(a * .08, b * .08, 2.6 + c * .1) for a, b, c in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))], g.BRASS, .01)
    for a, z in ((40, .9), (165, .82), (280, .95)): b = math.radians(a); hull([(math.cos(b) * .92 + x, math.sin(b) * .92 + y, z + k) for x in (-.13, .13) for y in (-.13, .13) for k in (-.05, .06)], WOOD_L, .02)   # patched holes


def junk():
    on("Core"); c = at("Core"); hull([c + V((math.cos(math.tau * (i + o) / 7) * r, math.sin(math.tau * (i + o) / 7) * r, z)) * 1 for z, r, o in ((-.5, .18, 0), (-.28, .46, .5), (.04, .56, 0), (.34, .4, .5), (.5, .16, 0)) for i in range(7)], (1, 1, 1), 0)
    B, D = s.BONE, s.BONE_D; on("Skull", Matrix.Translation(at("Skull")) @ R(-10, 14, 58))                               # a whole goblin, once
    g.stack([(.44, .3, .3, -.36, .1), (.7, .44, .36, -.42, .14), (.98, .32, .22, -.3, .12)], B, .035); box((0, .2, .34), (.42, .3, .24), B, .03)
    for a in (-1, 1): box((a * .18, .33, .62), (.2, .1, .21), D, .02, (0, a * 12, 0)); hull([(a * x, y, z) for x, y, z in ((.4, 0, .82), (.4, 0, .6), (.95, -.1, .86), (.4, -.1, .8))], B, .015)
    bar((0, -.05, .3), (0, -.1, -.62), .13, .13, B, .025)
    for z, w in ((.12, .36), (-.08, .4), (-.28, .34)):
        for a in (-1, 1): bar((0, -.06, z), (a * w, .02, z - .04), .09, .09, B, .02, (0, 1, 0)); bar((a * w, .02, z - .04), (a * w * .55, .3, z - .1), .08, .08, B, .02, (0, 1, 0))
    m = Matrix.Translation(at("Boot")) @ R(12, 10, 66); on("Boot", m); n = 10                                             # cartwheel
    for i in range(n):
        a, b = math.tau * i / n, math.tau * (i + 1) / n; hull([(math.cos(t) * r, y, math.sin(t) * r) for t in (a, (a + b) / 2, b) for r in (.62, .8) for y in (-.09, .09)], WOOD, .02, None, WOOD_L)
        if i % 2 == 0: bar((0, 0, 0), (math.cos(a) * .66, 0, math.sin(a) * .66), .1, .08, WOOD_L, .015, (0, 1, 0))
    disc(-.15, .15, .17, .17, WOOD_D, 8, .02); disc(-.18, .18, .08, .08, g.BRASS, 6, .01)
    on("Loot", Matrix.Translation(at("Loot")) @ R(-16, 10, 24))                                                          # chest, burst open
    box((0, 0, -.12), (1.0, .66, .5), WOOD, .04); box((0, .3, .34), (1.04, .16, .62), WOOD_L, .05, (18, 0, 0))
    for x in (-.36, .36): box((x, 0, -.12), (.12, .7, .54), g.BRASS, .02); box((x, .3, .34), (.12, .2, .66), g.BRASS, .02, (18, 0, 0))
    for x, y, z, a, b in ((-.2, -.1, .18, 20, 30), (.14, .02, .2, 60, 10), (.3, -.12, .16, 10, 70), (-.05, -.5, .3, 80, 20), (.5, -.4, .6, 30, 50), (-.6, -.3, .55, 50, 10), (.1, .1, .75, 40, 40)):
        q = Matrix.Translation((x, y, z)) @ R(a, b, 0); hull([(math.cos(math.tau * i / 8) * .16, y2, math.sin(math.tau * i / 8) * .16) for i in range(8) for y2 in (-.035, .035)], rgb(250, 206, 110), .012, q)
    on("Arrows")
    def spear(p, d, L):
        p, d = V(p), V(d).normalized(); e = p + d * L; bar(p - d * .7, e, .1, .1, WOOD_L, .015, (0, 0, 1)); t = e + d * .5; a = d.cross(V((0, 0, 1))).normalized(); b = a.cross(d)
        bar(e - d * .12, e + d * .02, .17, .17, g.RED, .02, (0, 0, 1)); hull([e + a * i * .15 + d * .12 for i in (-1, 1)] + [e + b * i * .05 + d * .12 for i in (-1, 1)] + [t, e], g.PALE, .01)
    spear((1.1, -.9, 1.6), (.85, -.7, .55), 1.35); spear((-1.0, -1.3, 1.5), (-.6, -1, .5), 1.2)
    for p, d, l in (((.5, -1.5, 1.9), (.2, -.95, .5), .95), ((1.55, -.35, 1.35), (1, -.2, .3), .9)):
        p, d = V(p), V(d).normalized(); e = p + d * l; bar(p - d * .4, e, .07, .07, g.TAN, .012, (0, 0, 1)); side = d.cross(V((0, 0, 1))).normalized()
        for w in (side, side.cross(d)): hull([e - d * q + w * k + n for q, k in ((.36, .05), (.28, .17), (0, .17), (.04, -.17), (.32, -.17), (.36, -.05)) for n in (d.cross(w) * .012, d.cross(w) * -.012)], g.RED, 0)


def fire(M, k, h, d):
    on("Flame", M); Z = [i / 8 for i in range(9)]
    for i in range(5): a = math.tau * i / 5; q = 1 + .4 * (i % 2); sweep([(math.cos(a) * k * .5 + math.sin(z * 4 + i) * k * .4 * z, math.sin(a) * k * .5 - z * k * .4, z * h * q) for z in Z], [k * .62 * f.along([(0, .6), (.25, 1), (.55, .7), (1, 0)], z) for z in Z], (1, 1, 1), 9)
    on("FlameIn", M); sweep([(math.sin(z * 4) * k * .3 * z, k * .75, z * h * .62) for z in Z], [k * .55 * f.along([(0, .6), (.25, 1), (.55, .7), (1, 0)], z) for z in Z], (1, 1, 1), 9)


def tint():
    for n, a in (("Body", .62), ("Buds", .7), ("Bubbles", .5)):
        for m in bpy.data.materials:
            if m.name.split(".")[0] == n: b = m.node_tree.nodes["Principled BSDF"]; b.inputs["Alpha"].default_value = a; b.inputs["Roughness"].default_value = .18
    f.glow("Core", (1, .3, .05) if STAGE == 2 else (1, .35, .8), 1.2); f.glow("Flame", (1, .13, .005), 1.0); f.glow("FlameIn", (1, .55, .06), 1.15)


def main():
    opt = f.start(); data = {}
    try:
        for group in ((body,), (buds,), (mouth, face), (tower,), (junk,)) + (((lambda: [fire(Matrix.Translation((math.cos(math.radians(a)) * .98, math.sin(math.radians(a)) * .88, 2.36)), .3, .95, 0) for a in (40, 130, 210, 320)],),) if STAGE == 2 else ()):       # shaded apart, or what is inside comes out black
            if STAGE == 3 and group[0] in (tower, buds): continue
            g.pieces.clear()
            for q in group: q()
            if STAGE == 2 and group[0] is tower:                                                                               # swallowed: only the roof still shows
                for p in g.pieces: p[3].transform(Matrix.Translation((0, 0, -1.0)) @ Matrix.Translation(at("Sword")) @ R(14, -16, 0) @ Matrix.Translation(-at("Sword")))
            data.update(g.finish())
        if STAGE == 3:
            whole, data = data, {}
            for i, (c, yaw, k, keep) in enumerate((((0, 1.0, 0), 0, .72, ("Loot", "Arrows")), ((-2.35, -.5, 0), 24, .6, ("Skull",)), ((2.35, -.6, 0), -24, .55, ("Boot",)))):
                r = f.np.array(R(0, 0, yaw).to_3x3())
                for n, (p, nn, cc) in whole.items():
                    if n not in ("Skull", "Boot", "Loot", "Arrows") or n in keep: data["%s.%d" % (n, i)] = (p @ r.T * k + f.np.array(c), nn @ r.T, cc)
        msg = OPT + " " + f.count(data); f.export(data, opt["--out"]) if "--out" in opt else f.render(data, opt["--render"], tint, dict(quarter=(-4, 10.2, 1.8)), 2.55 if STAGE < 3 else 1.8, 38)
    except Exception: msg = traceback.format_exc()
    open(opt["--log"], "w").write(msg); print(msg)


if __name__ == "__main__": main()
