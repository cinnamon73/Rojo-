"""
The class court on the lobby island: a round floor, and a podium out of each class's own world.

    blender -b --python tools/blender_court.py -- bake DIR NAME      one of them, into DIR/NAME.pickle
    python tools/blender_court.py pack DIR src                       all of them, into CourtMeshData

In studs, as (x right, y forward, z up); a podium faces +y, which is the middle of the court.
Roblox's (x, y, z) is (x, z, -y) here. Baking is one at a time so that they can run side by
side: NAME is a class, or Court for the floor. ClassPublisher uploads what comes out.
"""
import sys, os, math, random, struct, pickle, hashlib, base64
NAMES = ["Court", "Scout", "Sheriff", "Gunner", "Warlock", "BloodKnight", "Jester", "Zealot"]
turned = lambda p: (p[0], p[2], -p[1])
MOST = 9000                                                                                                     # triangles in one mesh


def pack(folder, src):
    """CourtMeshData: the same bytes as ClassMeshData, one list of pieces for each podium."""
    out = os.path.join(src, "server", "CourtMeshData"); os.makedirs(out, exist_ok=True); blob, meshes, models = bytearray(), [], []; vec = lambda p: "V(%.4f, %.4f, %.4f)" % tuple(x + 0.0 for x in p)
    for name in NAMES:
        d = pickle.load(open(os.path.join(folder, name + ".pickle"), "rb")); rows, key = "", hashlib.sha1()
        for label, glow, tris in d["meshes"]:
            flat = [p for t in tris for p in t[0]]; lo, hi = [min(p[k] for p in flat) for k in range(3)], [max(p[k] for p in flat) for k in range(3)]; mid = [(a + b) / 2 for a, b in zip(lo, hi)]; u = max(b - a for a, b in zip(lo, hi)) / 2 / 32000
            seen, vb, tb = {}, bytearray(), bytearray()
            for pts, n, cols in tris:
                ks = [(*[round((a - b) / u) for a, b in zip(p, mid)], *[round(x * 127) for x in n], *c) for p, c in zip(pts, cols)]
                if len({k[:3] for k in ks}) < 3: continue                                                       # too thin to be a triangle
                for k in ks:
                    if k not in seen: seen[k] = len(seen); vb += struct.pack("<hhhbbbBBB", *k)
                    tb += struct.pack("<H", seen[k])
            count = len(tb) // 6; assert len(seen) < 60000 and count < 20000; h = hashlib.sha1(bytes(vb + tb)).hexdigest()[:12]
            meshes.append('\t\t{ Name = "%s_%s", Hash = "%s", At = %d, Vertices = %d, Triangles = %d, Unit = %.12f },\n' % (name, label, h, len(blob), len(seen), count, u)); blob += vb + tb
            rows += '\t\t\t{ Mesh = %d, Offset = %s%s },\n' % (len(meshes), vec(mid), ", Glow = Color3.fromRGB(%d, %d, %d)" % glow if glow else ""); key.update(h.encode())
        solids = "".join('\t\t\t{ "%s", %s, %s },\n' % (k, vec(c), vec(s)) for k, c, s in d["solids"]); key.update((rows + solids).encode())
        models.append('\t\t{ Name = "%s", Hash = "%s", Pieces = {\n%s\t\t}, Solids = {\n%s\t\t} },\n' % (name, key.hexdigest()[:12], rows, solids))
    for q in os.listdir(out):
        if q.endswith(".luau"): os.remove(os.path.join(out, q))
    text = base64.b64encode(bytes(blob)).decode().rstrip("="); size = 190000; chunks = [text[i:i + size] for i in range(0, len(text), size)]
    for i, t in enumerate(chunks): open(os.path.join(out, "Blob%02d.luau" % (i + 1)), "w", newline="\n").write('return "%s"\n' % t)
    open(os.path.join(out, "Index.luau"), "w", newline="\n").write("-- Written by tools/blender_court.py. See ClassPublisher.\nlocal V = Vector3.new\nreturn {\n\tChunks = %d,\n\tMeshes = {\n%s\t},\n\tModels = {\n%s\t},\n}\n" % (len(chunks), "".join(meshes), "".join(models)))
    print(len(meshes), "meshes,", len(chunks), "chunks,", sum(int(m.split("Triangles = ")[1].split(",")[0]) for m in meshes), "triangles")


if "pack" in sys.argv[1:2]: pack(*sys.argv[2:4]); sys.exit()
import bpy, bmesh
from mathutils.bvhtree import BVHTree
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE); sys.dont_write_bytecode = True
import blender_goblin as g, blender_classes as bc
from blender_goblin import R, hull, box, bar, V, rgb
from blender_classes import *
from mathutils import Matrix
T = Matrix.Translation; tau = math.tau; rnd = random.Random(5); bv = .07
STONE, STONE_L, STONE_D = rgb(104, 104, 122), rgb(146, 146, 164), rgb(66, 66, 84)
ROCK, ROCK_L, ROCK_D, MOSS, MOSS_L = rgb(108, 106, 112), rgb(150, 148, 150), rgb(74, 72, 82), rgb(70, 112, 58), rgb(112, 160, 78)
WOOD, WOOD_L, WOOD_D, ROPE = rgb(134, 86, 52), rgb(178, 122, 76), rgb(86, 54, 38), rgb(196, 164, 110)
BLACK, BLACK_L, BLACK_D = rgb(52, 49, 64), rgb(92, 88, 110), rgb(30, 28, 38); WINE, WINE_L, WINE_D = rgb(140, 18, 38), rgb(200, 44, 60), rgb(84, 10, 28); SILV, SILV_L = rgb(168, 170, 188), rgb(224, 226, 238)
PINK, PINK_L, PINK_D, PLUM, PLUM_L = rgb(206, 40, 112), rgb(244, 92, 156), rgb(140, 22, 80), rgb(56, 38, 78), rgb(94, 68, 124); PORC, PORC_D = rgb(250, 242, 232), rgb(206, 190, 186)
IVORY, IVORY_L, IVORY_D, TURQ, TURQ_L = rgb(186, 164, 128), rgb(214, 194, 156), rgb(140, 116, 88), rgb(28, 138, 146), rgb(70, 190, 186)
SAND, SAND_L, SAND_D, OLIVE, OLIVE_L, OLIVE_D = rgb(178, 156, 112), rgb(212, 192, 146), rgb(130, 110, 78), rgb(86, 98, 62), rgb(124, 138, 90), rgb(56, 64, 44); PAPER = rgb(226, 204, 158); YELL = rgb(240, 190, 50)
CYAN, LIME_, VIOLET, BLOOD, TEAL_, SUNNY, WARM = rgb(90, 226, 255), rgb(170, 255, 90), rgb(206, 110, 255), rgb(255, 46, 46), rgb(120, 255, 214), rgb(255, 128, 28), rgb(255, 184, 88)
RED_LOW, RED_MID, RED_HIGH = rgb(92, 8, 24), rgb(138, 12, 30), rgb(186, 24, 36)                                  # the crypt's window, dark at the foot
COLOR = dict(Scout=CYAN, Sheriff=WARM, Gunner=LIME_, Warlock=VIOLET, BloodKnight=BLOOD, Jester=TEAL_, Zealot=SUNNY)
TOP = dict(Scout=4.6, Sheriff=2.3, Gunner=2.4, Warlock=3.3, BloodKnight=2.7, Jester=2.5, Zealot=4.4)          # how high each of them stands

# The court: an oval west of the plaza, in the island's own studs (x east, z south).
MID = (-61, 14); RX, RZ = 35, 29; ORDER = ["Scout", "Sheriff", "Gunner", "Zealot", "Warlock", "BloodKnight", "Jester"]; TURN = [-118, -77, -38, 0, 38, 77, 118]
BIG = dict(Zealot=1.32)                                                                                                  # slimmer than the rest, so he is drawn bigger
def spot(w):
    a = math.radians(TURN[ORDER.index(w)]); return MID[0] - math.cos(a) * RX, MID[1] - math.sin(a) * RZ
def frame(w):
    x, z = spot(w); p = V((x, -z, 0)); to = V((MID[0] + 7, -MID[1], 0)) - p; return T(p) @ Matrix.Rotation(math.atan2(-to.x, to.y), 4, "Z")
here = Matrix.Identity(4); cls = ""
def on(k="", m=None): g.on(cls + "|" + k, here @ (m or Matrix.Identity(4)))
def glow(pts, col, m=None, bev=0): on("Glow"); hull(pts, col, bev, m); on()

def cyl(z0, z1, r0, r1, col, n=12, top=None, c=(0, 0), bev=bv, off=.5, sq=1, m=None): hull([(c[0] + math.sin(tau * (i + off) / n) * r, c[1] + math.cos(tau * (i + off) / n) * r * sq, z) for z, r in ((z0, r0), (z1, r1)) for i in range(n)], col, bev, m, top)
def hoop(r0, r1, z0, z1, col, n=24, c=(0, 0), a0=0, a1=360, bev=.03, m=None, top=None, gl=False):
    """A flat ring lying down, in pieces."""
    on("Glow" if gl else "")
    for i in range(n):
        q = [math.radians(a0 + (a1 - a0) * (i + k) / n) for k in (0, 1)]; hull([(c[0] + math.sin(a) * r, c[1] + math.cos(a) * r, z) for a in q for r in (r0, r1) for z in (z0, z1)], col, bev, m, top)
    on()
STAND_UP = R(90, 0, 0)                                                                                          # a thing lying down, stood up to face forward
def rock(c, s, col=ROCK, top=ROCK_L, n=16, bev=.12, rot=0):
    q = R(0, 0, rot); pts = []
    for i in range(n): a, b = rnd.uniform(0, tau), rnd.uniform(-1, 1); k = rnd.uniform(.82, 1.05); r = (1 - abs(b) ** 2.6) ** .5; pts.append(q @ V((math.cos(a) * r * s[0] * k, math.sin(a) * r * s[1] * k, b * s[2] * k)) + V(c))
    hull(pts, col, bev, None, top)
def planks(x0, x1, y0, y1, z, n, along="x", thick=.3, cols=(WOOD, WOOD_L, WOOD_D)):
    for i in range(n):
        a, b = [(y0 if along == "x" else x0) + ((y1 - y0) if along == "x" else (x1 - x0)) * (i + k) / n for k in (.03, .97)]; d = rnd.uniform(-.18, .18); c = cols[0] if rnd.random() < .6 else cols[1] if rnd.random() < .5 else cols[2]; h = rnd.uniform(-.05, .05)
        pts = [(x, y, z + h - q) for x in ((x0 + d, x1 + d) if along == "x" else (a, b)) for y in ((a, b) if along == "x" else (y0 + d, y1 + d)) for q in (0, thick)]; hull(pts, c, .05, None, WOOD_L)
def lantern(c, col=WARM, s=1.0, metal=BLACK):
    x, y, z = c; cyl(z - .1 * s, z, .42 * s, .36 * s, metal, 6, None, (x, y), .03); cyl(z + .9 * s, z + 1.25 * s, .5 * s, .12 * s, metal, 6, BLACK_L, (x, y), .03); on("Glow"); cyl(z, z + .9 * s, .3 * s, .3 * s, col, 6, None, (x, y), .02); on()
    for i in range(6): a = tau * i / 6; bar((x + math.sin(a) * .36 * s, y + math.cos(a) * .36 * s, z), (x + math.sin(a) * .36 * s, y + math.cos(a) * .36 * s, z + .95 * s), .06 * s, .06 * s, metal, 0)
def flame(c, s, col, hot):
    on("Glow")
    for k, (dx, dy, h, r) in enumerate(((0, 0, 1.9, .62), (.45, .1, 1.15, .4), (-.42, .12, 1.3, .42), (.05, -.42, 1.2, .4), (.05, .45, 1.0, .36))):
        hull([(c[0] + (dx + math.sin(tau * i / 6) * r) * s, c[1] + (dy + math.cos(tau * i / 6) * r) * s, c[2] + .28 * h * s) for i in range(6)] + [(c[0] + dx * s * .6, c[1] + dy * s * .6, c[2]), (c[0] + (dx * 1.1 + .12) * s, c[1] + dy * s, c[2] + h * s)], hot if k in (0, 4) else col, .02)
    on()
def torn(x, w, z0, z1, y, col, top, tips=3, t=.12):
    """A hanging banner, its hem in points."""
    for i in range(tips): a, b = x - w / 2 + w * i / tips, x - w / 2 + w * (i + 1) / tips; hull([(q, y + k, z) for q in (a, b) for k in (0, t) for z in (z0, z1)] + [((a + b) / 2, y + k, z1 - w / tips * .75) for k in (0, t)], col, .03, None, top)
def plinth(r=7.2, r2=None):
    """What all seven share: the court's own stone, and a line of the class's light."""
    cyl(-.6, .45, r, r - .25, STONE, 16, STONE_L, bev=.1); hoop(r - .95, r - .65, .42, .52, COLOR[cls], 32, gl=True, bev=0)

def scout():
    """A lookout on a crag."""
    plinth()
    UP = 1.7                                                                                             # how much taller the crag is than its first drawing; the rest rides on it
    for c, s, r in (((0, -.3, 1.6), (5.5, 5.0, 3.1), 10), ((-3.5, 1.3, 1.3), (2.6, 2.4, 2.3), 40), ((3.6, .8, 1.5), (2.5, 2.8, 2.5), 70), ((.9, 3.6, 1.2), (2.9, 2.0, 2.0), 15), ((-1.9, 4.0, .7), (1.9, 1.5, 1.3), 50), ((3.6, 4.0, .5), (1.5, 1.2, 1.0), 20), ((3.4, -3.0, 2.9), (2.5, 2.2, 4.0), 10), ((-3.3, -3.2, 2.5), (2.4, 2.1, 3.4), 80)): rock(c, s, rot=r, n=26)
    for c, s in (((-4.2, 1.4, 3.3), (1.4, 1.2, .35)), ((3.9, -3.0, 6.6), (1.4, 1.2, .35)), ((-3.5, -3.3, 5.6), (1.4, 1.2, .3)), ((4.3, 1.4, 3.7), (1.2, 1.3, .35)), ((1.6, 4.3, 2.75), (1.5, 1.0, .35)), ((-2.2, 4.5, 1.75), (1.0, .7, .25))): rock(c, s, MOSS, MOSS_L, 14, .05)
    global here; was = here; here = here @ T((0, 0, UP)); on()
    cyl(2.1, 2.62, 3.4, 3.5, WOOD_D, 8, None, bev=.05); planks(-3.3, 3.3, -3.1, 3.1, 2.9, 8, "x")
    for x in (-2.9, 2.9): bar((x, 2.7, -.9), (x, 2.7, 2.7), .5, .5, WOOD, .06)
    # the mast: a ladder of pegs, a crow's nest and a pennant
    bar((2.3, -3.9, 1.5), (2.3, -4.1, 19.4), .85, .85, WOOD, .1, (0, 1, 0), .55, .55)
    for i in range(7): bar((1.35, -3.95, 4.4 + i * 1.25), (3.25, -3.95, 4.4 + i * 1.25), .2, .2, WOOD_D, .04)
    for z in (3.5, 9.4): cyl(z, z + .55, .68, .68, ROPE, 10, None, (2.3, -4), .06)
    cyl(13.4, 13.8, 1.95, 2.15, WOOD_D, 10, WOOD, (2.3, -4.05), .05)
    for i in range(10): a = tau * i / 10; bar((2.3 + math.sin(a) * 1.95, -4.05 + math.cos(a) * 1.95, 13.7), (2.3 + math.sin(a) * 2.2, -4.05 + math.cos(a) * 2.2, 15.2), .7, .16, WOOD if i % 2 else WOOD_L, .04, (math.sin(a), math.cos(a), 0))
    hoop(2.1, 2.36, 15.05, 15.3, WOOD_D, 10, (2.3, -4.05))
    for a, b, h0, h1, c in ((2.5, .2, 18.9, 16.5, BLUE), (.2, -1.9, 18.5, 16.9, BLUE), (-1.9, -4.2, 18.3, 17.5, BLUE_L)): hull([(a, -4.1 + k, z) for k in (-.07, .07) for z in (h0, h1)] + [(b, -4.35 + k, z - .25) for k in (-.07, .07) for z in (h0, h1 + .35)], c, .03, None, SKY)
    lantern((2.9, -2.9, 11.9), CYAN, 1.1); bar((2.3, -4, 13.3), (2.9, -2.85, 13.3), .14, .14, BLACK, 0)
    # a target with holes in it, a spyglass on three legs, and the hook on its coil
    m = T((-4.2, -2.6, 5.6)) @ R(-8, 0, 16); [cyl(z0, z1, r, r, c, 14, None, bev=.03, m=m @ STAND_UP @ R(180)) for r, c, z0, z1 in ((1.95, WOOD_D, 0, .34), (1.8, CREAM, .3, .42), (1.36, BLUE, .38, .48), (.92, CREAM, .44, .54), (.48, RED, .5, .62))]
    for x, z in ((.3, .2), (-.5, .7), (.15, -.3)): hull([m @ V((x + math.sin(tau * i / 6) * .1, y, z + math.cos(tau * i / 6) * .1)) for i in range(6) for y in (.5, .68)], DARK, 0)
    for x in (-5.2, -3.3): bar((x, -3.2, 3.0), (x + .45, -2.95, 7.3), .28, .28, WOOD, .04)
    for a in range(3): q = tau * a / 3 + .4; bar((4.1 + math.sin(q) * .9, 1.4 + math.cos(q) * .9, 1.6), (4.1, 1.4, 4.4), .16, .16, WOOD_D, .02)
    for a, b, w, c in ((0, 1.3, .5, BRASS), (1.2, 2.2, .62, LEATHER), (2.1, 2.45, .76, GOLD)): d = V((.25, .9, .28)).normalized(); o = V((4.0, .2, 4.3)); bar(o + d * a, o + d * b, w, w, c, .06)
    for i in range(3): hoop(.55, .95, 1.55 + i * .24, 1.8 + i * .24, ROPE, 12, (-3.9, 2.4), bev=.08)
    bar((-3.9, 2.4, 2.1), (-3.9, 2.4, 3.3), .2, .2, STEEL, .03)
    for i in range(4): a = tau * i / 4 + .5; d = V((math.sin(a), math.cos(a), 0)); o = V((-3.9, 2.4, 3.2)); bar(o, o + d * .6 + V((0, 0, .25)), .2, .2, STEEL_L, .03, (0, 0, 1)); bar(o + d * .56 + V((0, 0, .28)), o + d * .72 + V((0, 0, -.35)), .2, .2, STEEL_L, .02, (0, 0, 1), .05, .05)
    here = was; on()

def sheriff():
    """The front of a frontier jail."""
    plinth(); box((0, -.2, 1.2), (10.4, 8.0, 1.5), WOOD_D, .08); planks(-5.5, 5.5, -4.3, 4.2, 2.3, 14, "y")
    for x in (-5, -2.5, 2.5, 5): box((x, 3.75, 1.1), (.6, .6, 1.9), WOOD, .06)
    planks(-2.3, 2.3, 4.1, 5.2, 1.55, 2); planks(-2.3, 2.3, 5.1, 6.2, .95, 2)
    # false front
    for i in range(12): x = -5.5 + i * 11 / 12; h = 11.6 + (1.7 if 2 < i < 9 else 0) + (1.2 if 4 < i < 7 else 0); hull([(x + k, y, z) for k in (.03, .89) for y in (-4.4, -4.05) for z in (2.3, h + rnd.uniform(-.12, .12))], (WOOD, WOOD_L, WOOD)[i % 3], .05, None, WOOD_L)
    for a, b, z in ((-5.7, -2.6, 11.8), (-2.9, 2.9, 13.5), (2.6, 5.7, 11.8)): box(((a + b) / 2, -4.1, z), (b - a, .9, .45), RUST_D, .07)
    box((0, -4.1, 14.75), (2.9, .9, .42), RUST_D, .07)
    for x in (-5.6, 5.6): box((x, -3.9, 7), (.7, .7, 9.6), RUST_D, .08)
    # doors, half doors swinging, dark behind
    box((0, -4.02, 5.4), (3.9, .2, 6.2), DARK, 0)
    for s in (-1, 1):
        box((s * 2.15, -3.85, 5.5), (.45, .5, 6.6), RUST_D, .05); m = T((s * 1.95, -3.7, 5.1)) @ R(0, 0, s * -24)
        for k in (-.0, -1.55): box(m @ V((s * k - s * .1, 0, 0)), (.24, .24, 3.2), RUST, .03, (0, 0, s * -24))
        for i in range(6): box(m @ V((-s * .88, 0, -1.3 + i * .52)), (1.5, .16, .4), RUST_L, .03, (28, 0, s * -24))
    box((0, -3.85, 8.85), (4.8, .55, .5), RUST_D, .05)
    # porch roof in shingles
    for r in range(3):
        for i in range(11): x = -5.9 + i * 1.18 - (r % 2) * .3; hull([(x + k, -3.9 + r * 1.05 + y, 10.35 - r * .42 + z) for k in (.03, 1.12) for y, z in ((0, .18), (0, 0), (1.35, -.5), (1.35, -.32))], (RUST, RUST_D, LEATHER)[(i * 2 + r) % 3], .03)
    for x in (-5.4, 5.4): bar((x, -.95, 2.3), (x, -.95, 9.1), .5, .5, WOOD_D, .06); bar((x, -.95, 7.7), (x - math.copysign(1.3, x), -.95, 9), .3, .3, WOOD_D, .04)
    box((0, -.95, 9.1), (11.6, .45, .5), WOOD_D, .05)
    # the star
    m = T((0, -3.5, 12.1)); hoop(1.45, 1.75, -.1, .22, BRASS, 20, m=m @ STAND_UP @ R(180))
    for i in range(5):
        a, b0, b1 = tau * i / 5, tau * (i - .5) / 5, tau * (i + .5) / 5; p = lambda q, r, y: m @ V((math.sin(q) * r, y, math.cos(q) * r)); hull([p(a, 1.5, .1), p(a, 1.5, .25), p(b0, .62, 0), p(b1, .62, 0), p(0, 0, 0), p(0, 0, .5)], GOLD, .02, None, GOLD_L)
        hull([p(a, 1.55, .15) + V((math.sin(q) * .2, y, math.cos(q) * .2)) for q in [tau * k / 6 for k in range(6)] for y in (-.08, .16)], GOLD_L, .02)
    for x, z, t in ((-3.9, 6.9, 5), (4.0, 6.3, -6), (3.8, 8.3, 3)):                                          # bills with a face on, nobody's in particular
        m = T((x, -3.95, z)) @ R(0, t, 0); hull([m @ V((a, y, b)) for a in (-.65, .65) for b in (-.85, .85) for y in (0, .08)], PAPER, .02); hull([m @ V((math.sin(tau * i / 8) * .32, y, .12 + math.cos(tau * i / 8) * .36)) for i in range(8) for y in (.05, .12)], LEATHER_D, 0); hull([m @ V((a, y, b)) for a, b in ((-.5, .32), (.5, .32), (.28, .44), (-.28, .44), (.22, .68), (-.22, .68)) for y in (.06, .14)], LEATHER_D, 0); hull([m @ V((a, y, b)) for a in (-.45, .45) for b in (-.68, -.5) for y in (.05, .1)], RED, 0)
    # hitching rail, wagon wheel, barrel, cactus
    for x in (-5.0, -2.9): bar((x, 4.6, 0), (x, 4.6, 3.6), .4, .4, WOOD_D, .05)
    bar((-5.5, 4.6, 3.2), (-2.4, 4.6, 3.2), .34, .34, WOOD, .06); [hoop(.32, .46, 0, .22, ROPE, 8, m=T((-3.8 + i * .24, 4.6, 3.2)) @ R(0, 90, 0), bev=.03) for i in range(3)]
    m = T((6.0, -1.2, 3.1)) @ R(0, 0, 78) @ R(-14, 0, 0); hoop(2.1, 2.5, -.2, .2, WOOD_D, 16, m=m @ STAND_UP); cyl(-.35, .35, .5, .5, BRASS, 10, None, m=m @ STAND_UP)
    for i in range(8): a = tau * i / 8; bar(m @ V((math.sin(a) * .4, 0, math.cos(a) * .4)), m @ V((math.sin(a) * 2.2, 0, math.cos(a) * 2.2)), .24, .24, WOOD_L, .03, (1, 0, 0))
    cyl(.4, 2.2, .95, 1.15, WOOD, 10, None, (5.2, 4.4)); cyl(2.1, 3.7, 1.15, .95, WOOD, 10, WOOD_L, (5.2, 4.4)); [cyl(z, z + .25, 1.17, 1.17, STEEL_D, 10, None, (5.2, 4.4), .02) for z in (1.0, 3.0)]
    for a, b, w in (((-6.1, 1.6, 0), (-6.1, 1.6, 6.4), 1.15), ((-6.1, 1.6, 2.6), (-7.5, 1.6, 2.9), .75), ((-7.5, 1.6, 2.7), (-7.5, 1.6, 4.9), .78), ((-6.1, 1.6, 3.6), (-4.9, 1.6, 3.8), .7), ((-4.9, 1.6, 3.6), (-4.9, 1.6, 5.4), .72)): bar(a, b, w, w, GREEN, .18, (0, 1, 0)); bar(V(a) + V((0, .03, .1)), V(b) + V((0, .03, .1)), w * .34, w * 1.06, GREEN_L, .05, (0, 1, 0))
    lantern((-4.3, -.95, 7.3), WARM, 1.1); lantern((4.3, -.95, 7.3), WARM, 1.1)

def gunner():
    """An ammunition dump behind sandbags."""
    plinth(); cyl(.3, 1.9, 5.7, 5.5, STEEL_D, 8, STEEL, bev=.12); cyl(1.85, 2.4, 5.0, 4.9, OLIVE_D, 8, OLIVE, bev=.08)
    for i in range(8):                                                                                       # plates and bolts, warning stripes in front
        a = tau * (i + .5) / 8 + tau / 16 * 0; 
        for k in (-1.5, 1.5): p = V((math.sin(tau * i / 8) * 5.36, math.cos(tau * i / 8) * 5.36, 1.15)) + V((math.cos(tau * i / 8), -math.sin(tau * i / 8), 0)) * k; box(p, (.4, .4, .4), STEEL_L, .08, (0, 0, -45 * i))
    for i in range(7): x = -1.95 + i * .65; hull([(x + k + z * .45, 5.18 + y - z * .06, 1.1 + z) for k in (-.17, .17) for y in (0, .14) for z in (-.45, .45)], YELL if i % 2 else DARK, .01)
    planks(-3.2, 3.2, -2.9, 2.9, 2.52, 5, "x", .2, (STEEL, STEEL_L, STEEL_D))
    for lay in range(4):                                                                                     # the bags
        n = 11 - lay; 
        for i in range(n): a = math.radians(-112 + 224 * (i + .5 * (lay % 2) + .25) / n + 180); r = 5.5 - lay * .12; c = (math.sin(a) * r, math.cos(a) * r, 2.75 + lay * .78); m = T(c) @ R(0, 0, -math.degrees(a) + rnd.uniform(-5, 5)); hull([m @ V((x, y, z)) for x, y, z in [(sx * 1.25, sy * .35, sz * .2) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)] + [(sx * .85, sy * .62, sz * .4) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]], SAND if (i + lay) % 3 else SAND_D, .12, None, SAND_L)
    def shell(c, r, h, m=None):
        M = T(c) @ (m or Matrix.Identity(4)); cyl(0, .3 * r, r * 1.08, r * 1.08, CASE_D, 12, None, bev=.03, m=M); cyl(.3 * r, h * .55, r, r, CASE, 12, CASE_L, bev=.02, m=M); cyl(h * .55, h * .58, r, r * .92, CASE_D, 12, None, bev=.02, m=M); cyl(h * .58, h * .66, r * .95, r * .95, STEEL_D, 12, None, bev=.02, m=M); cyl(h * .66, h * .7, r * .97, r * .96, YELL, 12, None, bev=.02, m=M)
        [cyl(h * a, h * b, r * p, r * q, c, 12, t, bev=.02, m=M) for a, b, p, q, c, t in ((.7, .8, .94, .84, OLIVE_D, OLIVE), (.8, .9, .84, .58, OLIVE_D, OLIVE), (.9, .97, .58, .26, STEEL, STEEL_L), (.97, 1, .26, .12, STEEL_L, None))]
    COPPER_, CASE, CASE_L, CASE_D = rgb(190, 96, 58), rgb(168, 118, 56), rgb(204, 156, 84), rgb(112, 76, 42)
    for x, y, r, h in ((-2.2, -6.0, 1.15, 12.4), (2.2, -6.0, 1.15, 12.4), (0, -6.6, 1.3, 15.2), (-4.4, -5.1, .95, 9.4), (4.4, -5.1, .95, 9.4)): shell((x, y, .3), r, h)
    def crate(c, s, rot, col=OLIVE, mark=True):
        m = T(c) @ R(0, 0, rot); hull([m @ V((a * s[0] / 2, b * s[1] / 2, d * s[2] / 2)) for a in (-1, 1) for b in (-1, 1) for d in (-1, 1)], col, .06, None, OLIVE_L)
        for a in (-1, 1): hull([m @ V((a * s[0] * .36 + k, q * (s[1] / 2 + .07), d * (s[2] / 2 + .07))) for k in (-.18, .18) for q in (-1, 1) for d in (-1, 1)], OLIVE_D, .03)
        if mark: [hull([m @ V((k * .5 + q, s[1] / 2 + y, z)) for q in (-.13, .13) for y in (.02, .08) for z in (-.35, .2)] + [m @ V((k * .5, s[1] / 2 + y, .5)) for y in (.02, .08)], YELL, 0) for k in (-1, 0, 1)]
    crate((-5.1, 2.9, 1.1), (3.0, 2.0, 1.6), 24); crate((-5.0, 2.7, 2.6), (2.4, 1.7, 1.4), 8); crate((5.3, 2.5, 1.1), (2.8, 2.1, 1.6), -20)
    for i, x in enumerate((-.6, .1, .8)): shell((5.3 + x, 2.3 - x * .36, 1.95), .34, 1.9 + (i % 2) * .15)
    for i in range(17):                                                                                      # a belt of rounds looped over the front
        t = (i - 8) / 8; x = t * 4.3; y = 5.45 - abs(t) ** 2 * 1.9; z = 1.0 + abs(t) ** 1.7 * 1.9 if 0 else 2.5 - .62 * math.cos(t * math.pi * 2.0) * .6 - .2; m = T((x, y + .1, z)) @ R(0, 0, -t * 42); cyl(-.55, .25, .17, .17, GOLD, 8, GOLD_L, bev=.01, m=m); cyl(.25, .68, .16, .04, COPPER_, 8, None, bev=.01, m=m); box(m @ V((0, -.02, -.1)), (.5, .3, .22), STEEL_D, .02, (0, 0, -t * 42))
    for s in (-1, 1): bar((s * 5.3, -2.2, 2.2), (s * 5.3, -2.2, 9.3), .4, .4, STEEL_D, .05); box((s * 5.3, -2.0, 9.6), (1.5, 1.0, 1.0), STEEL, .1); glow([(s * 5.3 + a, -1.48 + y, 9.6 + b) for a in (-.55, .55) for b in (-.32, .32) for y in (0, .12)], LIME_)

def warlock():
    """A stair of enormous books, under a broken ring."""
    plinth()
    def book(c, s, rot, cov, cov_l, m0=None, clasp=True):
        m = (m0 or Matrix.Identity(4)) @ T(c) @ R(0, 0, rot); w, d, h = [k / 2 for k in s]; P = lambda *q: m @ V(q)
        for z in (-h, h - .22): hull([P(a * w, b * d, z + k) for a in (-1, 1) for b in (-1, 1) for k in (0, .22)], cov, .06, None, cov_l)
        hull([P(-w + a, b * d, k) for a in (-.12, .22) for b in (-1, 1) for k in (-h, h)], cov, .08, None, cov_l); hull([P(a, b * (d - .3), k * (h - .2)) for a in (-w + .2, w - .3) for b in (-1, 1) for k in (-1, 1)], PAPER, .03)
        for i in range(3): hull([P(a, b * (d - .26), (-.5 + i * .5) * h * 1.1 + k) for a in (-w + .2, w - .26) for b in (-1, 1) for k in (0, .07)], rgb(196, 170, 124), 0)
        for a in (-1, 1):
            for b in (-1, 1): hull([P(a * w + (0 if k else -a * 1.0), b * d + (-b * 1.0 if k == 1 else 0), h + z) for k in (0, 1, 2) for z in (-.1, .08)] , GOLD, .02)
        if clasp: [hull([P(x + k, d - .1 + y, z) for k in (-.35, .35) for y in (0, .25) for z in (-h - .03, h + .03)], GOLD, .03, None, GOLD_L) for x in (-w * .1, w * .6)]
    book((0, 0, .95), (11.4, 9.6, 1.25), 4, PURPLE_D, PURPLE); book((.1, -.3, 2.0), (9.6, 8.0, .95), -9, NIGHT, NIGHT_L); book((0, -.4, 2.9), (8.2, 6.9, .8), 3, PURPLE, PURPLE_L, clasp=False)
    hoop(2.55, 2.75, 3.28, 3.36, VIOLET, 24, (0, -.4), gl=True, bev=0); hoop(1.85, 1.95, 3.28, 3.36, VIOLET, 20, (0, -.4), gl=True, bev=0)
    for i in range(7): a = tau * i / 7; q = tau * (i + 3) / 7; on("Glow"); bar((math.sin(a) * 1.85, -.4 + math.cos(a) * 1.85, 3.32), (math.sin(q) * 1.85, -.4 + math.cos(q) * 1.85, 3.32), .1, .06, VIOLET, 0, (0, 0, 1)); on()
    # the ring, in stones that have come apart and stayed up
    o = V((0, -5.0, 9.8))
    for i in range(14):
        a = math.radians(-152 + 304 * i / 13); w = math.radians(9.6); off = (.0, .35, -.1, .25)[i % 4] * (1 if i not in (4, 9) else 2.4); d = V((math.sin(a), 0, math.cos(a))); m = T(o + d * off) @ R(rnd.uniform(-4, 4), 0, rnd.uniform(-4, 4))
        hull([m @ V((math.sin(q) * r, y, math.cos(q) * r)) for q in (a - w, a + w) for r in (5.5, 7.1) for y in (-.65, .65)], STONE, .12, None, STONE_L); c = m @ (d * 6.3)
        if i % 2: glow([c + d * u * .5 + V((d.z, 0, -d.x)) * s * .28 * (1 - abs(u)) + V((0, .66 + y, 0)) for u in (-1, 0, 1) for s in (-1, 1) for y in (0, .08)], VIOLET)
    for s in (-1, 1): hull([(s * x, y, z) for x in (2.0, 5.3) for y in (-6.4, -3.7) for z in (.3, 1.8)] + [(s * x, y, 3.4) for x in (2.6, 4.7) for y in (-5.9, -4.1)], STONE_D, .15, None, STONE)
    def crystal(c, h, r, tilt): m = T(c) @ R(*tilt); glow([m @ V((math.sin(tau * i / 6) * r, math.cos(tau * i / 6) * r, z)) for i in range(6) for z in (-h * .2, h * .25)] + [m @ V((0, 0, h * .55)), m @ V((0, 0, -h * .45))], VIOLET)
    crystal((0, -5, 18.4), 2.6, .6, (0, 8, 0)); crystal((-6.6, -1.9, 1.5), 3.6, .6, (0, -16, 0)); crystal((-5.9, -2.9, 1.1), 2.3, .45, (14, 12, 0)); crystal((6.5, -2.4, 1.2), 2.8, .5, (0, 15, 0))
    def openbook(c, rot, s=1.0):
        m = T(c) @ R(*rot)
        for k in (-1, 1): hull([m @ V((k * x * s, y * s, z * s)) for x, z in ((0, -.1), (0, .05), (1.5, .32), (1.5, .48)) for y in (-1, 1)], PURPLE, .04); hull([m @ V((k * x * s, y * s, z * s)) for x, z in ((0, .05), (.3, .34), (1.35, .48), (1.35, .58), (.5, .5)) for y in (-.88, .88)], PAPER, .03); [glow([m @ V((k * x * s, (-.6 + i * .3 + y) * s, (.55 + (x - .5) * .09) * s)) for x in (.45, 1.15) for y in (0, .07)] + [m @ V((k * .8 * s, (-.6 + i * .3) * s, .62 * s))], VIOLET) for i in range(4)]
    openbook((-4.9, .6, 8.4), (52, 10, 24), 1.1); openbook((5.1, .3, 7.0), (46, -12, -28), .95)
    for x, y, h in ((4.9, 3.4, 1.5), (5.4, 2.6, .9), (4.3, 4.1, .7), (-5.1, 3.5, 1.1), (-4.5, 4.2, .7), (-5.6, 2.7, 1.7)): z = .45 if abs(x) > 5.2 else 1.55; cyl(z, z + h, .3, .26, CREAM, 8, WHITE, (x, y), .05); flame((x, y, z + h), .3, VIOLET, rgb(255, 214, 255))

def bloodknight():
    """A vampire's crypt, and its window."""
    plinth(); cyl(.3, 1.2, 6.2, 6.1, BLACK, 8, BLACK_L, bev=.1); cyl(1.15, 2.0, 5.2, 5.1, BLACK_D, 8, BLACK, bev=.1); cyl(1.95, 2.7, 4.3, 4.2, BLACK, 8, BLACK_L, bev=.1)
    for y0, y1, z in ((3.6, 4.5, 2.78), (4.5, 5.35, 2.07), (5.35, 6.7, 1.27)): hull([(x, y, z + k) for x in (-1.5, 1.5) for y in (y0 - .6, y1) for k in (-.05, .06)], WINE, .02, None, WINE_L); hull([(x, y1 + k, q) for x in (-1.5, 1.5) for k in (-.04, .09) for q in (z - .78, z + .06)], WINE, .02)
    for s in (-1, 1): [hull([(s * (1.5 + a), y, z + k) for a in (0, .2) for y in (y0 - .6, y1 + .05) for k in (-.05, .1)], GOLD, .01) for y0, y1, z in ((3.6, 4.5, 2.78), (4.5, 5.35, 2.07), (5.35, 6.7, 1.27))]
    # a pointed arch, its window lit from behind
    def arc(s, r, t, n=7): return [V((s * (4.0 - math.cos(a) * 8.0 + 0) * 1.0, 0, 9.0 + math.sin(a) * 8.0)) for a in [math.radians(60) * i / n for i in range(n + 1)]] if 0 else [V((s * (4.3 - (8.6 - math.cos(a) * 8.6)), 0, 8.0 + math.sin(a) * 8.6)) for a in [math.radians(60) * i / n for i in range(n + 1)]]
    for s in (-1, 1):
        q = arc(s, 0, 0); box((s * 4.9, -4.7, 5.2), (1.5, 1.7, 9.8), BLACK, .14, (0, 0, 0), BLACK_L); box((s * 4.9, -4.5, .9), (2.2, 2.4, 1.5), BLACK_D, .14, (0, 0, 0), BLACK); box((s * 4.9, -4.5, 9.0), (2.0, 2.1, .7), BLACK_L, .1)
        for a, b in zip(q, q[1:]): d = (b - a).normalized(); n = V((s * abs(d.z), 0, abs(d.x))); hull([p + n * k + V((0, y, 0)) + e for p, e in ((a, -d * .04), (b, d * .04)) for k in (-.05, 1.35) for y in (-5.5, -3.9)], BLACK, .1, None, BLACK_L)
        box((s * 4.9, -4.5, 10.2), (1.0, 1.0, 1.9), BLACK_D, .1, taper=(.1, .1))
    for i, (a, b) in enumerate(zip(arc(1, 0, 0), arc(1, 0, 0)[1:])): glow([(k * p.x, y, p.z) for p in (a, b) for k in (-1, 1) for y in (-4.9, -4.75)], RED_HIGH if i > 2 else RED_MID)
    for k in range(4): glow([(x, y, z) for x in (-4.3, 4.3) for y in (-4.9, -4.75) for z in (2.7 + k * 1.33, 4.04 + k * 1.33)], RED_LOW if k < 2 else RED_MID)
    for x in (-2.15, 0, 2.15): h = 15.2 if x == 0 else 12.0; box((x, -4.6, 2.5 + h / 2 - 1.25), (.3, .35, h - 1.9), BLACK_D, .03)
    for x, z in ((-2.15, 11), (0, 12.3), (2.15, 11), (-2.15, 8), (0, 9.3), (2.15, 8), (-2.15, 5), (0, 6.3), (2.15, 5)):
        for s in (-1, 1): bar((x, -4.6, z + 1.35), (x + s * 2.15, -4.6, z), .17, .25, BLACK_D, 0); bar((x + s * 2.15, -4.6, z), (x, -4.6, z - 1.35), .17, .25, BLACK_D, 0) if abs(x + s * 2.15) < 4.4 else None
    # the bat over it
    for s in (-1, 1):
        root = V((s * .9, -3.7, 16.2)); tips = [V((s * 8.6, -4.3, 19.6)), V((s * 8.3, -4.2, 15.6)), V((s * 6.1, -4.0, 13.8)), V((s * 3.7, -3.9, 13.5))]; w = V((s * 4.3, -3.8, 18.8))
        bar(root, w, .55, .5, SILV, .08, (0, 1, 0), .45, .4)
        for p in tips: bar(w, p, .34, .34, SILV, .05, (0, 1, 0), .1, .1)
        for a, b in zip(tips, tips[1:] + [root + V((0, 0, -1.6))]): mid = (a + b) / 2; mid = mid.lerp(w, .2); hull([w + V((0, k, 0)) for k in (-.1, .06)] + [p + V((0, k, 0)) for p in (a.lerp(w, .04), mid) for k in (-.07, .04)], WINE, .02, None, WINE_L); hull([w + V((0, k, 0)) for k in (-.1, .06)] + [p + V((0, k, 0)) for p in (b.lerp(w, .04), mid) for k in (-.07, .04)], WINE, .02, None, WINE_L)
        hull([(s * x, y, z) for x, y, z in ((.1, -3.9, 17.1), (.85, -3.9, 17.0), (.1, -3.3, 17.1), (.7, -3.4, 17.0), (.95, -3.7, 18.5))], SILV, .05, None, SILV_L)
        glow([(s * x, -2.86 + y, z) for x, z in ((.14, 16.25), (.62, 16.55), (.55, 16.2)) for y in (0, .1)], BLOOD)
    hull([(x, y, z) for x, y, z in ((-.95, -3.9, 16.9), (.95, -3.9, 16.9), (-.75, -3.1, 17.0), (.75, -3.1, 17.0), (-1.05, -3.7, 15.9), (1.05, -3.7, 15.9), (-.6, -2.9, 15.7), (.6, -2.9, 15.7), (0, -2.8, 15.1), (0, -3.8, 14.9))], SILV, .1, None, SILV_L)
    for s in (-1, 1):                                                                                       # glass tanks, the same as the one on his chest
        x = s * 5.7; cyl(.3, 1.5, 1.35, 1.2, BLACK_D, 10, BLACK, (x, .6), .1); cyl(5.9, 6.6, 1.15, 1.25, SILV, 10, SILV_L, (x, .6), .08); cyl(6.6, 7.5, .9, .12, SILV, 10, SILV_L, (x, .6), .05); on("Glow"); cyl(1.5, 5.9 - (1.3 if s > 0 else .5), .85, .85, BLOOD, 10, None, (x, .6), .02); on()
        for i in range(5): a = tau * i / 5; bar((x + math.sin(a) * 1.0, .6 + math.cos(a) * 1.0, 1.4), (x + math.sin(a) * 1.0, .6 + math.cos(a) * 1.0, 6), .18, .18, SILV, .03)
        cyl(1.4, 1.75, 1.15, 1.15, SILV, 10, None, (x, .6), .04)
        torn(s * 4.9, 1.7, 8.5, 4.2, -3.66, WINE, WINE_L, 2)
        for q in range(3): X, Y, Z = s * (3.9 + q * .62), 3.0 - q * .5, 2.75 - (q > 0) * .75 + (.3 * q); cyl(Z - .3, Z + 1.1, .2, .17, CREAM, 8, WHITE, (X, Y), .03); flame((X, Y, Z + 1.1), .27, rgb(255, 120, 60), rgb(255, 220, 150))

def jester():
    """A puppet theatre."""
    plinth(); n = 16; cyl(.3, 2.2, 5.6, 5.3, PLUM, n, None, bev=.04)
    for i in range(n):                                                                                       # a drum in diamonds
        a = tau * i / n; m = R(0, 0, -math.degrees(a)) @ T((0, 5.42, 1.27)) @ R(5); w = 5.55 * math.tan(math.pi / n)
        hull([m @ V((x, y, z)) for x, z in ((-w, -.95), (w, -.95), (-w, .95), (w, .95)) for y in (-.05, .07)], PINK if i % 2 else PLUM, .02, None, PINK_L if i % 2 else PLUM_L); hull([m @ V((x, y, z)) for x, z in ((0, .72), (.52, 0), (0, -.72), (-.52, 0)) for y in (.02, .17)], PORC if i % 2 else GOLD, .03)
    cyl(.3, .55, 5.95, 5.95, GOLD, n, None, bev=.05); cyl(2.1, 2.5, 5.7, 5.7, GOLD, n, GOLD_L, bev=.07)
    for i in range(12): a = tau * i / 12; b = tau * (i + 1) / 12; hull([(math.sin(q) * r, math.cos(q) * r, z) for q in (a, b) for r in (.0, 5.0) for z in (2.3, 2.58)], PINK if i % 2 else PLUM_L, .02)
    def bell(c, r): x, y, z = c; cyl(z - r, z - r * .2, r * .55, r, GOLD, 8, None, (x, y), r * .12); cyl(z - r * .2, z + r * .5, r, r * .8, GOLD, 8, GOLD_L, (x, y), r * .12); cyl(z + r * .5, z + r * .95, r * .8, r * .3, GOLD, 8, GOLD_L, (x, y), r * .1); box((x, y, z - r * .25), (r * 2.08, r * 2.08, r * .2), rgb(150, 92, 30), .01)
    for i in range(n):
        if i % 2 == 0: a = tau * (i + .0) / n; bell((math.sin(a) * 5.85, math.cos(a) * 5.85, 1.95), .3)
    for i in range(-3, 4): a = math.radians(i * 13); x, y = math.sin(a) * 5.0, math.cos(a) * 5.0; hull([(x + math.sin(q) * .42, y + math.cos(q) * .3, z) for q in [tau * k / 8 for k in range(8)] for z in (2.5, 2.95)], GOLD, .05); glow([(x + math.sin(q) * .3, y - .1 + math.cos(q) * .22, z) for q in [tau * k / 8 for k in range(8)] for z in (2.9, 3.05)], TEAL_)
    # the theatre
    for s in (-1, 1):
        for k in range(9): z = 2.4 + k * 1.15; cyl(z, z + 1.17, .55, .55, PORC if k % 2 else PINK, 10, None, (s * 5.5, -3.6), .02)
        cyl(12.7, 13.2, .85, .85, GOLD, 10, GOLD_L, (s * 5.5, -3.6)); bell((s * 5.5, -3.6, 14.0), .75)
        for k in range(5):                                                                                   # curtains, caught up at the sides
            x0 = s * (5.0 - k * .72); x1 = s * (5.1 - k * .28); w = .42; c = PINK if k % 2 else PINK_D
            hull([(x0 + a, -3.9 + y, 12.2) for a in (-w, w) for y in (-.2, .24)] + [(x1 + a * .6, -3.7 + y, 6.6) for a in (-w, w) for y in (-.2, .26)], c, .08, None, PINK_L); hull([(x1 + a * .6, -3.7 + y, 6.6) for a in (-w, w) for y in (-.2, .26)] + [(s * (5.3 - k * .5) + a, -3.8 + y, 2.5) for a in (-w, w) for y in (-.2, .26)], c, .08)
        hull([(s * x, y, z) for x in (3.7, 5.5) for y in (-4.1, -3.3) for z in (6.35, 6.85)], GOLD, .08)
    box((0, -4.9, 7.4), (10.6, .3, 10), NIGHT, .02)
    for i in range(13): x = -4.6 + (i * 37 % 92) / 10; z = 5 + (i * 53 % 70) / 10; glow([(x + math.sin(tau * k / 4) * .13, -4.72 + y, z + math.cos(tau * k / 4) * .19) for k in range(4) for y in (0, .05)], TEAL_ if i % 3 == 0 else rgb(255, 226, 150))
    for i in range(8): x = -5.9 + i * 1.475; c, t = ((PINK, PINK_L), (PORC_D, PORC))[i % 2]; hull([(x + k, y, z) for k in (0, 1.475) for y, z in ((-3.2, 11.9), (-3.0, 11.9), (-3.5, 13.0), (-3.3, 13.0))] + [(x + .74, y, 10.9) for y in (-3.15, -2.97)], c, .03, None, t); hull([(x + k, -3.3, 12.9) for k in (0, 1.475)] + [(x + k, -3.5, 12.7) for k in (0, 1.475)] + [((x + .74) * .1 + k, -4.2, 17.6) for k in (-.1, .1)] + [(x + k, -4.9, 12.8) for k in (0, 1.475)], c, .03, None, t); bell((x + .74, -3.05, 10.75), .24)
    bell((0, -4.2, 18.2), .8)
    # the sign over the stage is his own mask
    M = T((0, -3.1, 15.6)) @ R(-4, 0, 0) @ Matrix.Scale(1.15, 4); hull([M @ V((math.sin(tau * i / 12) * 1.55, y, math.cos(tau * i / 12) * 1.75)) for i in range(12) for y in (-.35, .1)] + [M @ V((math.sin(tau * i / 12) * 1.1, .42, math.cos(tau * i / 12) * 1.25)) for i in range(12)], PORC, .05)
    for s in (-1, 1): hull([M @ V((s * .6 + math.sin(tau * i / 8) * .36, y, .4 + math.cos(tau * i / 8) * .42)) for i in range(8) for y in (.3, .5)], PINK if s > 0 else PLUM, .02); glow([M @ V((s * .6 + math.sin(tau * i / 8) * .16, y, .4 + math.cos(tau * i / 8) * .2)) for i in range(8) for y in (.4, .56)], TEAL_); hull([M @ V((s * .6 + a, .42 + y, b)) for a, b in ((-.1, .7), (.1, .7), (0, 1.35)) for y in (-.1, .06)], PINK if s > 0 else PLUM, 0); hull([M @ V((s * x, y, z)) for x, z in ((0, -.62), (0, -.92), (.62, -.5), (.6, -.78), (1.0, -.1)) for y in (.2, .47)], DARK, .01)
    for i in range(7): x = -.72 + i * .24; hull([M @ V((x + a, y, -.72 + abs(x) ** 2 * .25 + b)) for a in (-.1, .1) for b in (-.13, .13) for y in (.3, .53)], PORC, .01)
    # jack in his box, and juggling balls
    m = T((5.7, 2.6, 1.5)) @ R(0, 0, -24); hull([m @ V((a, b, c)) for a in (-1.15, 1.15) for b in (-1.15, 1.15) for c in (-1.1, 1.0)], PLUM, .08, None, PLUM_L); [hull([m @ V((a, 1.1 + y, c)) for a, c in ((0, .75), (.75, 0), (0, -.75), (-.75, 0)) for y in (0, .16)], GOLD, .03), hull([m @ V((a, -1.15 + b * .2, c)) for a in (-1.2, 1.2) for b in (-1, 1) for c in (1.0, 3.0)], PINK, .05, None, PINK_L)]
    for k in range(6): hoop(.36, .56, 2.55 + k * .36, 2.72 + k * .36, STEEL_L, 10, (5.7 + math.sin(k) * .1, 2.6), bev=.02)
    rock((5.75, 2.6, 5.4), (.72, .72, .8), PORC, WHITE, 40, .03); [hull([(5.75 + s * .1, 2.6 + a, 5.9) for a in (-.25, .25)] + [(5.75 + s * .6, 2.6 + a, 5.8) for a in (-.25, .25)] + [(5.75 + s * 1.3, 2.6, 6.5)], c, .05) or bell((5.75 + s * 1.35, 2.6, 6.35), .2) for s, c in ((-1, PINK), (1, PLUM_L))]; [glow([(5.75 + s * .26 + a, 3.28, 5.5 + b) for a, b in ((-.1, 0), (.1, 0), (0, .15), (0, -.15))] + [(5.75 + s * .26, 3.36, 5.5)], TEAL_) for s in (-1, 1)]
    for x, y, z, c, t in ((-5.6, 2.7, 1.15, PINK, PINK_L), (-6.3, 1.5, .95, GOLD, GOLD_L), (-5.3, 1.6, 2.0, TEAL, TEAL_L)): rock((x, y, z), (.75, .75, .75), c, t, 60, .02)

def zealot():
    """A sun altar, higher than the rest."""
    plinth(8.2); H = ((.3, 1.3, 7.1), (1.25, 2.3, 6.2), (2.25, 3.35, 5.3), (3.3, 4.4, 4.4))
    for i, (a, b, r) in enumerate(H): cyl(a, b, r, r - .08, IVORY if i % 2 == 0 else IVORY_L, 16, IVORY_L, bev=.08); hoop(r - .12, r + .1, b - .32, b - .08, GOLD, 32, bev=.03); hoop(r - .62, r - .4, b - .02, b + .05, SUNNY if i == 3 else TURQ, 32, gl=i == 3, bev=0)
    for i in range(12): a = tau * i / 12; w = .11; L = 3.3 if i % 2 == 0 else 2.5; on("Glow"); hull([(math.sin(a + k) * r, math.cos(a + k) * r, z) for k, r in ((-.16, 1.3), (.16, 1.3), (0, L)) for z in (4.38, 4.47)], SUNNY, 0); on()
    hoop(.95, 1.15, 4.38, 4.48, GOLD, 24)
    for s in range(4): z = .35 + s * 1.03; hull([(x, y, q) for x in (-1.9, 1.9) for y in (4.2, 8.6 - s * 1.05) for q in (z - .5, z + .28 + .24)], IVORY_L if s % 2 else IVORY, .07, None, IVORY_L)
    for s in (-1, 1): hull([(s * x, y, z) for x in (1.9, 2.6) for y, z in ((8.9, .2), (8.9, 1.2), (4.3, 4.9), (4.3, .5))], IVORY_D, .1, None, IVORY)
    # melted gold run down the steps
    for a0, ln in ((-62, 2), (-48, 3), (40, 2), (58, 3), (96, 2), (-104, 3), (71, 1)):
        a = math.radians(a0)
        for k in range(ln): _, b, r = H[3 - k]; w = .05 + .012 * k; on("Glow"); hull([(math.sin(a + j) * rr, math.cos(a + j) * rr, z) for j in (-w, w) for rr, z in ((r - .9, b + .03), (r + .07, b + .05), (r + .1, b - .95), (r - .02, b - 1.0))], SUNNY, .03); on()
    # the sun behind him, on two arms of stone
    o = V((0, -5.2, 13.9)); M = T(o) @ STAND_UP @ R(180); hoop(5.0, 5.9, -.45, .45, GOLD, 40, m=M, bev=.1, top=GOLD_L); hoop(4.72, 5.02, -.3, .3, SUNNY, 40, m=M, gl=True, bev=0); hoop(5.28, 5.62, .4, .62, TURQ, 40, m=M, bev=.03)
    for i in range(24):
        a = tau * i / 24; L = (9.4, 7.5, 8.4, 7.5)[i % 4]; w = math.radians(6.2 if i % 2 == 0 else 4.2); p = lambda q, r, y: o + V((math.sin(q) * r, y, math.cos(q) * r))
        if 9 < i < 15: continue
        hull([p(a + k * w, 5.8, y) for k in (-1, 1) for y in (-.18, .18)] + [p(a, 5.9, y) for y in (-.42, .42)] + [p(a, L, 0)], GOLD if i % 2 == 0 else IVORY_L, .03, None, GOLD_L)
        if i % 4 == 0: glow([p(a + k * w * .3, 6.2, y) for k in (-1, 1) for y in (.3, .44)] + [p(a, L * .86, .2), p(a, L * .86, .05)], SUNNY)
    for s in (-1, 1):
        hull([(s * x, y, z) for x, z in ((3.0, .3), (6.4, .3), (3.6, 7.9), (5.6, 9.1)) for y in (-6.2, -4.2)], IVORY, .15, None, IVORY_L); box((s * 4.75, -5.2, 9.1), (2.5, 2.3, .6), GOLD, .1, (0, s * -28, 0)); box((s * 4.55, -4.15, 5.0), (1.0, .2, 4.2), TURQ, .05)
        x = s * 6.6; cyl(.3, 1.4, 1.2, 1.0, IVORY_D, 8, IVORY, (x, 2.6)); cyl(1.4, 4.4, .55, .7, IVORY, 8, IVORY_L, (x, 2.6)); cyl(4.3, 5.4, .8, 1.6, GOLD, 10, GOLD_L, (x, 2.6)); on("Glow"); cyl(5.3, 5.5, 1.35, 1.3, SUNNY, 10, None, (x, 2.6), 0); on(); flame((x, 2.6, 5.3), 1.35, SUNNY, rgb(255, 206, 84))

BUILD = dict(Scout=scout, Sheriff=sheriff, Gunner=gunner, Warlock=warlock, BloodKnight=bloodknight, Jester=jester, Zealot=zealot)

def court():
    """The floor they stand round: two steps down from the grass, and a line of light to each."""
    global cls, here; cls, here = "Court", T((MID[0], -MID[1], 0)); on(); n = 40
    for i in range(n):
        for r0, r1, z, c in ((0, .34, .02, STONE), (.34, .36, .06, STONE_D), (.36, .66, .0, STONE_L), (.66, .7, .1, STONE_D), (.7, 1.03, .04, STONE), (1.03, 1.16, -.02, STONE_D)):
            q = [tau * (i + k) / n + (.5 * tau / n if r0 in (.36, 1.03) else 0) for k in (.012, .988)]; hull([(math.sin(a) * r * RX * 1.02, math.cos(a) * r * RZ * 1.02, h) for a in q for r in (max(r0, .02), r1) for h in (-.8, z + rnd.uniform(-.03, .03))], c, .05)
    hoop(6.5, 6.9, .04, .2, GOLD, 40); hoop(3.0, 3.25, .04, .2, GOLD, 30); cyl(.0, .2, 2.3, 2.2, STONE_L, 8)


def line():
    """From a podium to the middle: its class's light, along the floor."""
    x, z = spot(cls); far = (V((x - MID[0], MID[1] - z, 0))).length; d = (V((MID[0], -MID[1], 0)) - V((x, -z, 0))).normalized(); q = (frame(cls).to_3x3().inverted() @ d).normalized()
    on("Glow"); bar(q * 7.2 + V((0, 0, .12)), q * (far - 7.6) + V((0, 0, .12)), .34, .08, COLOR[cls], 0, (0, 0, 1)); e = q * (far - 5.6); cyl(.05, .18, .9, .9, COLOR[cls], 6, None, (e.x, e.y), 0); on()


def cylinder(r, z, c=(0, 0), z0=0): return ("Cylinder", (c[0], (z0 + z) / 2, -c[1]), (z - z0, r * 2, r * 2))           # lies along x until it is stood up
def block(x, y, z, c=(0, 0), z0=0): return ("Block", (c[0], (z0 + z) / 2, -c[1]), (x, z - z0, y))
SOLIDS = dict(
    Scout=[cylinder(5.2, 4.5), block(4, 2.5, 7, (3.2, -3.2))], Sheriff=[block(11, 8.5, 2.3), block(4.6, 2, 1.2, (0, 5.2)), block(11.4, .9, 12, (0, -4.2)), cylinder(1.1, 3.7, (5.2, 4.4))],
    Gunner=[cylinder(5.6, 2.45), block(10, 2.6, 9, (0, -6)), block(3, 2, 3.2, (-5.1, 2.8)), block(2.8, 2, 2, (5.3, 2.5))], Warlock=[block(11.2, 9.4, 1.6), block(8.6, 7.4, 3.3, (0, -.3)), block(11, 2.4, 3.2, (0, -5))],
    BloodKnight=[cylinder(6.1, 1.2), cylinder(5.1, 2), cylinder(4.2, 2.7), block(12, 1.9, 15, (0, -4.7)), cylinder(1.2, 7, (-5.7, .6)), cylinder(1.2, 7, (5.7, .6))],
    Jester=[cylinder(5.6, 2.55), block(12, 2, 13, (0, -4.1)), block(2.4, 2.4, 4, (5.7, 2.6))],
    Zealot=[cylinder(7.1, 1.3), cylinder(6.2, 2.3), cylinder(5.3, 3.35), cylinder(4.4, 4.4), block(13, 2, 9, (0, -5.2)), cylinder(1.3, 5.4, (-6.6, 2.6)), cylinder(1.3, 5.4, (6.6, 2.6))] + [block(4.6, 1.1, .6 + i * 1.03, (0, 8 - i * 1.05)) for i in range(4)],
)


def floor_solids():
    n, out = 14, []; rx, rz = RX * 1.02 * 1.16, RZ * 1.02 * 1.16
    for i in range(n): a, b = -rz + 2 * rz * i / n, -rz + 2 * rz * (i + 1) / n; out.append(("Block", (0, -1.5, (a + b) / 2), (2 * rx * (1 - (max(abs(a), abs(b)) * .985 / rz) ** 2) ** .5 if max(abs(a), abs(b)) < rz * .999 else rx * .5, 3.06, b - a)))
    return out


def bake(name):
    """Splits long faces once, and shades every corner by what is near it."""
    global cls, here, rnd
    cls, here = name, Matrix.Identity(4); rnd = random.Random(name); g.pieces.clear()
    if name == "Court": court(); here = Matrix.Identity(4); shift = V((MID[0], -MID[1], 0)); [p[3].transform(T(-shift)) for p in g.pieces]
    else: BUILD[name](); line()
    vs, ts = [], []
    for bone, col, top, bm in g.pieces:
        if not bone.endswith("Glow"):
            long = [e for e in bm.edges if e.calc_length() > 3.2]
            if long and name != "Court": bmesh.ops.subdivide_edges(bm, edges=long, cuts=1, use_grid_fill=True)
        bmesh.ops.triangulate(bm, faces=bm.faces); bm.normal_update(); bm.verts.index_update(); n = len(vs); vs += [v.co.copy() for v in bm.verts]; ts += [[n + v.index for v in f.verts] for f in bm.faces]
    if name != "Court": n = len(vs); vs += [V(p) for p in ((-12, -12, 0), (12, -12, 0), (12, 12, 0), (-12, 12, 0))]; ts += [[n, n + 1, n + 2], [n, n + 2, n + 3]]
    tree = BVHTree.FromPolygons(vs, ts); r = random.Random(4); rays = [V((r.gauss(0, 1), r.gauss(0, 1), r.gauss(0, 1))).normalized() for _ in range(22)]; FAR = 2.6; solid, lit = [], {}
    for bone, col, top, bm in g.pieces:
        glows = bone.endswith("Glow"); lay = bm.faces.layers.int["edge"]; zs = [v.co.z for v in bm.verts]; lo, hi = min(zs), max(zs); faces = []
        for f in bm.faces:
            if f.calc_area() < 1e-5: continue
            n = f.normal; c = f.calc_center_median(); cols = []
            for v in f.verts:
                if glows: cols.append((255, 255, 255)); continue
                p = v.co.lerp(c, .12) + n * .03; hit = tot = 0
                for d in rays:
                    k = d.dot(n)
                    if k < 0: d = -d; k = -k
                    tot += k; h = tree.ray_cast(p, d, FAR)
                    if h[0]: hit += k * (1 - (h[3] / FAR) ** 1.2 * .8)
                ao = 1 - hit / tot; base = V(col)
                if top: base = base.lerp(V(top), max(0, (v.co.z - lo) / (hi - lo + 1e-6) - .35) / .65 * (.55 + .45 * max(0, n.z)))
                k = (.4 + .6 * ao ** .9) * (1 + .1 * n.z) * (1.14 if f[lay] else 1); cols.append(tuple(round(255 * max(0, min(1, x * k))) for x in base))
            faces.append(([turned(v.co) for v in f.verts], turned(n), cols))
        if glows: lit.setdefault(tuple(round(x * 255) for x in col), []).extend(faces)
        else: solid.append(faces)
    parts, now = [], []
    for faces in solid:
        if len(now) + len(faces) > MOST: parts.append(now); now = []
        now = now + faces
    parts.append(now); return [("Stone%d" % (i + 1), None, t) for i, t in enumerate(parts)] + [("Glow%d" % (i + 1), c, t) for i, (c, t) in enumerate(lit.items())]


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    try: d = dict(meshes=bake(a[2]), solids=floor_solids() if a[2] == "Court" else [cylinder(8.2 if a[2] == "Zealot" else 7.2, .45)] + SOLIDS[a[2]]); pickle.dump(d, open(os.path.join(a[1], a[2] + ".pickle"), "wb")); print("BAKED", a[2], [(m[0], m[1], len(m[2])) for m in d["meshes"]])
    except Exception: import traceback; traceback.print_exc()
