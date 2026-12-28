"""Low-poly people with painted textures, PS2 style. x = his right, y = forward, z = up, studs, about 6 tall."""
import bpy, bmesh, math, os, sys
import numpy as np
from mathutils import Vector as V, Matrix, Euler
from mathutils.bvhtree import BVHTree
HERE = os.path.dirname(os.path.abspath(__file__)); TAU = math.tau; rad = math.radians
A = lambda *c: np.array(c, float) / 255
def R(x=0, y=0, z=0): return Euler((rad(x), rad(y), rad(z)), 'XYZ').to_matrix().to_4x4()
TR = Matrix.Translation

# ---------------------------------------------------------------- skeleton: Roblox's fifteen
BONES = {'LowerTorso': (None, (0, 0, 3.05), (0, 0, 3.6)), 'UpperTorso': ('LowerTorso', (0, 0, 3.6), (0, 0, 4.95)), 'Head': ('UpperTorso', (0, .0, 5.08), (0, .05, 6.0))}
for s, n in ((-1, 'Left'), (1, 'Right')):
    BONES.update({n + 'UpperArm': ('UpperTorso', (s * .60, -.01, 4.72), (s * .86, -.03, 3.8)), n + 'LowerArm': (n + 'UpperArm', (s * .86, -.03, 3.8), (s * 1.0, .08, 2.98)), n + 'Hand': (n + 'LowerArm', (s * 1.0, .08, 2.98), (s * 1.06, .14, 2.5)),
                  n + 'UpperLeg': ('LowerTorso', (s * .28, 0, 3.05), (s * .36, .04, 1.68)), n + 'LowerLeg': (n + 'UpperLeg', (s * .36, .04, 1.68), (s * .38, -.05, .36)), n + 'Foot': (n + 'LowerLeg', (s * .38, -.05, .36), (s * .38, .5, .08))})
SIDES = ((-1, 'Left'), (1, 'Right'))

# ---------------------------------------------------------------- geometry
class Piece:
    def __init__(s, v, f, paint, bones, smooth=True, density=1.0, glow=False): s.v, s.f, s.paint, s.bones, s.smooth, s.density, s.glow = [V(p) for p in v], f, paint, bones, smooth, density, glow
pieces = []
def add(*a, **k): p = Piece(*a, **k); pieces.append(p); return p


def ring(c, t, rx, rf, rb, n, p=2.0, turn=0.0, side=(1, 0, 0)):
    t = V(t).normalized(); s = V(side); s = (s - t * s.dot(t)).normalized(); f = t.cross(s)
    if f.y < -.2 or (abs(f.y) <= .2 and f.z < 0): f = -f
    out = []
    for i in range(n):
        a = TAU * (i + turn) / n; ca, sa = math.sin(a), math.cos(a); q = (abs(ca) ** p + abs(sa) ** p) ** (-1 / p); out.append(V(c) + s * ca * q * rx + f * sa * q * (rf if sa > 0 else rb))
    return out


def loft(sec, paint, bones, n=10, p=2.0, turn=0.0, side=(1, 0, 0), **k):
    """sec: (centre, rx, front[, back])."""
    cs = [V(s[0]) for s in sec]; v, f = [], []
    for i, s in enumerate(sec): t = cs[min(i + 1, len(cs) - 1)] - cs[max(i - 1, 0)]; v += ring(cs[i], t, s[1], s[2], s[3] if len(s) > 3 else s[2], n, p, turn, side)
    for i in range(len(sec) - 1):
        for j in range(n): f.append((i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j))
    f += [tuple(range(n)), tuple(range((len(sec) - 1) * n, len(sec) * n))]; return add(v, f, paint, bones, **k)


def sheet(rows, paint, bones, thick=.035, inner=None, away=None, **k):
    """A grid of points given a thickness. `away` is a point (or function) the inside faces."""
    m, n = len(rows), len(rows[0]); P = [[V(p) for p in r] for r in rows]; N = [[None] * n for _ in range(m)]
    for i in range(m):
        for j in range(n):
            a = P[min(i + 1, m - 1)][j] - P[max(i - 1, 0)][j]; b = P[i][min(j + 1, n - 1)] - P[i][max(j - 1, 0)]; q = a.cross(b); q = q.normalized() if q.length > 1e-9 else V((0, 0, 1)); c = away(P[i][j]) if callable(away) else V(away or (0, 0, P[i][j].z)); N[i][j] = q if q.dot(P[i][j] - c) > 0 else -q
    v = [P[i][j] for i in range(m) for j in range(n)] + [P[i][j] - N[i][j] * thick for i in range(m) for j in range(n)]; o = m * n; id = lambda i, j: i * n + j
    outf = [(id(i, j), id(i, j + 1), id(i + 1, j + 1), id(i + 1, j)) for i in range(m - 1) for j in range(n - 1)]; inf = [tuple(q + o for q in f[::-1]) for f in outf]
    edge = [(id(i, j), id(i + 1, j), id(i + 1, j) + o, id(i, j) + o) for i in range(m - 1) for j in (0, n - 1)] + [(id(i, j), id(i, j + 1), id(i, j + 1) + o, id(i, j) + o) for i in (0, m - 1) for j in range(n - 1)]
    pc = add(v, outf + edge + inf, paint, bones, **k); pc.inner = inner; pc.nout = len(outf) + len(edge); return pc


def wrap(rows, paint, bones, n=18, jag=None, **k):
    """Cloth round the body, open at the front. rows: (z, rx, front, back, half opening in degrees[, cy[, cx]])."""
    g = []
    for i, r in enumerate(rows):
        z, rx, rf, rb, op = r[:5]; cy = r[5] if len(r) > 5 else 0; l = []
        for j in range(n + 1):
            a = rad(op + (360 - 2 * op) * j / n); l.append((math.sin(a) * rx, cy + math.cos(a) * (rf if math.cos(a) > 0 else rb), z + (jag(i, j, a) if jag else 0)))
        g.append(l)
    return sheet(g, paint, bones, away=lambda p: V((0, 0, p.z)), **k)


def tube(pts, r, paint, bones, n=6, **k):
    r = r if isinstance(r, (list, tuple)) else [r] * len(pts); return loft([(p, q, q) for p, q in zip(pts, r)], paint, bones, n=n, side=k.pop('side', (.3, .9, .1)), **k)


def block(c, s, paint, bones, M=None, taper=1.0, **k):
    x, y, z = [q / 2 for q in s]; M = TR(c) @ (M or Matrix.Identity(4)); v = [M @ V((a * x * (taper if d > 0 else 1), b * y * (taper if d > 0 else 1), d * z)) for d in (-1, 1) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    return add(v, [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], paint, bones, smooth=False, **k)


# ---------------------------------------------------------------- the head: a sculpted form, sampled on a tidy grid
CHIN = V((0, .06, 5.09))
def smin(a, b, k): h = np.clip(.5 + .5 * (b - a) / k, 0, 1); return b * (1 - h) + a * h - k * h * (1 - h)
def ell(p, c, r): q = (p - np.array(c)) / np.array(r); l = np.linalg.norm(q, axis=-1); g = np.linalg.norm(q / np.array(r), axis=-1) + 1e-9; return l * (l - 1) / g
def cap(p, a, b, ra, rb): a, b = np.array(a), np.array(b); d = b - a; t = np.clip(((p - a) @ d) / (d @ d), 0, 1); return np.linalg.norm(p - a - t[..., None] * d, axis=-1) - (ra + (rb - ra) * t)


def headform(jaw=1.0, gaunt=0.0, nose=1.0, brow=1.0):
    def f(p):
        p = p.copy(); p[..., 0] = np.abs(p[..., 0]); d = ell(p, (0, -.05, .575), (.292, .365, .295)); d = smin(d, ell(p, (0, .08, .36), (.235, .265, .33)), .07); d = smin(d, ell(p, (0, .09, .15), (.2 * jaw, .215, .13)), .07); d = smin(d, cap(p, (0, .275, .055), (.05 * jaw, .265, .06), .062, .055), .06)
        d = smin(d, cap(p, (.17 * jaw, -.02, .2), (.08 * jaw, .2, .07), .07, .06), .06); d = smin(d, cap(p, (.0, .318, .485), (.17, .255, .485), .036 * brow, .03), .045); d = smin(d, cap(p, (.165, .235, .335), (.235, .06, .37), .062, .045), .05)
        d = -smin(-d, np.linalg.norm(p - np.array((.112, .405, .415)), axis=-1) - .088, .035); d = -smin(-d, np.linalg.norm(p - np.array((.2, .34, .2)), axis=-1) - (.10 + .05 * gaunt), .06)
        d = smin(d, cap(p, (0, .318, .46), (0, .425 + .02 * (nose - 1), .315), .026, .04 * nose), .022); d = smin(d, np.linalg.norm(p - np.array((.04 * nose, .375, .295)), axis=-1) - .032 * nose, .018); d = smin(d, cap(p, (0, .335, .2), (.06, .32, .195), .027, .016), .03); return d
    return f


ANG = [0, 7, 15, 24, 35, 48, 64, 84, 106, 132, 158]; ANG = [-a for a in ANG[:0:-1]] + ANG + [180]
ROWS = [-.005, .03, .075, .125, .16, .195, .225, .265, .3, .345, .385, .42, .455, .5, .56, .64, .73, .81, .855]
def project(form, ang, rows, grow=0.0):
    P = []
    for z in rows:
        for a in ang:
            t = np.linspace(.62, .0, 400); d = np.array((math.sin(rad(a)), math.cos(rad(a)))); y0 = .02 - .05 * max(0, z - .5) * 2; q = np.stack([d[0] * t, y0 + d[1] * t, np.full_like(t, z)], -1); hit = np.nonzero(form(q) < grow)[0]; k = t[hit[0]] if len(hit) else .02; P.append(CHIN + V((d[0] * k, y0 + d[1] * k, z)))
    return P
def head(form, paint, **k):
    P = project(form, ANG, ROWS); n = len(ANG); f = [(i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j) for i in range(len(ROWS) - 1) for j in range(n)] + [tuple(range(n)), tuple(range((len(ROWS) - 1) * n, len(ROWS) * n))]; add(P, f, paint, ['Head'], density=2.6, **k)
    for s in (-1, 1): e = CHIN + V((s * .275, -.03, .37)); loft([(e + V((s * -.02, .03, 0)), .02, .05, .05), (e + V((s * .03, .0, .01)), .03, .075, .07), (e + V((s * .06, -.03, .02)), .012, .05, .06)], paint, ['Head'], n=6, side=(0, 1, 0), density=2)
def scalp(form, paint, grow, line, rows=(.18, .27, .36, .45, .53, .6, .69, .78, .86, .9), **k):
    """Hair: the head again, a little bigger. line(z) = angle from the front where it starts."""
    g = []
    for z in rows: a0 = line(z); an = [a0 + (360 - 2 * a0) * j / 16 for j in range(17)]; g.append(project(lambda q: form(q), an, [min(z, .85)], grow * (1 if z < .86 else .6))); g[-1] = [p + V((0, 0, max(0, z - .85))) for p in g[-1]] if z < .88 else [p.lerp(CHIN + V((0, -.03, .9)), .62) for p in g[-1]]
    sheet(g, paint, ['Head'], thick=.03, away=lambda p: CHIN + V((0, 0, .45)), density=2, **k)


def hand(s, n, paint, glove=True, grip=.9):
    """Closed round something, thumb over."""
    w = V((s * 1.0, .08, 2.98)); d = V((s * .07, .06, -.48)).normalized(); f = V((0, 1, .12)); f = (f - d * f.dot(d)).normalized(); o = d.cross(f) * (1 if d.cross(f).x * s > 0 else -1)
    loft([(w - d * .04, .085, .1), (w + d * .1, .075, .125), (w + d * .26, .08, .155), (w + d * .32, .06, .14)], paint, [n + 'Hand'], n=8, p=2.6, density=1.6)
    for i in range(4):
        b = w + d * (.3 - .01 * abs(i - 1)) + f * (.115 - i * .075); p = [b, b + d * .13 + o * -.01, b + d * .19 - o * .09, b + d * .1 - o * .17]; tube(p, [.042, .042, .038, .03], paint, [n + 'Hand'], n=5, density=1.6)
    b = w + d * .1 + f * .1; tube([b, b + f * .1 + d * .08 - o * .04, b + f * .09 + d * .18 - o * .11], [.05, .045, .034], paint, [n + 'Hand'], n=5, density=1.6)


# ---------------------------------------------------------------- paint
def h3(i, seed): i = i.astype(np.int64); q = (i[..., 0] * 374761393 + i[..., 1] * 668265263 + i[..., 2] * 2147483647 + seed * 1274126177) & 0xffffffff; q = ((q ^ (q >> 13)) * 1274126177) & 0xffffffff; return ((q ^ (q >> 16)) & 0xffff) / 65535.0
def noise(P, f, seed=0):
    q = P * np.array(f, float); i = np.floor(q); t = q - i; t = t * t * (3 - 2 * t); r = 0
    for a in (0, 1):
        for b in (0, 1):
            for c in (0, 1): r = r + h3(i + np.array((a, b, c)), seed) * (t[..., 0] if a else 1 - t[..., 0]) * (t[..., 1] if b else 1 - t[..., 1]) * (t[..., 2] if c else 1 - t[..., 2])
    return r
def fbm(P, f, seed=0): f = np.array(f, float) * np.ones(3); return .55 * noise(P, f, seed) + .3 * noise(P, f * 2.1, seed + 7) + .15 * noise(P, f * 4.3, seed + 13)
def mix(a, b, t): t = np.clip(t, 0, 1)[..., None]; return a * (1 - t) + b * t
def step(x, a, b): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def band(x, c, w, soft=.01): return 1 - step(np.abs(x - c), w, w + soft)


def cloth(col, worn=.5, folds=(7, 7, 1.6), depth=.5, seed=1, hem=None, seam=None):
    """Woven stuff: long folds, blotches, a pale worn hem."""
    col = np.array(col)
    def f(P, N):
        k = fbm(P, folds, seed); r = 1 - np.abs(2 * k - 1); c = col * (1 + depth * 1.5 * (r - .62))[:, None]; b = fbm(P, 3.2, seed + 3); c = mix(c, c * np.array((.72, .74, .86)), step(b, .5, .75) * .6); c = mix(c, c * 1.25 + .02, step(fbm(P, (16, 16, 5), seed + 5), .6, .8) * worn)
        if hem is not None: z = P[:, 2]; c = mix(c, c * 1.5 + .03, band(z, hem + .035, .02) * .5); c = mix(c, c * .5, band(z, hem + .085, .008) * .7)
        if seam: c = mix(c, c * .5, seam(P))
        return c
    return f
def leather(col, seed=1, worn=.6):
    col = np.array(col)
    def f(P, N): c = col * (.78 + .44 * fbm(P, (6, 6, 4), seed))[:, None]; c = mix(c, c * 1.55 + .03, step(fbm(P, (11, 11, 9), seed + 2), .58, .76) * worn); return mix(c, c * .55, step(fbm(P, (22, 22, 7), seed + 4), .66, .74) * .6)
    return f
def metal(col, seed=1, rust=.35):
    col = np.array(col)
    def f(P, N): g = .62 + .55 * np.clip(N[:, 2] * .5 + N[:, 1] * .35 + .25, 0, 1) + .22 * np.sin(P[:, 2] * 9 + N[:, 0] * 5); c = col * (g * (.82 + .3 * fbm(P, 7, seed)))[:, None]; c = mix(c, np.array(A(104, 62, 38)) * .8, step(fbm(P, 5, seed + 5), .56, .74) * rust); return mix(c, c * 1.7 + .06, step(fbm(P, (20, 20, 14), seed + 8), .7, .78) * .6)
    return f
def flat(col, amt=.25, seed=1): col = np.array(col); return lambda P, N: col * (1 - amt / 2 + amt * fbm(P, 9, seed))[:, None]


def skin(col, eye=A(90, 110, 120), brow=A(50, 34, 26), age=0.0, stubble=0.0, lips=A(140, 78, 66), look=0.0, browtilt=.0, lid=.0, scar=False, paint_eyes=True):
    """A face, painted on by position."""
    col = np.array(col)
    def f(P, N):
        q = P - np.array(CHIN); x, y, z = q.T; ax = np.abs(x); front = step(y, .1, .2); c = col * (.9 + .22 * fbm(P, 8, 3))[:, None]
        c = mix(c, c * np.array((1.08, .74, .66)), front * (band(z, .3, .05, .06) * step(ax, .05, .12) * .5 + np.exp(-((ax / .06) ** 2 + ((z - .3) / .05) ** 2)) * .6)); c = mix(c, c * np.array((.62, .52, .56)), front * np.exp(-(((ax - .11) / .075) ** 2 + ((z - .415) / .05) ** 2)) * .8)                       # flush, sockets
        c = mix(c, c * .6, front * step(ax, .1, .2) * band(z, .22, .07, .08) * (.35 + .4 * age)); c = mix(c, c * 1.18 + .02, front * np.exp(-((ax / .025) ** 2 + ((z - .37) / .09) ** 2)) * .8); c = mix(c, c * 1.14, front * band(z, .57, .05, .06) * step(-ax, -.2, -.05) * .6)
        if age: c = mix(c, c * .62, front * age * .7 * np.clip(band(z, .6 + .02 * np.cos(ax * 14), .005, .008) + band(z, .55 + .015 * np.cos(ax * 14), .005, .008) + band(ax - (z - .29) * -.7, .085, .003, .012) * step(-z, -.31, -.27) * step(z, .16, .2) + band(z, .372 - ax * .1, .002, .01) * step(ax, .06, .08) * step(-ax, -.16, -.14) * .7, 0, 1))
        if stubble: c = mix(c, brow * 1.1, front * stubble * (step(-z, -.27, -.17) * (.5 + .5 * noise(P, 60, 9))) * step(.0 + np.abs(z - .195) + ax * .1, .012, .03))
        c = mix(c, lips * (.9 + .3 * step(-z, -.19, -.17))[:, None], front * band(z, .192, .021, .008) * step(-ax, -.085, -.06)); c = mix(c, lips * .3, front * band(z, .195 + .012 * (ax / .08) ** 2, .005, .004) * step(-ax, -.095, -.08)); c = mix(c, c * .45, front * np.exp(-(((ax - .03) / .014) ** 2 + ((z - .278) / .01) ** 2)))
        if paint_eyes:
            ez = z - .415; ex = ax - .108; op = .024 * (1 - lid) * np.sqrt(np.clip(1 - (ex / .052) ** 2, 0, 1)); E = front * (np.abs(ez) < op) * (np.abs(ex) < .052); c = mix(c, A(206, 200, 188), E); ix = (x * np.sign(x) - .108) - look * np.sign(x) * .02; I = E * (ix ** 2 + (ez - .003) ** 2 < .0205 ** 2); c = mix(c, eye, I); c = mix(c, A(12, 10, 14), E * (ix ** 2 + (ez - .003) ** 2 < .0095 ** 2)); c = mix(c, A(250, 246, 236), E * ((ix + .009) ** 2 + (ez - .012) ** 2 < .006 ** 2))
            c = mix(c, A(26, 18, 18), front * (np.abs(ez - op - .004) < .007) * (np.abs(ex) < .06))
            bz = .478 + browtilt * (ax - .11); c = mix(c, brow * (.8 + .5 * noise(P, (60, 60, 20), 4))[:, None], front * band(z, bz, .017, .006) * step(ax, .03, .045) * step(-ax, -.195, -.17))
        if scar: c = mix(c, c * 1.25 + A(40, 6, 6), front * band(x + (z - .4) * .25, .125, .008, .006) * step(z, .28, .3) * step(-z, -.56, -.54))
        return c
    return f


# ---------------------------------------------------------------- build: join, unwrap, paint
TINT = np.array((.34, .27, .36))
def make(name, size=512, seed=0):
    vs, fs, pid, fsm, ins = [], [], [], [], []
    for i, p in enumerate(pieces):
        bm = bmesh.new(); bv = [bm.verts.new(v) for v in p.v]; lay = bm.faces.layers.int.new('i')
        for k, f in enumerate(p.f):
            try: q = bm.faces.new([bv[j] for j in f]); q[lay] = 1 if getattr(p, 'inner', None) and k >= p.nout else 0
            except ValueError: pass
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4]); bm.verts.index_update(); o = len(vs); vs += [v.co.copy() for v in bm.verts]
        for q in bm.faces: fs.append([v.index + o for v in q.verts]); pid.append(i); fsm.append(p.smooth); ins.append(q[lay])
        bm.free()
    me = bpy.data.meshes.new(name); me.from_pydata(vs, [], fs); ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob); at = me.attributes.new('pid', 'INT', 'FACE'); at.data.foreach_set('value', pid); at = me.attributes.new('ins', 'INT', 'FACE'); at.data.foreach_set('value', ins); me.polygons.foreach_set('use_smooth', fsm)
    bpy.ops.object.select_all(action='DESELECT'); bpy.context.view_layer.objects.active = ob; ob.select_set(True); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=rad(66), island_margin=.0, scale_to_bounds=False); bpy.ops.object.mode_set(mode='OBJECT')
    uvl = me.uv_layers.active.data
    for poly in me.polygons:                                                                    # more pixels for faces, then pack again
        d = pieces[pid[poly.index]].density
        for l in poly.loop_indices: uvl[l].uv = uvl[l].uv * d
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.select_all(action='SELECT'); bpy.ops.uv.pack_islands(rotate=False, margin=.003); bpy.ops.object.mode_set(mode='OBJECT'); uvl = me.uv_layers.active.data
    me.calc_loop_triangles(); pos = np.zeros((size, size, 3)); nor = np.zeros((size, size, 3)); idm = np.full((size, size), -1); im_ = np.zeros((size, size), int)
    cn = np.array([c.vector for c in me.corner_normals]); co = np.array([v.co for v in me.vertices]); uv = np.array([u.uv for u in uvl]) * size
    for t in me.loop_triangles:
        l = list(t.loops); a, b, c = uv[l]; x0, y0 = np.floor(np.minimum(np.minimum(a, b), c) - .6).astype(int).clip(0); x1, y1 = np.ceil(np.maximum(np.maximum(a, b), c) + .6).astype(int).clip(0, size); X, Y = np.meshgrid(np.arange(x0, x1) + .5, np.arange(y0, y1) + .5); d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(d) < 1e-9 or not X.size: continue
        w0 = ((b[1] - c[1]) * (X - c[0]) + (c[0] - b[0]) * (Y - c[1])) / d; w1 = ((c[1] - a[1]) * (X - c[0]) + (a[0] - c[0]) * (Y - c[1])) / d; w2 = 1 - w0 - w1; e = .06 + .6 / max(1, math.sqrt(abs(d))); m = (w0 > -e) & (w1 > -e) & (w2 > -e); inside = (w0 >= -1e-6) & (w1 >= -1e-6) & (w2 >= -1e-6)
        sub = idm[y0:y1, x0:x1]; m &= inside | (sub < 0); W = np.stack([w0, w1, w2], -1)[m]; vi = [me.loops[q].vertex_index for q in l]; pos[y0:y1, x0:x1][m] = W @ co[vi]; nor[y0:y1, x0:x1][m] = W @ cn[l]; sub[m] = pid[t.polygon_index]; im_[y0:y1, x0:x1][m] = ins[t.polygon_index]
    nor /= np.linalg.norm(nor, axis=-1, keepdims=True) + 1e-9; img = np.zeros((size, size, 3)); glow = np.zeros((size, size), bool)
    for i, p in enumerate(pieces):
        for k in (0, 1):
            m = (idm == i) & (im_ == k)
            if m.any(): img[m] = (p.inner if k else p.paint)(pos[m], nor[m]); glow |= m & p.glow
    # shadow and top light, painted in
    tree = BVHTree.FromPolygons(vs, fs); rng = np.random.RandomState(3); D = rng.normal(size=(26, 3)); D /= np.linalg.norm(D, axis=1)[:, None]; D = [V(d) for d in D]; ao = np.ones((size, size))
    for y in range(0, size, 2):
        for x in range(0, size, 2):
            q = [(yy, xx) for yy in (y, y + 1) for xx in (x, x + 1) if idm[yy, xx] >= 0]
            if not q: continue
            n = V(nor[q[0]]); o = V(pos[q[0]]) + n * .02; h = t = 0.0
            for d in D:
                k = d.dot(n)
                if k < 0: d = -d; k = -k
                t += k; r = tree.ray_cast(o, d, .8)
                if r[0]: h += k * (1 - r[3] / .8 * .75)
            for c in q: ao[c] = 1 - h / t
    img = np.where(glow[..., None], img, img.mean(-1, keepdims=True) * .2 + img * .8); lit = .80 + .16 * nor[..., 2] + .10 * nor[..., 1] + .05 * nor[..., 0]; low = .82 + .18 * step(pos[..., 2], .2, 3.6); k = np.clip(ao ** 1.15, 0, 1)[..., None]; shaded = img * (TINT + (1 - TINT) * k) * (lit * low)[..., None] * 1.18; img = np.where(glow[..., None], img, shaded)
    img = np.round(np.clip(img, 0, 1) * 40) / 40                                                                        # few enough colours to look hand-picked
    im = bpy.data.images.new(name, size, size); im.pixels.foreach_set(np.concatenate([img, np.ones((size, size, 1))], -1).astype('f').ravel()); im.update()
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; b = nt.nodes['Principled BSDF']; b.inputs['Roughness'].default_value = .82; b.inputs['Specular IOR Level'].default_value = .2; t = nt.nodes.new('ShaderNodeTexImage'); t.image = im; t.interpolation = 'Closest'; nt.links.new(t.outputs[0], b.inputs['Base Color']); me.materials.append(m)
    gp = [i for i, p in enumerate(pieces) if p.glow]
    if gp:
        g = bpy.data.materials.new(name + 'Glow'); g.use_nodes = True; nt = g.node_tree; b = nt.nodes['Principled BSDF']; t = nt.nodes.new('ShaderNodeTexImage'); t.image = im; t.interpolation = 'Closest'; nt.links.new(t.outputs[0], b.inputs['Emission Color']); b.inputs['Base Color'].default_value = (0, 0, 0, 1); b.inputs['Emission Strength'].default_value = 2.2; me.materials.append(g); s = set(gp); me.polygons.foreach_set('material_index', [1 if q in s else 0 for q in pid])
    # skin
    vp = np.zeros(len(vs), int)
    for f, i in zip(fs, pid): vp[f] = i
    names = list(BONES); W = np.zeros((len(vs), len(names)))
    for j, n in enumerate(names): a, b_ = np.array(BONES[n][1]), np.array(BONES[n][2]); d = b_ - a; t = np.clip(((co - a) @ d) / (d @ d), 0, 1); W[:, j] = 1 / (np.linalg.norm(co - a - t[:, None] * d, axis=1) + .02) ** 6
    for i, p in enumerate(pieces): ok = np.array([n in p.bones for n in names]); W[vp == i] *= ok
    W /= W.sum(1, keepdims=True); return ob, names, W, len(me.loop_triangles), img


def worlds(pose):
    M = {}
    def w(b):
        if b not in M: p, at, _ = BONES[b]; M[b] = (w(p) if p else TR(pose.get('Root', (0, 0, 0)))) @ (TR(at) @ R(*pose[b]) @ TR(-V(at)) if b in pose else Matrix.Identity(4))
        return M[b]
    for b in BONES: w(b)
    return M
def pose(ob, names, W, p, root=Matrix.Identity(4)):
    M = worlds(p); co = np.array([(*v.co, 1) for v in ob.data.vertices]); out = np.zeros((len(co), 3))
    for j, n in enumerate(names): out += W[:, j:j + 1] * (co @ np.array(M[n]).T)[:, :3]
    out[:, 2] -= out[:, 2].min(); low = out[:, 2].min(); ob.data.vertices.foreach_set('co', out.astype('f').ravel()); ob.data.update(); ob.matrix_world = root; return M


def hood(paint, inner, deep=.36, k=1.0, drop=0.0, peak=0.0):
    """A hood, from its front rim to the back."""
    g = []
    for sp, (y, rx, rz, zc) in zip((150, 150, 152, 160, 172, 180, 180, 180), ((deep + .03, .285, .40, .43), (deep, .315, .44, .43), (deep - .16, .35, .475, .45), (.0, .365, .49, .455), (-.2, .345, .465, .44 + peak * .4), (-.38, .25, .35, .40 + peak), (-.47 - peak, .11, .16, .37 + peak * 1.3), (-.50 - peak, .004, .006, .36 + peak * 1.4))):
        g.append([CHIN + V((math.sin(rad(t)) * rx * k * (1 if abs(t) < 105 else 1 - (abs(t) - 105) / 150), y + (.05 * math.cos(rad(t)) if y > .15 else 0) - .10 * max(0, -math.cos(rad(t))) * (y > 0), zc + math.cos(rad(t)) * rz * k + (drop if abs(t) < 40 and y > .3 else 0))) for t in [-sp + 2 * sp * j / 16 for j in range(17)]])
    sheet(g, paint, ['Head', 'UpperTorso'], thick=.035, inner=inner, away=lambda p: CHIN + V((0, max(p.y - CHIN.y, -.2), .42)), density=1.4)
def cowl(paint, inner, w=1.0, low=4.5, jag=None, n=16):
    """Cloth lying over the shoulders."""
    rows = [(5.24, .2, .22, .22), (5.1, .25, .27, .26), (4.99, .40 * w, .31, .31), (4.88, .60 * w, .36, .36), (4.68, .755 * w, .42, .40), (low, .79 * w, .47, .45)]
    g = [[(math.sin(TAU * j / n) * r[1], -.02 + math.cos(TAU * j / n) * (r[2] if math.cos(TAU * j / n) > 0 else r[3]), r[0] + (jag(j) if jag and i == len(rows) - 1 else 0)) for j in range(n + 1)] for i, r in enumerate(rows)]
    sheet(g, paint, ['UpperTorso', 'LeftUpperArm', 'RightUpperArm', 'Head'], thick=.04, inner=inner, away=lambda p: V((0, -.02, p.z - .3)), density=1.1)
