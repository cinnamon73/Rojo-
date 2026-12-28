"""
The evil moon that hangs over the forest: a real model, not a picture.

    blender -b --python tools/blender_moon.py -- --render FILE.png [--out DIR]

Same axes as the other models: it looks along +Y, Z is up, and the ball has a radius of 1.
A body of flat rock plates with magma between them, two eyes that turn by themselves,
stone brows, a scowl with two tusks, and a piece of the top blown off. The light is
painted into the colours, because in the game it is Neon and takes none.

--out writes Index.luau and BlobNN.luau, in the format of BossMeshData.
"""
import base64, hashlib, math, os, struct, sys

import bmesh, bpy
import numpy as np
from mathutils import Vector

rng = np.random.default_rng(21)
SUN = np.array((-0.42, 0.62, 0.66)); SUN /= np.linalg.norm(SUN)
MAGMA, MAGMA_HOT = np.array((1.0, .30, .02)), np.array((1.0, .72, .12))
parts = {}  # name -> list of (triangles n,3,3 , colours n,3,3)


def unit(v): return v / np.linalg.norm(v, axis=-1, keepdims=True)
def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def add(name, tri, col):
    if col.ndim == 2: col = np.repeat(col[:, None], 3, 1)
    parts.setdefault(name, []).append((tri, np.clip(col, 0, 1)))
def normals(tri): return unit(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]) + 1e-12)
def lit(n):
    """How bright a face is, from the way it looks. Three steps, like the painted enemies."""
    d = np.clip(n @ SUN, 0, 1); return .40 + .72 * d + .14 * np.clip(n[:, 2], -1, 1)


def ball(level):
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=level, radius=1); bm.verts.ensure_lookup_table()
    v = np.array([x.co[:] for x in bm.verts]); f = np.array([[x.index for x in p.verts] for p in bm.faces]); bm.free(); return unit(v), f


def hull(name, points, color, bevel=.02, shade=1.0, tip=None):
    bm = bmesh.new()
    for p in points: bm.verts.new(p)
    r = bmesh.ops.convex_hull(bm, input=bm.verts); bmesh.ops.delete(bm, geom=[x for x in set(r["geom_interior"] + r["geom_unused"]) if isinstance(x, bmesh.types.BMVert)], context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=.03, verts=bm.verts, edges=bm.edges)
    if bevel: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
    bmesh.ops.triangulate(bm, faces=bm.faces); bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    tri = np.array([[v.co[:] for v in f.verts] for f in bm.faces]); bm.free()
    n = normals(tri); col = np.array(color)[None] * (lit(n) * shade)[:, None]
    col = col + (smooth(.15, -.9, n @ SUN) * .5)[:, None] * np.array((.16, .02, .34))  # night in the shadows
    if tip is not None: col = col * tip(tri.mean(1))[:, None]
    add(name, tri, col)


# --- the shell: flat plates of rock over a ball of magma --------------------------
BREAK = unit(np.array((-.50, .55, .72)))
EYES = {"L": (-.335, .115, 1.0), "R": (.345, .135, .92)}  # as you see them: x, z, size
RED, DEEP = np.array((.92, .085, .055)), np.array((.60, .03, .06))


def at(x, z): return np.array((x, math.sqrt(max(1 - x * x - z * z, .01)), z))
def across(d):
    a = unit(np.cross(d, (.0, .0, 1.0) if abs(d[2]) < .9 else (1.0, 0, 0))); return a, np.cross(d, a)


K = 118
i = np.arange(K) + .5; th = np.arccos(1 - 2 * i / K); ph = np.pi * (1 + 5 ** .5) * i
seeds = unit(np.stack([np.cos(ph) * np.sin(th), np.sin(ph) * np.sin(th), np.cos(th)], 1) + rng.normal(0, .10, (K, 3)))
sockets = [unit(at(x, z)) for x, z, _ in EYES.values()]
for d, (_, _, es) in zip(sockets, EYES.values()):
    seeds = seeds[np.arccos(np.clip(seeds @ d, -1, 1)) > .60]
for d, (_, _, es) in zip(sockets, EYES.values()):  # a ring of plates round each eye, so the hole comes out round
    a, b = across(d)
    for q in range(7):
        t = math.tau * (q + .25) / 7; s = d * math.cos(.545 * es) + (a * math.cos(t) + b * math.sin(t)) * math.sin(.545 * es)
        if min(math.acos(min(s @ o, 1)) for o in sockets) > .42 and (np.arccos(np.clip(seeds @ s, -1, 1)) > .17).all(): seeds = np.vstack([seeds, s])
SEEDS = np.vstack([seeds, sockets]); far = np.concatenate([1 + rng.uniform(-.016, .022, len(seeds)), [1, 1]]); tone = rng.uniform(.80, 1.14, len(SEEDS))


def clip(poly, n, d):
    out = []
    for p, q in zip(poly, poly[1:] + poly[:1]):
        a, b = p @ n - d, q @ n - d
        if a <= 0: out.append(p)
        if a * b < 0: out.append(p + (q - p) * (a / (a - b)))
    return out


for k in range(len(seeds)):
    n = SEEDS[k]; a, b = across(n); poly = [n * far[k] + a * x + b * y for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    for j in range(len(SEEDS)):
        if j == k or SEEDS[j] @ n < .15: continue
        seam = unit(SEEDS[j] / far[j] - n / far[k])  # the plane through the middle where the two plates meet
        wide = (.034 if (j * 7 + k * 7 + j * k) % 5 < 2 else .012) if j < len(seeds) else .0
        poly = clip(poly, seam, -wide)
        if len(poly) < 3: break
    if len(poly) < 3: continue
    c = np.mean(poly, 0); away = math.acos(np.clip(unit(c) @ BREAK, -1, 1))
    if away < .43: continue
    color = (RED * (1 - .0) if tone[k] > .92 else RED * .55 + DEEP * .45) * tone[k]
    hull("Rock%d" % (1 + (c[0] > 0)) if c[1] > -.1 else "Back", [tuple(p) for p in poly] + [tuple(c + (p - c) * .93 - n * .20) for p in poly], color, .016, 1.05 + .10 * (away < .62))

# What shows through the gaps, and where the piece is missing.
s, f = ball(5); t = s[f]; m = t.reshape(-1, 3); near = np.arccos(np.clip(m @ BREAK, -1, 1))
hot = np.clip(.35 + .35 * np.sin(m[:, 0] * 9 + 2) * np.cos(m[:, 2] * 8) + smooth(.5, .15, near) * .6, 0, 1)[:, None]
eyes = np.min([np.arccos(np.clip(m @ d, -1, 1)) for d in sockets], 0); dark = smooth(.42, .34, eyes)[:, None]
col = (MAGMA * (1 - hot) + MAGMA_HOT * hot) * (1 - dark) + np.array((.10, .0, .015)) * dark
add("Core", t * .925, col.reshape(-1, 3, 3))
for q in range(17):
    a, b = across(BREAK); w, t = .37 * math.sqrt((q + .5) / 17), q * 2.4; c = unit(BREAK + a * w * math.cos(t) + b * w * math.sin(t)) * (.885 + .13 * (w / .37) ** 2 + rng.uniform(-.02, .02))
    v = unit(rng.normal(0, 1, (11, 3))) * rng.uniform(.8, 1.1, (11, 1)) * rng.uniform(.055, .085); hull("Core", [tuple(c + p) for p in v], DEEP * .8 + RED * .2, .008)

# Craters: a low ring with a dark floor.
for x, z, r in ((-.74, -.13, .105), (.80, -.10, .115), (.16, .70, .135), (.56, .66, .072), (.735, .40, .07), (-.60, -.50, .08), (.66, -.47, .075), (-.87, .20, .07), (.42, .83, .05)):
    d = unit(at(x, z)); a, b = across(d); ring = lambda w, h: [tuple(d * h + (a * math.cos(math.tau * q / 9) + b * math.sin(math.tau * q / 9)) * w * r) for q in range(9)]
    hull("Craters", ring(1.28, .95) + ring(1.0, 1.0 + .022), RED * .98, .008); hull("Craters", ring(.78, .97) + ring(.74, 1.0 + .026), DEEP * .42, 0)

# --- brows, jaw, tusks and loose rocks ---------------------------------------------
BONE = (1.0, .84, .52)
for side, up in ((-1, .0), (1, .055)):
    pts = []
    for x, z, w, y in ((.045, .125, .13, 1.10), (.21, .235, .165, 1.13), (.45, .375, .155, 1.04), (.67, .455, .06, .84)):
        for zz in (-w / 2, w / 2):
            for yy in (-.24, 0): pts.append((side * (x + zz * -.45), y + yy - (.05 if zz > 0 else 0), z + zz + up * (.3 + x * 1.3)))
    hull("BrowL" if side < 0 else "BrowR", pts, DEEP * .95, .022, 1.15)
lip = lambda x: -.425 - .50 * (x - .02) ** 2 + .09 * x
hull("Jaw", [(x, y, lip(x) + dz) for x in (-.43, -.22, .02, .26, .47) for y, dz in ((1.0 - .55 * x * x, .055), (.80 - .5 * x * x, .075), (.80 - .5 * x * x, -.05))], np.array((.20, .02, .0)), 0)  # the dark of the mouth
for lo, hi in ((-.50, -.17), (-.155, .19), (.205, .53)):
    pts = []
    for x in (lo, (lo + hi) / 2, hi):
        y = math.sqrt(max(1 - x * x, .1))
        pts += [(x, y * 1.075, lip(x) - .05), (x, y * .8, lip(x) - .02), (x * .96, y * 1.02, lip(x) - .215 + .10 * x * x), (x * .86, y * .78, lip(x) - .33 + .2 * x * x)]
    hull("Jaw", pts, RED * .92, .022, 1.08)
for x, wide, long, lean in ((-.30, .135, .285, -.045), (.335, .125, .215, .05), (.10, .075, .10, .01)):
    z = lip(x) - .085; y = math.sqrt(1 - x * x) * 1.06; pts = []
    for t, w in ((0, 1), (.4, .92), (.78, .52), (1, .12)):
        for a in range(6):
            q = math.tau * (a + .5) / 6; pts.append((x + lean * t * t + math.cos(q) * wide / 2 * w, y + .05 * math.sin(t * 2.6) - .07 * t + math.sin(q) * wide * .42 * w, z + long * t))
    hull("Tusks", pts, BONE, .012, 1.12, lambda c, z=z, l=long: .62 + .42 * smooth(z + .05, z + l * .6, c[:, 2]))
a, b = across(BREAK)
for n, (up, x, y, size) in enumerate([(1.13, .02, .02, .155), (1.18, -.25, .06, .110), (1.14, .27, .05, .120), (1.38, .08, .10, .088), (1.33, -.14, -.10, .074), (1.18, -.06, .28, .080), (1.52, -.05, .04, .054), (1.43, .28, .03, .052), (1.25, -.38, -.08, .058), (1.62, .13, .0, .036)]):
    c = BREAK * up + a * x + b * y; q = unit(rng.normal(0, 1, (13, 3))) * rng.uniform(.75, 1.1, (13, 1)) * size * np.array((1, .9, .8))
    hull("Bit%d" % (n + 1), [tuple(c + v) for v in q], RED, size * .10, 1.0)
    tri, col = parts["Bit%d" % (n + 1)][-1]; under = smooth(.35, .9, normals(tri) @ -BREAK)[:, None, None]; parts["Bit%d" % (n + 1)][-1] = (tri, col * (1 - under) + MAGMA * under)  # still hot where they broke off

# --- eyes, which turn round their own middles --------------------------------------
PLACE = {}
for name, (ex, ez, es) in EYES.items():
    s, f = ball(6); f = f[s[f].mean(1)[:, 1] > -.1]; R = .232 * es; c = np.array((ex, .725, ez)); PLACE["Eye" + name] = c
    x, y, z = s.T; r = np.hypot(x, z); a = np.arctan2(z, x)
    col = np.empty((len(s), 3)); col[:] = (1.0, .52, .03)
    ray = .5 + .5 * np.sin(a * 17 + np.sin(a * 5) * 2); q = smooth(.62, .12, r + ray * .10)[:, None]; col = col * (1 - q) + np.array((1.0, .95, .35)) * q
    q = smooth(.60, .74, r)[:, None]; col = col * (1 - q) + np.array((.80, .13, .02)) * q
    slit = np.abs(x) - .150 * np.clip(1 - (z / .66) ** 2, 0, 1) ** .8; q = smooth(.018, -.018, slit)[:, None] * (np.abs(z) < .66)[:, None]; col = col * (1 - q) + np.array((.05, 0, .02)) * q
    glint = smooth(.105, .075, np.hypot(x + .24, z - .16))[:, None]; col = col * (1 - glint) + np.array((1, 1, .9)) * glint
    add("Eye" + name, (s * R + c)[f], col[f])

args = sys.argv[sys.argv.index("--") + 1:]
opt = lambda k: args[args.index(k) + 1] if k in args else None
solid = {n: (np.concatenate([t for t, _ in v]), np.concatenate([c for _, c in v])) for n, v in parts.items()}

if opt("--render"):
    bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene
    for n, (tri, col) in solid.items():
        me = bpy.data.meshes.new(n); me.from_pydata(tri.reshape(-1, 3).tolist(), [], np.arange(len(tri) * 3).reshape(-1, 3).tolist())
        at = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER"); lin = np.where(col <= .04045, col / 12.92, ((col + .055) / 1.055) ** 2.4)
        at.data.foreach_set("color", np.concatenate([lin.reshape(-1, 3), np.ones((len(tri) * 3, 1))], 1).astype(np.float32).ravel()); sc.collection.objects.link(bpy.data.objects.new(n, me))
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera = cam; cam.data.angle = .42
    sc.render.engine = "BLENDER_WORKBENCH"; sh = sc.display.shading; sh.light = "FLAT"; sh.color_type = "VERTEX"; sc.view_settings.view_transform = "Standard"
    sc.world = bpy.data.worlds.new("w"); sc.world.color = (.010, .008, .05); sc.render.resolution_x = sc.render.resolution_y = 900
    for k, (yaw, up) in enumerate(((0, -14), (38, -20))):
        d = Vector((math.sin(math.radians(yaw)), math.cos(math.radians(yaw)), math.tan(math.radians(up)))).normalized() * 7.4
        cam.location = d + Vector((0, 0, .12)); cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler(); sc.render.filepath = opt("--render").replace(".png", "%d.png" % k); bpy.ops.render.render(write_still=True)

if opt("--out"):
    out = opt("--out"); blob, rows = bytearray(), []
    for n, (tri, col) in solid.items():
        p = np.stack([tri[..., 0], tri[..., 2], -tri[..., 1]], -1); lo, hi = p.reshape(-1, 3).min(0), p.reshape(-1, 3).max(0); mid = (lo + hi) / 2; u = (hi - lo).max() / 2 / 32000
        nn = normals(p)[:, None].repeat(3, 1)
        v = np.concatenate([np.round((p - mid) / u), np.round(nn * 127), np.round(col * 255)], -1).reshape(-1, 9).astype(int); verts, idx = np.unique(v, axis=0, return_inverse=True); idx = idx.reshape(-1, 3)
        assert len(verts) < 60000 and len(idx) < 20000, (n, len(verts), len(idx))
        data = b"".join(struct.pack("<hhhbbbBBB", *q) for q in verts.tolist()) + idx.astype("<u2").tobytes(); c = PLACE.get(n)
        rows.append('\t{ Name = "%s", At = %d, Vertices = %d, Triangles = %d, Unit = %.12f, Size = Vector3.new(%.6f, %.6f, %.6f), Middle = Vector3.new(%.6f, %.6f, %.6f) },' % (n, len(blob), len(verts), len(idx), u, *((hi - lo)), *mid)); blob.extend(data)
    text = base64.b64encode(bytes(blob)).decode().rstrip("="); size = 180000; pieces = [text[k:k + size] for k in range(0, len(text), size)]
    for k, t in enumerate(pieces): open(os.path.join(out, "Blob%02d.luau" % (k + 1)), "w").write('return "%s"\n' % t)
    open(os.path.join(out, "Index.luau"), "w").write("return { Chunks = %d, Meshes = {\n%s\n} }\n" % (len(pieces), "\n".join(rows)))
print("tris", {n: len(t) for n, (t, _) in solid.items()}); open(opt("--render").replace(".png", ".done"), "w").write("ok")
