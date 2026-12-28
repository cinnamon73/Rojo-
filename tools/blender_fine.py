"""
Finer shapes for bosses. Import it BEFORE any other body: it swaps blender_goblin's
hull and finish for ones that round, subdivide and shade smoothly.

Everything still starts as convex blocks. Soft ones (bone, fur, goo) are subdivided into
curves; anything whose colour is in HARD keeps its planes and gets a rounded edge.
sweep, lathe and ring make shapes blocks cannot.
"""
import bpy, bmesh, math, os, random, sys
import numpy as np
from mathutils import Vector, Matrix, noise
from mathutils.bvhtree import BVHTree
import blender_goblin as g
V = Vector
HARD = {g.STEEL, g.STEEL_D, g.PALE, g.BRASS, g.LEATHER, g.LEATHER_D, g.STRAP, g.TAN}
DETAIL = float(os.environ.get("DETAIL", "1"))  # below 1 is lighter: fewer sides, coarser skins
less = lambda n, low: n if DETAIL >= 1 else max(low, round(n * DETAIL))
KEEP = {}  # colour: noise strength, .05 if not listed


def new():
    bm = bmesh.new(); bm.faces.layers.int.new("edge"); return bm


def add(bm, col, top, level, flat=False, fit=None, m=None):
    bm.transform(g.place @ (m or Matrix.Identity(4))); bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    g.pieces.append((g.bone, col, top, bm, level, flat, fit))


def hull(pts, col, bev=.035, m=None, top=None):
    bm = bmesh.new()
    for p in pts: bm.verts.new(p)
    r = bmesh.ops.convex_hull(bm, input=bm.verts)
    bmesh.ops.delete(bm, geom=list({x for x in r["geom_interior"] + r["geom_unused"] if isinstance(x, bmesh.types.BMVert)}), context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(2), verts=bm.verts, edges=bm.edges)
    c = np.array([v.co for v in bm.verts]); size = np.sort(c.max(0) - c.min(0)); k = (g.place @ (m or Matrix.Identity(4))).to_scale()[0]; size *= k
    if not bev: return add(bm, col, top, 0, True, None, m)
    if col in HARD:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=max(bev, .07 * size[0]), segments=2 if DETAIL >= 1 else 1, profile=.6, affect="EDGES", clamp_overlap=True); level = 0
    else:
        level = 2 if size[2] > .85 else 1 if size[2] > .12 else 0
        if len(bm.verts) >= 14: return add(bm, col, top, max(1, level) if DETAIL >= 1 or size[2] > .6 else 0, False, True, m)                       # round already: subdivide, then back to its old size
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=max(bev, .17 * size[0] / k), segments=1 if level else 2, profile=.5, affect="EDGES", clamp_overlap=True)
    add(bm, col, top, level, False, None, m)


def frames(P):
    T = [(P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized() for i in range(len(P))]
    return T


def sweep(pts, rad, col, n=10, top=None, up=(0, 0, 1), flat=1.0, level=0, m=None, wob=None, sharp=False):
    """A tube along pts. rad is a radius for each. flat squashes it along `up`. sharp gives it a ridge."""
    n = less(n, 5); P = [V(p) for p in pts]; T = frames(P); bm = new(); rings = []; u = V(up)
    for i, (p, t) in enumerate(zip(P, T)):
        u = u - t * u.dot(t); u = u.normalized() if u.length > 1e-4 else t.orthogonal().normalized(); s = t.cross(u)
        if rad[i] < 1e-3: rings.append([bm.verts.new(p)]); continue
        q = []
        for k in range(n):
            a = math.tau * k / n; c, d = math.cos(a), math.sin(a); e = rad[i] * (wob(i, a) if wob else 1)
            if sharp: d = d * (1 - .35 * abs(c))
            q.append(bm.verts.new(p + s * c * e + u * d * e * flat))
        rings.append(q)
    for a, b in zip(rings, rings[1:]):
        for k in range(n):
            j = (k + 1) % n
            if len(a) == 1 and len(b) == 1: continue
            if len(a) == 1: bm.faces.new((a[0], b[j], b[k]))
            elif len(b) == 1: bm.faces.new((a[k], a[j], b[0]))
            else: bm.faces.new((a[k], a[j], b[j], b[k]))
    for q in (rings[0], rings[-1]):
        if len(q) > 1: bm.faces.new(q)
    add(bm, col, top, level, False, None, m)


def lathe(a, b, prof, col, n=14, top=None, m=None, level=0):
    """Turned on a lathe from a to b: prof is (how far along, radius)."""
    a, b = V(a), V(b); sweep([a.lerp(b, t) for t, r in prof], [r for t, r in prof], col, n, top, (.13, .9, .2), 1, level, m)


def ring(m, R0, r, col, n=28, k=8, top=None, tall=1.0, bump=None):
    """A round band lying in m's x-y plane. tall stretches it along z."""
    n, k = less(n, 12), less(k, 5); bm = new(); q = []
    for i in range(n):
        a = math.tau * i / n; e = r * (1 + (bump(a) if bump else 0)); q.append([bm.verts.new((math.cos(a) * (R0 + math.cos(b) * e), math.sin(a) * (R0 + math.cos(b) * e), math.sin(b) * e * tall)) for b in (math.tau * j / k for j in range(k))])
    for i in range(n):
        for j in range(k): bm.faces.new((q[i][j], q[(i + 1) % n][j], q[(i + 1) % n][(j + 1) % k], q[i][(j + 1) % k]))
    add(bm, col, top, 0, False, None, m)


def smooth(P, k=4):
    P = [V(p) for p in P]; E = [P[0] * 2 - P[1]] + P + [P[-1] * 2 - P[-2]]; out = []
    for i in range(len(P) - 1):
        a, b, c, d = E[i:i + 4]
        for j in range(k): t = j / k; out.append((b * 2 + (c - a) * t + (a * 2 - b * 5 + c * 4 - d) * t * t + (b * 3 - a - c * 3 + d) * t ** 3) * .5)
    return out + [P[-1]]


def along(prof, t):
    for (a, x), (b, y) in zip(prof, prof[1:]):
        if t <= b: return x + (y - x) * (t - a) / (b - a)
    return prof[-1][1]


def lock(p, d, L, w, col, t=.16, top=None, up=(0, 0, 1)):
    """A lock of fur: a fat one and two thinner beside it, each curling up at the tip."""
    p, d = V(p), V(d).normalized(); u = V(up); u = (u - d * u.dot(d)).normalized(); s = d.cross(u); r = random.Random(round(p.x * 971 + p.y * 577 + p.z * 331))
    for a, l, q, h in ((0, 1, 1, 0), (-1, .74, .6, -.25), (1, .82, .6, -.2)):
        a += r.uniform(-.12, .12); l *= r.uniform(.92, 1.08); b = p + s * a * w * .3 + u * h * t - d * .1; e = d + s * a * .22
        thin = DETAIL < 1; P = smooth([b, b + e * L * l * .36 + u * L * .03, b + e * L * l * .72 + u * L * .04, b + e * L * l + u * L * .15 + s * a * L * .05], 1 if thin else 2)
        sweep(P, [w * .5 * q * k for k in ((.62, 1.0, .66, 0) if thin else (.62, .94, 1.0, .88, .62, .32, 0))], col, 6 if a * a > .3 else 8, top, u, max(.34, t / w), 0, None, None, True)


def solid(pieces):
    """Subdivides pieces that want it. Points, triangles, and which piece each triangle is from."""
    co, tri, pid = [], [], []; base = 0; first = {}
    for level in (0, 1, 2):
        vs, fs, ids = [], [], []
        for i, (b, col, top, bm, lv, flat, fit) in enumerate(pieces):
            if lv != level: continue
            if not flat and lv == 0 and len(bm.faces) < 200 and fit is None:
                long = [e for e in bm.edges if e.calc_length() > .5]
                if long: bmesh.ops.subdivide_edges(bm, edges=long, cuts=1, use_grid_fill=True)
            n = len(vs); first[i] = base + n; bm.verts.index_update(); vs += [v.co[:] for v in bm.verts]; fs += [[n + v.index for v in f.verts] for f in bm.faces]; ids += [i] * len(bm.faces)
        if not vs: continue
        me = bpy.data.meshes.new("t"); me.from_pydata(vs, [], fs); at = me.attributes.new("pid", "INT", "FACE"); at.data.foreach_set("value", ids); ob = bpy.data.objects.new("t", me); bpy.context.scene.collection.objects.link(ob)
        if level: k = ob.modifiers.new("s", "SUBSURF"); k.levels = level; k.render_levels = level
        dg = bpy.context.evaluated_depsgraph_get(); ev = ob.evaluated_get(dg); em = ev.to_mesh(); em.calc_loop_triangles()
        v = np.empty(len(em.vertices) * 3); em.vertices.foreach_get("co", v); v = v.reshape(-1, 3); q = np.empty(len(em.loop_triangles) * 3, int); em.loop_triangles.foreach_get("vertices", q); q = q.reshape(-1, 3)
        pi = np.empty(len(em.loop_triangles), int); em.loop_triangles.foreach_get("polygon_index", pi); fa = np.empty(len(em.polygons), int); em.attributes["pid"].data.foreach_get("value", fa); p = fa[pi]
        if level:
            own = np.empty(len(v), int); own[q.ravel()] = np.repeat(p, 3); src = np.array(vs); so = np.empty(len(vs), int)
            for f, i in zip(fs, ids): so[f] = i
            for i, piece in enumerate(pieces):
                if piece[6] is True and piece[4] == level:
                    a, s = own == i, so == i; lo, hi = v[a].min(0), v[a].max(0); l2, h2 = src[s].min(0), src[s].max(0); v[a] = (v[a] - (lo + hi) / 2) * ((h2 - l2) / np.maximum(hi - lo, 1e-6)) + (l2 + h2) / 2
        co.append(v); tri.append(q + base); pid.append(p); base += len(v); ev.to_mesh_clear(); bpy.data.objects.remove(ob); bpy.data.meshes.remove(me)
    return np.concatenate(co), np.concatenate(tri), np.concatenate(pid), first


def thing(co, tri):
    me = bpy.data.meshes.new("t"); me.from_pydata(np.asarray(co).tolist(), [], np.asarray(tri).tolist()); ob = bpy.data.objects.new("t", me); bpy.context.scene.collection.objects.link(ob); return ob


def paint(piece, z, lo, hi, up=1.0):
    c, top = V(piece[1]), piece[2]
    return c.lerp(V(top), max(0, min(1, ((z - lo) / (hi - lo + 1e-6) - .3) / .7)) * (.6 + .4 * max(0, up))) if top else c


def fuse(bone, want, voxel=.045, soften=6, faces=6000, dark=None):
    """Melts a bone's pieces into one skin, as if sculpted. want(piece) says which. Pieces given
    to the bone "Cut" are carved out of it and the hollow painted dark."""
    faces = less(faces, 300); _fuse(bone, want, voxel, soften, faces, dark)


def _fuse(bone, want, voxel, soften, faces, dark):
    mine = [p for p in g.pieces if p[0] == bone and want(p)]; cuts = [p for p in g.pieces if p[0] == "Cut"]; g.pieces[:] = [p for p in g.pieces if p not in mine and p not in cuts]
    if not mine: return
    co, tri, pid, _ = solid(mine); own = np.zeros(len(co), int); own[tri.ravel()] = np.repeat(pid, 3); lo = [co[own == i, 2].min() for i in range(len(mine))]; hi = [co[own == i, 2].max() for i in range(len(mine))]
    ob = thing(co, tri); m = ob.modifiers.new("r", "REMESH"); m.mode = "VOXEL"; m.voxel_size = voxel; hole = None; extra = []
    if cuts:
        for one in cuts:                                                                                                       # one at a time: they may overlap
            c2, t2, _, _ = solid([one]); h = thing(c2, t2); extra.append(h); m = ob.modifiers.new("b", "BOOLEAN"); m.operation = "DIFFERENCE"; m.object = h; m.solver = "FLOAT" if "FLOAT" in m.bl_rna.properties["solver"].enum_items else "FAST"
        c2, t2, _, _ = solid(cuts); hole = BVHTree.FromPolygons([V(x) for x in c2], t2.tolist())
    m = ob.modifiers.new("s", "SMOOTH"); m.factor = .5; m.iterations = soften
    dg = bpy.context.evaluated_depsgraph_get(); n = len(ob.evaluated_get(dg).data.polygons) * 2
    if n > faces: m = ob.modifiers.new("d", "DECIMATE"); m.ratio = faces / n; m.use_collapse_triangulate = True
    dg = bpy.context.evaluated_depsgraph_get(); em = ob.evaluated_get(dg).data; bm = bmesh.new(); bm.from_mesh(em); bmesh.ops.triangulate(bm, faces=bm.faces)
    for l in list(bm.loops.layers.uv): pass
    bm.faces.layers.int.new("edge"); src = BVHTree.FromPolygons([V(x) for x in co], tri.tolist()); bm.verts.ensure_lookup_table(); bm.verts.index_update(); col = []
    for v in bm.verts:
        r = src.find_nearest(v.co); i = pid[r[2]]; c = paint(mine[i], v.co.z, lo[i], hi[i], v.normal.z); d = hole.find_nearest(v.co)[3] if hole and dark else 9
        col.append(c.lerp(V(dark), max(0, min(1, 1.6 - d / .035))) if dark else c)
    for _ in range(3): col = [(c * 2 + sum((col[e.other_vert(v).index] for e in v.link_edges), V((0, 0, 0)))) / (2 + len(v.link_edges)) for v, c in zip(bm.verts, col)]
    for o in [ob] + extra: q = o.data; bpy.data.objects.remove(o); bpy.data.meshes.remove(q)
    g.pieces.append((bone, mine[0][1], None, bm, 0, False, np.array([c[:] for c in col])))


def finish():
    """Subdivides, smooths and bakes. {bone: (points, corners' normals, corners' colours)}, three corners to a triangle."""
    co, tri, pid, first = solid(g.pieces)
    fn = np.cross(co[tri[:, 1]] - co[tri[:, 0]], co[tri[:, 2]] - co[tri[:, 0]]); ar = np.linalg.norm(fn, axis=1); ok = ar > 1e-9; tri, pid, fn, ar = tri[ok], pid[ok], fn[ok], ar[ok]
    vn = np.zeros_like(co)
    for k in range(3): np.add.at(vn, tri[:, k], fn)
    vn /= np.maximum(np.linalg.norm(vn, axis=1, keepdims=True), 1e-12); fn = fn / ar[:, None]
    bend = np.zeros(len(co)); cnt = np.zeros(len(co))
    for k in range(3): np.add.at(bend, tri[:, k], 1 - (fn * vn[tri[:, k]]).sum(1)); np.add.at(cnt, tri[:, k], 1)
    bend /= np.maximum(cnt, 1); glow = np.array([p[0] in g.GLOWS for p in g.pieces]); flat = np.array([p[5] for p in g.pieces])
    tree = BVHTree.FromPolygons([V(x) for x in co], tri.tolist()); rnd = random.Random(4); rays = []
    while len(rays) < 34:
        d = V((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized(); rays.append(d)
    own = np.zeros(len(co), int); own[tri.ravel()] = np.repeat(pid, 3); used = np.unique(tri); zlo = np.full(len(g.pieces), 1e9); zhi = -zlo; np.minimum.at(zlo, own[used], co[used, 2]); np.maximum.at(zhi, own[used], co[used, 2])
    vc = np.ones((len(co), 3)); cast = tree.ray_cast
    for i in used:
        piece = g.pieces[own[i]]
        if glow[own[i]]: continue
        n = V(vn[i]); p = V(co[i]) + n * .018; hit = tot = 0.0
        for d in rays:
            k = d.dot(n)
            if k < 0: d = -d; k = -k
            tot += k; r = cast(p, d, .95)
            if r[0]: hit += k * (1 - (r[3] / .95) ** 1.2 * .8)
        ao = 1 - hit / tot if tot else 1; col = piece[1]; c = V(piece[6][i - first[own[i]]]) if isinstance(piece[6], np.ndarray) else paint(piece, co[i, 2], zlo[own[i]], zhi[own[i]], n.z)
        if col in g.BRIGHT: ao = max(ao, .9)
        s = KEEP.get(col, .06); f = 1 + s * noise.noise(V(co[i]) * 2.3) + s * .6 * noise.noise(V(co[i]) * 7)
        c = c * (.36 + .64 * ao ** .9) * (1 + .08 * n.z) * (1 + min(.16, bend[i] * 1.1)) * f; vc[i] = [max(0, min(1, x)) for x in c]
    corner = vn[tri]; sharp = ((corner * fn[:, None, :]).sum(2) < .5) | flat[pid][:, None]; corner = np.where(sharp[..., None], fn[:, None, :], corner)
    names = np.array([p[0] for p in g.pieces])[pid]; out = {}
    for b in dict.fromkeys(names): a = names == b; out[str(b)] = (co[tri[a]], corner[a], vc[tri[a]])
    return out


def export(data, path):
    """Every bone's triangles, for pack_bosses.py."""
    np.savez_compressed(path, **{"%s|%s" % (b, k): a.astype(np.float32) for b, d in data.items() for k, a in zip("pnc", d)})


def count(data): return "tris %d %s" % (sum(len(d[0]) for d in data.values()), {k: len(v[0]) for k, v in data.items()})


def render(data, path, tint, views, centre, lens, size=(1000, 740)):
    sc = bpy.context.scene; lin = lambda x: np.where(x <= .04045, x / 12.92, ((x + .055) / 1.055) ** 2.4)
    for name, (p, n, c) in data.items():
        k = len(p); me = bpy.data.meshes.new(name); me.from_pydata(p.reshape(-1, 3).tolist(), [], np.arange(k * 3).reshape(-1, 3).tolist()); me.polygons.foreach_set("use_smooth", [True] * k); me.normals_split_custom_set(n.reshape(-1, 3).tolist())
        a = me.color_attributes.new("C", "FLOAT_COLOR", "CORNER"); a.data.foreach_set("color", np.concatenate([lin(c.reshape(-1, 3)), np.ones((k * 3, 1))], 1).ravel())
        ob = bpy.data.objects.new(name, me); sc.collection.objects.link(ob); m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; b = nt.nodes["Principled BSDF"]; me.materials.append(m); b.inputs["Roughness"].default_value = .55
        if name.split(".")[0] not in g.GLOWS: v = nt.nodes.new("ShaderNodeVertexColor"); v.layer_name = "C"; nt.links.new(v.outputs[0], b.inputs["Base Color"])
        else: b.inputs["Base Color"].default_value = (0, 0, 0, 1)
    tint(); sc.render.engine = "CYCLES"; pr = bpy.context.preferences.addons["cycles"].preferences; pr.compute_device_type = "OPTIX"; pr.get_devices()
    for d in pr.devices: d.use = d.type == "OPTIX"
    sc.cycles.device = "GPU"; sc.cycles.samples = 48; sc.cycles.use_denoising = True; sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.10, .15, .18, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 1.6
    for loc, e, sz in (((-4, 5, 10), 520, 4), ((6, 4, 3), 160, 4), ((0, -6, 6), 260, 3)):
        l = bpy.data.lights.new("l", "AREA"); l.energy = e; l.size = sz; o = bpy.data.objects.new("l", l); o.location = loc; o.rotation_euler = (V((0, 0, 2.6)) - V(loc)).to_track_quat("-Z", "Y").to_euler(); sc.collection.objects.link(o)
    cam = bpy.data.cameras.new("c"); cb = bpy.data.objects.new("c", cam); sc.collection.objects.link(cb); sc.camera = cb; cam.lens = lens; sc.render.resolution_x, sc.render.resolution_y = size; sc.render.use_persistent_data = True
    for name, d in views.items(): c = V((.1, .3, centre)); cb.location = c + V(d); cb.rotation_euler = (-V(d)).to_track_quat("-Z", "Y").to_euler(); sc.render.filepath = os.path.join(path, name + ".png"); bpy.ops.render.render(write_still=True)


def glow(name, col, e):
    for m in bpy.data.materials:
        if m.name.split(".")[0] == name: b = m.node_tree.nodes["Principled BSDF"]; b.inputs["Emission Color"].default_value = (*col, 1); b.inputs["Emission Strength"].default_value = e


def start():
    import traceback
    a = sys.argv[sys.argv.index("--") + 1:]; bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.preferences.addon_enable(module="cycles"); return dict(zip(a[::2], a[1::2]))


g.hull, g.finish = hull, finish
