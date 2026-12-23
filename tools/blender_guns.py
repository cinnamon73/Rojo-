"""
Gun meshes for GunModels, built in Blender.

    blender -b --python tools/blender_guns.py -- [--out src] [--render DIR] [Gun ...]

Authored in (x = right, f = forward, u = up), in studs, origin at the hand.
That is Blender's X, Y, Z, and becomes Roblox's X, -Z, Y on export.

Each gun is a set of materials; each material becomes one MeshPart. Shading
(ambient occlusion in the crevices, bright worn edges) is baked into vertex
colours, so the guns need no textures. Writes src/server/GunMeshData/<Gun>/ and
src/shared/Modules/GunInfo/<Gun>.luau. Then run GunPublisher in Studio to upload.
"""
import bpy, bmesh, math, sys, os, struct, base64, random
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

TAU = math.tau
# name: (colour, metallic, roughness, how strongly edges are worn)
MATS = {
    "Steel":   ((0.44, 0.47, 0.54), 1.0, 0.34, 0.55),
    "Iron":    ((0.135, 0.145, 0.18), 1.0, 0.42, 0.9),
    "Brass":   ((0.86, 0.50, 0.14), 1.0, 0.28, 0.35),
    "Wood":    ((0.36, 0.13, 0.05), 0.0, 0.4, 0.35),
    "Leather": ((0.17, 0.095, 0.06), 0.0, 0.75, 0.5),
    "Glove":   ((0.05, 0.04, 0.038), 0.0, 0.62, 0.55),
    "Cloth":   ((0.055, 0.075, 0.13), 0.0, 0.9, 0.25),
    "Glow":    ((1, 1, 1), 0.0, 0.3, 0.0),
    "Paper":   ((0.50, 0.37, 0.20), 0.0, 0.8, 0.45),
    "Char":    ((0.045, 0.032, 0.028), 0.0, 0.7, 0.9),
    "Rime":    ((0.23, 0.37, 0.48), 0.0, 0.6, 0.8),
    "Navy":    ((0.03, 0.055, 0.17), 0.0, 0.55, 0.7),
    "Violet":  ((0.15, 0.04, 0.23), 0.0, 0.55, 0.7),
}
parts = []
part_of = ""  # the moving part being built, or "" for the body


def moving(name=""):
    """Everything made after this belongs to a part that GunMoves can move."""
    global part_of; part_of = name + "_" if name else ""


def kind(key): return key.split("_")[-1]


def emit(bm, mat, bev=0.0, seg=2, ang=32):
    me = bpy.data.meshes.new(mat); bm.normal_update(); bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(mat, me); bpy.context.collection.objects.link(ob)
    if bev:
        m = ob.modifiers.new("b", "BEVEL"); m.width = bev; m.segments = seg
        m.limit_method = "ANGLE"; m.angle_limit = math.radians(ang); m.use_clamp_overlap = True
    parts.append((ob, part_of + mat)); return ob


def smooth(pts, n=6, closed=True):
    """Catmull-Rom through points; a point given as (f, u, 1) stays a hard corner."""
    out = []; N = len(pts)
    for i in range(N if closed else N - 1):
        p1, p2 = pts[i], pts[(i + 1) % N]
        h1, h2 = len(p1) > 2, len(p2) > 2
        p0 = p1 if h1 else pts[(i - 1) % N] if closed or i else p1
        p3 = p2 if h2 else pts[(i + 2) % N] if closed or i + 2 < N else p2
        if h1 and h2: out.append((p1[0], p1[1])); continue
        for k in range(n):
            t = k / n; t2 = t * t; t3 = t2 * t
            out.append(tuple(0.5 * (2 * p1[c] + (-p0[c] + p2[c]) * t + (2 * p0[c] - 5 * p1[c] + 4 * p2[c] - p3[c]) * t2
                                    + (-p0[c] + 3 * p1[c] - 3 * p2[c] + p3[c]) * t3) for c in (0, 1)))
    if not closed: out.append(tuple(pts[-1][:2]))
    return out


def slab(pts, w, mat, bev=0.03, seg=2, x=0.0, n=6, crown=0.0):
    """Side outline (f, u) given thickness across x. crown > 0 bulges the sides."""
    o = smooth(pts, n); bm = bmesh.new(); layers = []
    xs = [-1, -0.62, 0, 0.62, 1] if crown else [-1, 1]
    cf = sum(p[0] for p in o) / len(o); cu = sum(p[1] for p in o) / len(o)
    for s in xs:
        k = 1 - crown * (abs(s) ** 2.4)
        layers.append([bm.verts.new((x + s * w / 2, cf + (p[0] - cf) * k if crown < 0 else p[0], p[1])) for p in o])
        if crown:  # pull the rim in so the section is rounded, along the outline's own normal
            L = layers[-1]; M = len(L); d = crown * (abs(s) ** 2.4)
            new = []
            for i in range(M):
                a, b = o[i - 1], o[(i + 1) % M]; t = Vector((b[0] - a[0], b[1] - a[1])).normalized()
                new.append((t.y, -t.x))
            area = sum(o[i - 1][0] * o[i][1] - o[i][0] * o[i - 1][1] for i in range(M))
            sg = 1 if area > 0 else -1
            for i, v in enumerate(L): v.co.y -= sg * new[i][0] * d; v.co.z -= sg * new[i][1] * d
    for a, b in zip(layers, layers[1:]):
        for i in range(len(a)): j = (i + 1) % len(a); bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(layers[0]); bm.faces.new(layers[-1][::-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if not crown: return emit(bm, mat, bev, seg)
    # Carved pieces: remesh to an even skin and relax it, or the long thin
    # triangles across the sides shade as dark shards.
    ob = emit(bm, mat); area = sum(p.area for p in ob.data.polygons)
    m = ob.modifiers.new("r", "REMESH"); m.mode = "VOXEL"; m.voxel_size = 0.024
    m = ob.modifiers.new("s", "SMOOTH"); m.factor = 0.5; m.iterations = 7
    m = ob.modifiers.new("d", "DECIMATE"); m.ratio = min(1, 700 * max(1, area / 1.6) / (area / 0.024 ** 2 * 2))
    return ob


def box(c, s, mat, bev=0.025, rot=(0, 0, 0), seg=2):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1)
    M = Matrix.Translation(c) @ Matrix.Rotation(rot[2], 4, "Z") @ Matrix.Rotation(rot[1], 4, "Y") @ Matrix.Rotation(rot[0], 4, "X") @ Matrix.Diagonal((*s, 1))
    bm.transform(M); return emit(bm, mat, bev, seg)


def lathe(prof, mat, at=(0, 0, 0), axis="F", n=20, bev=0.0, hollow=0.0, flat=0.0, sx=1.0, ring=False):
    """Turned shape. prof = [(along, radius)]. hollow bores the far end."""
    prof = list(prof)
    if hollow: prof += [(prof[-1][0], hollow), (prof[-1][0] - hollow * 3.2, hollow * 0.96), (prof[-1][0] - hollow * 3.2, 0)]
    bm = bmesh.new(); rings = []; off = 0.5 if n in (4, 6, 8) else 0
    for t, r in prof:
        if r <= 1e-5: rings.append([bm.verts.new((0, t, 0))]); continue
        rings.append([bm.verts.new((math.cos(TAU * (i + off) / n) * r * sx, t, math.sin(TAU * (i + off) / n) * r)) for i in range(n)])
    for a, b in zip(rings, rings[1:]):
        if len(a) == 1 and len(b) == 1: continue
        for i in range(n):
            j = (i + 1) % n
            if len(a) == 1: bm.faces.new((a[0], b[j], b[i]))
            elif len(b) == 1: bm.faces.new((a[i], a[j], b[0]))
            else: bm.faces.new((a[i], a[j], b[j], b[i]))
    for e, fl in ((rings[0], 0), (rings[-1], 1)):
        if len(e) > 1 and not ring: bm.faces.new(e if fl else e[::-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    R = {"F": Matrix.Identity(4), "U": Matrix.Rotation(TAU / 4, 4, "X"), "X": Matrix.Rotation(-TAU / 4, 4, "Z")}[axis] if isinstance(axis, str) else axis
    bm.transform(Matrix.Translation(at) @ R); return emit(bm, mat, bev)


def tube(path, r, mat, x=0.0, n=8, k=6, flat=1.0, closed=False):
    """Round bar along a smoothed (f, u) path; flat widens it across x."""
    P = smooth(path, k, closed); bm = bmesh.new(); rings = []; M = len(P)
    for i, p in enumerate(P):
        a = P[(i - 1) % M] if closed or i else p; b = P[(i + 1) % M] if closed or i < M - 1 else p
        t = Vector((b[0] - a[0], b[1] - a[1])).normalized(); nn = (-t.y, t.x)
        rings.append([bm.verts.new((x + math.cos(TAU * q / n) * r * flat, p[0] + nn[0] * math.sin(TAU * q / n) * r, p[1] + nn[1] * math.sin(TAU * q / n) * r)) for q in range(n)])
    prs = list(zip(rings, rings[1:])) + ([(rings[-1], rings[0])] if closed else [])
    for a, b in prs:
        for i in range(n): j = (i + 1) % n; bm.faces.new((a[i], a[j], b[j], b[i]))
    if not closed: bm.faces.new(rings[0]); bm.faces.new(rings[-1][::-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); return emit(bm, mat)


def screw(f, u, w, r=0.055, mat="Brass"):
    for s in (-1, 1):
        lathe([(0, r * 1.25), (0.018, r * 1.25), (0.03, r * 0.8), (0.03, 0)], mat, (s * w / 2, f, u), Matrix.Rotation(-s * TAU / 4, 4, "Z"), 10)


def crystal(at, r, length, axis="F", n=6):
    lathe([(-length / 2, 0), (-length * 0.28, r), (length * 0.24, r * 0.92), (length / 2, 0)], "Glow", at, axis, n)


def bands(fs, r, mat="Brass", w=0.09, up=0.0, n=20, x=0.0, lift=0.045):
    for f in fs: lathe([(-w / 2, r * 0.9), (-w / 2, r + lift * 0.6), (-w / 4, r + lift), (w / 4, r + lift), (w / 2, r + lift * 0.6), (w / 2, r * 0.9)], mat, (x, f, up), "F", n)


def guard(f0=0.12, f1=0.78, u=0.12, drop=0.42, mat="Brass"):
    tube([(f0, u), (f0 + 0.03, u - drop * 0.75), ((f0 + f1) / 2, u - drop), (f1 - 0.04, u - drop * 0.72), (f1, u)], 0.035, mat, flat=2.0)
    tube([(f0 + 0.27, u + 0.02), (f0 + 0.32, u - 0.13), (f0 + 0.27, u - 0.27)], 0.03, "Steel", flat=1.7)


def grip(mat="Wood", tilt=0.2, length=0.86, w=0.32, cap="Brass", wrap=False):
    t = tilt; L = length
    slab([(-0.17, 0.22, 1), (0.17, 0.22, 1), (0.145 - t * 0.3, -L * 0.25), (0.17 - t * 0.75, -L * 0.5), (0.2 - t * 1.25, -L * 0.8, 1), (-0.2 - t * 1.35, -L * 0.8, 1), (-0.205 - t * 0.8, -L * 0.45), (-0.17 - t * 0.2, -L * 0.1)], w, mat, 0.03, 2, crown=0.075)
    if wrap:
        for i in range(5):
            u = -0.02 - i * L * 0.155; c = -t * (0.15 - u) * 1.15
            box((0, c, u), (w + 0.02, 0.37, 0.085), "Leather", 0.03, (0.18, 0, 0))
    if cap: magfoot(t, L, w, cap)


def magfoot(t, L, w, cap="Brass"):
    slab([(0.225 - t * 1.25, -L * 0.77, 1), (0.215 - t * 1.4, -L * 0.93), (-0.0 - t * 1.4, -L * 0.98), (-0.22 - t * 1.45, -L * 0.93), (-0.225 - t * 1.35, -L * 0.77, 1)], w + 0.05, cap, 0.03, 2)


def hammer(f, u, s=1.0, x=0.0):
    slab([(f + 0.05 * s, u, 1), (f - 0.02 * s, u + 0.2 * s), (f - 0.2 * s, u + 0.36 * s, 1), (f - 0.23 * s, u + 0.29 * s, 1), (f - 0.14 * s, u + 0.17 * s), (f - 0.12 * s, u, 1)], 0.1 * s, "Steel", 0.015, x=x)


# --------------------------------------------------------------------------- guns
def Pistol():
    grip(tilt=0.24, length=0.9, cap=None)
    moving("Mag"); slab([(-0.12, 0.1, 1), (0.1, 0.1, 1), (-0.02, -0.7, 1), (-0.36, -0.7, 1)], 0.2, "Steel", 0.02); magfoot(0.24, 0.9, 0.32); moving()
    slab([(-0.34, 0.2, 1), (-0.36, 0.46), (-0.22, 0.6, 1), (1.02, 0.6, 1), (1.02, 0.3, 1), (0.82, 0.16, 1), (0.1, 0.12, 1)], 0.36, "Iron", 0.035)
    lathe([(-0.1, 0.13), (0.95, 0.13)], "Brass", (0, 0, 0.58), "F", 12)
    moving("Slide"); slab([(-0.28, 0.5, 1), (-0.2, 0.74, 1), (0.98, 0.74, 1), (1.12, 0.62, 1), (1.12, 0.46, 1), (-0.28, 0.46, 1)], 0.4, "Steel", 0.05, 3)
    moving(); lathe([(0.9, 0.17), (1.42, 0.165), (1.46, 0.2), (1.62, 0.2), (1.66, 0.17)], "Steel", (0, 0, 0.58), "F", 8, 0.014, hollow=0.09)
    lathe([(0.9, 0.09), (1.36, 0.09), (1.42, 0.05)], "Brass", (0, 0, 0.32), "F", 12)
    moving("Slide")
    for i in range(5): box((0, -0.16 + i * 0.075, 0.61), (0.425, 0.032, 0.2), "Iron", 0.008, (0.25, 0, 0))
    slab([(0.3, 0.52, 1), (0.36, 0.66, 1), (0.76, 0.66, 1), (0.82, 0.52, 1)], 0.44, "Brass", 0.015)
    for s in (-1, 1): crystal((s * 0.205, 0.56, 0.59), 0.055, 0.42)
    box((0.07, -0.16, 0.79), (0.07, 0.09, 0.1), "Iron", 0.012); box((-0.07, -0.16, 0.79), (0.07, 0.09, 0.1), "Iron", 0.012)
    moving("Hammer"); hammer(-0.27, 0.54, 0.85); moving()
    guard(0.13, 0.74, 0.16, 0.4); screw(-0.1, 0.3, 0.36); screw(0.86, 0.36, 0.36, 0.04); screw(-0.12, -0.3, 0.33, 0.045)
    box((0, 1.5, 0.81), (0.05, 0.12, 0.09), "Brass", 0.012)
    return (0, 1.68, 0.58), None


def SMG():
    grip("Leather", 0.22, 0.88, 0.32, "Iron", True)
    slab([(-0.55, 0.18, 1), (-0.62, 0.6, 1), (-0.42, 0.78, 1), (1.0, 0.78, 1), (1.3, 0.66, 1), (1.36, 0.24, 1), (0.95, 0.12, 1), (0.8, 0.14, 1)], 0.44, "Iron", 0.045)
    slab([(-0.36, 0.3, 1), (-0.36, 0.62, 1), (0.42, 0.62, 1), (0.6, 0.46, 1), (0.42, 0.3, 1)], 0.5, "Steel", 0.03)
    # pierced barrel shroud: a cage of bars over a glowing core
    lathe([(1.2, 0.12), (2.45, 0.12), (2.5, 0.15), (2.66, 0.15), (2.7, 0.12)], "Steel", (0, 0, 0.47), "F", 14, hollow=0.075)
    for i in range(6):
        a = TAU * (i + 0.5) / 6; box((math.cos(a) * 0.2, 1.8, 0.47 + math.sin(a) * 0.2), (0.085, 1.0, 0.045), "Iron", 0.012, (0, -a + TAU / 4, 0))
    bands((1.36, 1.8, 2.26), 0.205, "Brass", 0.11, 0.47)
    # drum magazine, lying across the gun
    moving("Mag")
    lathe([(-0.27, 0.0), (-0.27, 0.36), (-0.22, 0.42), (0.22, 0.42), (0.27, 0.36), (0.27, 0.0)], "Steel", (0, 0.98, -0.16), "X", 24, 0.012)
    for s in (-1, 1):
        lathe([(0, 0.26), (0.03, 0.26), (0.05, 0.22), (0.05, 0)], "Brass", (s * 0.26, 0.98, -0.16), Matrix.Rotation(-s * TAU / 4, 4, "Z"), 20)
        lathe([(0, 0.13), (0.07, 0.11), (0.1, 0.0)], "Glow", (s * 0.29, 0.98, -0.16), Matrix.Rotation(-s * TAU / 4, 4, "Z"), 6)
        for i in range(8):
            a = TAU * i / 8; box((s * 0.265, 0.98 + math.cos(a) * 0.33, -0.16 + math.sin(a) * 0.33), (0.03, 0.05, 0.05), "Iron", 0.01, (a, 0, 0))
    moving("Bolt"); lathe([(-0.4, 0), (-0.4, 0.05), (-0.34, 0.065), (-0.3, 0.04), (0.3, 0.04), (0.34, 0.065), (0.4, 0.05), (0.4, 0)], "Brass", (0, 0.72, 0.68), "X", 10); moving()
    box((0, 0.98, 0.16), (0.3, 0.42, 0.24), "Iron", 0.03)
    # foregrip and wire stock
    slab([(1.5, 0.27, 1), (1.76, 0.27, 1), (1.72, -0.05), (1.7, -0.36, 1), (1.46, -0.36, 1), (1.5, -0.05)], 0.24, "Wood", 0.03, crown=0.05)
    box((0, 1.63, 0.26), (0.28, 0.4, 0.08), "Brass", 0.02)
    for s in (-1, 1): tube([(-0.5, 0.55), (-1.0, 0.56), (-1.5, 0.52), (-1.62, 0.3), (-1.58, -0.08)], 0.045, "Steel", s * 0.13, 8)
    slab([(-1.52, 0.6), (-1.7, 0.56, 1), (-1.72, 0.1), (-1.66, -0.2, 1), (-1.54, -0.18), (-1.56, 0.2)], 0.4, "Leather", 0.035)
    guard(0.14, 0.72, 0.16, 0.38, "Iron"); screw(-0.24, 0.46, 0.5, 0.05); screw(0.32, 0.46, 0.5, 0.05); screw(1.12, 0.5, 0.44, 0.06)
    box((0, 0.35, 0.83), (0.16, 1.5, 0.08), "Steel", 0.018)
    for i in range(9): box((0, -0.3 + i * 0.16, 0.88), (0.18, 0.07, 0.05), "Iron", 0.01)
    tube([(1.12, 0.8), (1.12, 1.0), (1.12, 1.06)], 0.035, "Brass"); tube([(-0.3, 0.86), (-0.3, 1.0), (-0.3, 1.05)], 0.05, "Iron", flat=1.8)
    return (0, 2.72, 0.47), (0, 1.6, -0.05)


def Shotgun():
    slab([(-0.1, 0.34, 1), (0.16, 0.12, 1), (0.02, -0.1), (-0.12, -0.42), (-0.34, -0.5), (-0.44, -0.34), (-0.36, -0.06), (-0.75, 0.02), (-1.3, -0.16), (-1.95, -0.4, 1), (-2.02, 0.38, 1), (-1.3, 0.42), (-0.7, 0.44)], 0.36, "Wood", 0.03, 2, crown=0.08)
    slab([(-1.9, -0.44, 1), (-2.12, -0.42), (-2.16, 0.0), (-2.12, 0.42), (-1.96, 0.42, 1)], 0.4, "Brass", 0.035)
    slab([(-0.42, 0.18, 1), (-0.3, 0.56), (0.05, 0.72, 1), (0.86, 0.72, 1), (0.92, 0.08, 1), (0.1, 0.06, 1)], 0.54, "Iron", 0.05, 3)
    slab([(-0.22, 0.24, 1), (-0.16, 0.5), (0.12, 0.6, 1), (0.72, 0.6, 1), (0.78, 0.4), (0.7, 0.2, 1)], 0.6, "Steel", 0.022)
    for s in (-1, 1):
        crystal((s * 0.31, 0.3, 0.42), 0.075, 0.42)
        tube([(0.06, 0.42), (0.06, 0.53), (0.3, 0.545), (0.54, 0.53), (0.54, 0.31), (0.3, 0.295), (0.06, 0.31)], 0.022, "Brass", s * 0.302, 6, 4, closed=True)
        moving("Hammer"); hammer(-0.12, 0.62, 0.95, s * 0.17)
        moving("Shells"); lathe([(0.5, 0.0), (0.5, 0.15), (0.55, 0.15), (0.56, 0.12), (1.0, 0.12), (1.0, 0)], "Brass", (s * 0.17, 0, 0.5), "F", 14); moving()
    # everything that swings down when it opens
    moving("Barrels")
    for s in (-1, 1): lathe([(0.8, 0.185), (1.3, 0.175), (2.95, 0.155), (3.05, 0.2), (3.2, 0.235), (3.26, 0.225)], "Steel", (s * 0.17, 0, 0.5), "F", 20, hollow=0.125)
    for f in (1.02, 2.1, 2.86):
        slab([(f - 0.07, 0.27, 1), (f - 0.07, 0.72, 1), (f + 0.07, 0.72, 1), (f + 0.07, 0.27, 1)], 0.76, "Brass", 0.06, 3)
    box((0, 2.0, 0.66), (0.09, 2.0, 0.05), "Iron", 0.012); lathe([(0, 0.04), (0.06, 0.045), (0.09, 0)], "Brass", (0, 3.0, 0.7), "U", 10)
    slab([(1.06, 0.38, 1), (1.06, 0.12), (1.3, 0.06), (1.9, 0.12), (2.04, 0.3), (2.04, 0.38, 1)], 0.6, "Wood", 0.05, 3, crown=0.05)
    for i in range(6): box((0, 1.25 + i * 0.12, 0.13), (0.61, 0.035, 0.1), "Iron", 0.008)
    moving()
    guard(0.14, 0.78, 0.1, 0.42); tube([(0.56, 0.1), (0.6, -0.06), (0.54, -0.19)], 0.03, "Steel", flat=1.7); screw(0.8, 0.26, 0.56, 0.05); screw(-1.75, 0.0, 0.36, 0.05)
    return (0, 3.3, 0.5), (0, 1.55, 0.0)


def Rifle():
    grip("Wood", 0.24, 0.9, 0.31, "Brass")
    slab([(-0.6, 0.2, 1), (-0.62, 0.62), (-0.42, 0.78, 1), (1.25, 0.78, 1), (1.4, 0.62, 1), (1.4, 0.2, 1), (1.1, 0.1, 1), (0.1, 0.12, 1)], 0.42, "Iron", 0.045, 3)
    slab([(-0.4, 0.38, 1), (-0.34, 0.66, 1), (0.66, 0.66, 1), (0.8, 0.52, 1), (0.66, 0.38, 1)], 0.48, "Steel", 0.025)
    slab([(-0.5, 0.64, 1), (-0.5, 0.22, 1), (-0.9, 0.12), (-1.5, -0.1), (-2.1, -0.24, 1), (-2.14, 0.56, 1), (-1.5, 0.6), (-0.95, 0.52)], 0.32, "Wood", 0.03, crown=0.07)
    slab([(-2.06, -0.28, 1), (-2.24, -0.26), (-2.3, 0.15), (-2.24, 0.6), (-2.1, 0.6, 1)], 0.36, "Brass", 0.03)
    slab([(-1.0, 0.36), (-1.4, 0.3), (-1.75, 0.18), (-1.72, 0.38), (-1.4, 0.44)], 0.4, "Leather", 0.02)
    # curved magazine with a crystal window
    moving("Mag")
    slab([(0.72, 0.16, 1), (1.14, 0.16, 1), (1.2, -0.3), (1.38, -0.8, 1), (0.98, -0.94, 1), (0.8, -0.4)], 0.27, "Steel", 0.03)
    slab([(0.94, -0.88, 1), (1.42, -0.72, 1), (1.45, -0.82, 1), (0.96, -0.99, 1)], 0.33, "Brass", 0.02)
    for s in (-1, 1): crystal((s * 0.125, 1.03, -0.28), 0.085, 0.6, Matrix.Rotation(-TAU / 4 + 0.2, 4, "X"))
    moving()
    # handguard
    slab([(1.34, 0.66, 1), (1.34, 0.2, 1), (1.6, 0.14), (2.5, 0.22), (2.72, 0.34, 1), (2.72, 0.62, 1), (2.2, 0.68)], 0.4, "Wood", 0.05, 3, crown=0.05)
    for i in range(4):
        for s in (-1, 1): slab([(1.62 + i * 0.25, 0.36, 1), (1.7 + i * 0.25, 0.52, 1), (1.77 + i * 0.25, 0.52, 1), (1.69 + i * 0.25, 0.36, 1)], 0.03, "Iron", 0.006, x=s * 0.198)
    bands((1.42, 2.66), 0.235, "Brass", 0.12, 0.43)
    lathe([(2.6, 0.125), (3.5, 0.11), (3.52, 0.16), (3.6, 0.175), (3.92, 0.175), (3.98, 0.14)], "Steel", (0, 0, 0.47), "F", 16, hollow=0.08)
    for i in range(3): bands((3.66 + i * 0.1,), 0.168, "Iron", 0.045, 0.47, lift=0.02)
    lathe([(2.6, 0.06), (3.2, 0.06), (3.26, 0.03)], "Iron", (0, 0, 0.68), "F", 10); slab([(3.16, 0.5, 1), (3.2, 0.96, 1), (3.28, 0.96, 1), (3.36, 0.5, 1)], 0.09, "Iron", 0.018)
    guard(0.13, 0.7, 0.15, 0.4, "Iron"); box((0, 0.35, 0.82), (0.17, 1.6, 0.08), "Steel", 0.018)
    for i in range(9): box((0, -0.32 + i * 0.17, 0.87), (0.19, 0.075, 0.05), "Iron", 0.01)
    # ring sight
    slab([(0.1, 0.88, 1), (0.16, 1.0, 1), (0.42, 1.0, 1), (0.48, 0.88, 1)], 0.24, "Iron", 0.02)
    lathe([(-0.1, 0.17), (-0.1, 0.205), (0.12, 0.205), (0.12, 0.17), (-0.1, 0.17)], "Brass", (0, 0.29, 1.17), "F", 20, ring=True)
    lathe([(0, 0), (0.0, 0.025), (0.03, 0.0)], "Glow", (0, 0.3, 1.17), "F", 6)
    moving("Bolt"); lathe([(-0.4, 0), (-0.4, 0.05), (-0.34, 0.065), (-0.3, 0.04), (0.3, 0.04), (0.34, 0.065), (0.4, 0.05), (0.4, 0)], "Brass", (0, 0.62, 0.71), "X", 10); moving()
    screw(-0.18, 0.52, 0.48, 0.05); screw(0.54, 0.52, 0.48, 0.05); screw(1.24, 0.4, 0.42, 0.055)
    return (0, 4.0, 0.47), (0, 2.0, 0.1)


def Revolver():
    slab([(-0.2, 0.3, 1), (0.16, 0.2, 1), (0.1, -0.05), (0.0, -0.4), (0.06, -0.66), (0.0, -0.86, 1), (-0.36, -0.86, 1), (-0.42, -0.62), (-0.34, -0.3), (-0.26, 0.0)], 0.34, "Wood", 0.03, crown=0.08)
    slab([(0.03, -0.8, 1), (0.04, -0.92), (-0.16, -1.0), (-0.38, -0.94), (-0.4, -0.8, 1)], 0.38, "Brass", 0.03)
    slab([(-0.3, 0.2, 1), (-0.34, 0.5), (-0.16, 0.84, 1), (1.12, 0.84, 1), (1.12, 0.7, 1), (0.16, 0.7, 1), (0.14, 0.2, 1), (1.12, 0.17, 1), (1.12, 0.04, 1), (0.05, 0.06, 1)], 0.36, "Iron", 0.035)
    # six-shot cylinder; each chamber glows
    moving("Cylinder")
    lathe([(0.2, 0.0), (0.2, 0.3), (0.24, 0.345), (0.88, 0.345), (0.94, 0.3), (0.94, 0.0)], "Steel", (0, 0, 0.44), "F", 24, 0.01)
    for i in range(6):
        a = TAU * i / 6; c, s = math.cos(a), math.sin(a)
        lathe([(0.5, 0.05), (0.56, 0.075), (0.9, 0.075), (0.93, 0.05)], "Iron", (c * 0.31, 0, 0.44 + s * 0.31), "F", 10)
        a += TAU / 12; c, s = math.cos(a), math.sin(a); crystal((c * 0.315, 0.42, 0.44 + s * 0.315), 0.05, 0.34)
    bands((0.27,), 0.335, "Brass", 0.07, 0.44); moving()
    lathe([(1.0, 0.2), (1.12, 0.215), (2.4, 0.185), (2.44, 0.225), (2.6, 0.225), (2.64, 0.19)], "Steel", (0, 0, 0.63), "F", 8, 0.015, hollow=0.1)
    slab([(1.06, 0.48, 1), (1.06, 0.2, 1), (1.3, 0.22), (2.1, 0.34), (2.34, 0.48, 1)], 0.24, "Iron", 0.03)
    slab([(1.2, 0.8, 1), (1.26, 0.92, 1), (2.42, 0.88, 1), (2.42, 0.78, 1)], 0.1, "Iron", 0.015)
    for i in range(4): box((0, 1.42 + i * 0.24, 0.855), (0.12, 0.12, 0.07), "Steel", 0.012)
    slab([(2.36, 0.84, 1), (2.44, 1.02), (2.54, 1.02, 1), (2.54, 0.84, 1)], 0.07, "Brass", 0.012)
    bands((1.16,), 0.21, "Brass", 0.1, 0.63, 8); guard(0.12, 0.74, 0.08, 0.42); moving("Hammer"); hammer(-0.2, 0.72, 1.15); moving(); screw(-0.12, 0.42, 0.36, 0.06); screw(-0.2, -0.35, 0.35, 0.05); screw(1.02, 0.12, 0.36, 0.035)
    return (0, 2.66, 0.63), None


def Marksman():
    slab([(-0.15, 0.44, 1), (0.16, 0.16, 1), (0.04, -0.08), (-0.08, -0.5), (-0.26, -0.66), (-0.44, -0.56), (-0.4, -0.2), (-0.62, -0.02), (-1.1, -0.06), (-1.7, -0.3), (-2.3, -0.46, 1), (-2.36, 0.4, 1), (-2.0, 0.52), (-1.3, 0.54), (-0.95, 0.4), (-0.6, 0.42)], 0.34, "Wood", 0.03, crown=0.08)
    slab([(-2.26, -0.5, 1), (-2.46, -0.48), (-2.52, -0.03), (-2.46, 0.44), (-2.32, 0.44, 1)], 0.38, "Leather", 0.04)
    slab([(-1.95, 0.5), (-1.9, 0.62), (-1.35, 0.64), (-1.2, 0.54), (-1.5, 0.44)], 0.36, "Leather", 0.03)
    slab([(-0.5, 0.26, 1), (-0.46, 0.6), (-0.25, 0.7, 1), (1.35, 0.7, 1), (1.5, 0.56, 1), (1.5, 0.12, 1), (0.1, 0.08, 1)], 0.42, "Iron", 0.045, 3)
    slab([(0.2, 0.3, 1), (0.3, 0.58, 1), (1.24, 0.58, 1), (1.34, 0.44), (1.22, 0.28, 1)], 0.475, "Brass", 0.018)
    for s in (-1, 1): crystal((s * 0.225, 0.78, 0.43), 0.08, 0.8)
    moving("Mag"); slab([(0.5, 0.2, 1), (1.02, 0.2, 1), (1.0, -0.32, 1), (0.54, -0.26, 1)], 0.28, "Steel", 0.03); box((0, 0.77, -0.31), (0.33, 0.5, 0.07), "Brass", 0.02, (-0.1, 0, 0)); moving()
    slab([(1.4, 0.52, 1), (1.4, 0.1, 1), (1.7, 0.04), (2.9, 0.16), (3.1, 0.34, 1), (3.1, 0.5, 1)], 0.36, "Wood", 0.04, crown=0.06)
    lathe([(1.3, 0.19), (1.7, 0.17), (3.2, 0.14), (4.7, 0.12), (4.74, 0.17), (4.82, 0.2), (5.2, 0.2), (5.26, 0.15)], "Steel", (0, 0, 0.5), "F", 8, 0.012, hollow=0.085)
    for i in range(3): box((0, 4.88 + i * 0.12, 0.5), (0.43, 0.045, 0.16), "Iron", 0.01)
    bands((1.56, 3.02), 0.2, "Brass", 0.12, 0.46); bands((3.9,), 0.135, "Brass", 0.1, 0.5)
    # scope
    lathe([(-0.55, 0.2), (-0.5, 0.215), (-0.3, 0.2), (-0.2, 0.135), (0.9, 0.135), (1.05, 0.23), (1.45, 0.245), (1.5, 0.23)], "Iron", (0, 0, 1.06), "F", 20, hollow=0.19)
    lathe([(1.4, 0.19), (1.43, 0.12), (1.44, 0)], "Glow", (0, 0, 1.06), "F", 16)
    lathe([(-0.57, 0), (-0.57, 0.15), (-0.55, 0.17)], "Glow", (0, 0, 1.06), "F", 16)
    bands((-0.44, 1.12, 1.4), 0.225, "Brass", 0.07, 1.06, lift=0.025)
    for f in (0.02, 0.72): slab([(f - 0.09, 0.66, 1), (f - 0.07, 1.2, 1), (f + 0.07, 1.2, 1), (f + 0.09, 0.66, 1)], 0.31, "Steel", 0.05, 3)
    lathe([(0, 0.1), (0.14, 0.1), (0.17, 0.08), (0.17, 0)], "Brass", (0, 0.36, 1.17), "U", 14); lathe([(0, 0.1), (0.14, 0.1), (0.17, 0.08), (0.17, 0)], "Brass", (0.11, 0.36, 1.06), "X", 14)
    # bolt
    moving("Bolt"); lathe([(-0.52, 0), (-0.52, 0.07), (-0.46, 0.095), (0.6, 0.095), (0.6, 0)], "Steel", (0, 0, 0.5), "F", 12)
    lathe([(0, 0.055), (0.3, 0.05)], "Steel", (0.2, -0.06, 0.5), "X", 10); lathe([(-0.09, 0), (-0.07, 0.07), (0, 0.1), (0.07, 0.07), (0.09, 0)], "Brass", (0.52, -0.06, 0.47), "X", 12)
    moving()
    # bipod, folded forward
    for s in (-1, 1): tube([(2.85, 0.14), (3.4, 0.16), (4.0, 0.2)], 0.045, "Iron", s * 0.13); lathe([(0, 0.05), (0.1, 0.08), (0.18, 0.06)], "Leather", (s * 0.13, 3.96, 0.2), "F", 10)
    guard(0.14, 0.56, 0.12, 0.4); screw(-0.28, 0.48, 0.42, 0.055); screw(1.42, 0.34, 0.42, 0.05); screw(-2.05, 0.0, 0.34, 0.05)
    return (0, 5.28, 0.5), (0, 2.2, -0.02)


def Launcher():
    grip("Leather", 0.22, 0.95, 0.34, "Brass", True)
    slab([(-0.6, 0.3, 1), (-0.5, 0.1, 1), (1.15, 0.08, 1), (1.4, 0.3, 1)], 0.42, "Iron", 0.05, 3)
    # cannon
    lathe([(-1.45, 0.0), (-1.45, 0.16), (-1.36, 0.22), (-1.28, 0.2), (-1.2, 0.36), (-1.05, 0.5), (-0.9, 0.55), (0.5, 0.52), (0.9, 0.46), (1.9, 0.42), (2.1, 0.45), (2.3, 0.56), (2.46, 0.64), (2.58, 0.64), (2.62, 0.58)], "Iron", (0, 0, 0.78), "F", 28, hollow=0.42)
    bands((-0.82, 0.42), 0.53, "Brass", 0.2, 0.78, 28, lift=0.06); bands((0.98, 1.84), 0.435, "Brass", 0.13, 0.78, 28, lift=0.055); bands((2.5,), 0.63, "Brass", 0.12, 0.78, 28, lift=0.04)
    for f, r in ((-0.82, 0.59), (0.42, 0.585)):
        for i in range(10): a = TAU * i / 10; lathe([(0, 0.05), (0.03, 0.045), (0.045, 0)], "Steel", (math.cos(a) * r, f, 0.78 + math.sin(a) * r), Matrix.Rotation(a, 4, "Y").inverted() @ Matrix.Rotation(-TAU / 4, 4, "Z"), 8)
    # caged core: crystals set between six ribs
    moving("Core")
    for i in range(6):
        a = TAU * i / 6 + TAU / 12; crystal((math.cos(a) * 0.5, -0.2, 0.78 + math.sin(a) * 0.5), 0.12, 0.9)
        a = TAU * i / 6; box((math.cos(a) * 0.56, -0.2, 0.78 + math.sin(a) * 0.56), (0.12, 1.1, 0.1), "Steel", 0.025, (0, -a + TAU / 4, 0))
    moving("Ball"); lathe([(-0.36, 0), (-0.34, 0.12), (-0.255, 0.255), (-0.12, 0.34), (0, 0.36), (0.12, 0.34), (0.255, 0.255), (0.34, 0.12), (0.36, 0)], "Iron", (0, 1.3, 0.78), "F", 20)
    bands((1.3,), 0.35, "Glow", 0.09, 0.78, 20, lift=0.02); moving()
    # shoulder rest, fore handle, fuse
    slab([(-0.55, 0.32, 1), (-0.6, 0.05), (-1.1, -0.1), (-1.6, -0.3, 1), (-1.72, 0.2), (-1.64, 0.62, 1), (-1.3, 0.4)], 0.36, "Wood", 0.035, crown=0.07)
    slab([(-1.56, -0.36, 1), (-1.76, -0.3), (-1.86, 0.16), (-1.78, 0.68), (-1.62, 0.66, 1), (-1.7, 0.2)], 0.42, "Leather", 0.04)
    slab([(1.2, 0.34, 1), (1.5, 0.34, 1), (1.46, 0.0), (1.48, -0.42, 1), (1.2, -0.42, 1), (1.24, 0.0)], 0.27, "Wood", 0.03, crown=0.06); box((0, 1.35, 0.32), (0.34, 0.5, 0.12), "Brass", 0.03); box((0, 1.34, -0.44), (0.31, 0.33, 0.08), "Brass", 0.025)
    tube([(-1.38, 0.95), (-1.42, 1.2), (-1.6, 1.32), (-1.76, 1.26)], 0.035, "Leather"); crystal((0, -1.8, 1.24), 0.055, 0.2)
    guard(0.14, 0.8, 0.12, 0.42); slab([(1.7, 1.18, 1), (1.76, 1.42, 1), (1.84, 1.42, 1), (1.98, 1.18, 1)], 0.08, "Brass", 0.015); slab([(0.3, 1.32, 1), (0.36, 1.5, 1), (0.5, 1.5, 1), (0.56, 1.32, 1)], 0.24, "Steel", 0.02); screw(1.0, 0.2, 0.42, 0.055); screw(-0.3, 0.2, 0.42, 0.055)
    return (0, 2.66, 0.78), (0, 1.34, -0.05)


def Crystal():
    crystal((0, 0, 0), 0.42, 1.7, "U")
    for a, t, L in ((0.4, 0.55, 1.0), (2.6, 0.62, 0.85), (4.5, 0.5, 1.1)):
        crystal((math.cos(a) * 0.36, math.sin(a) * 0.36, -0.3), 0.22, L, Matrix.Rotation(a, 4, "Z") @ Matrix.Rotation(t, 4, "Y") @ Matrix.Rotation(TAU / 4, 4, "X"))
    return (0, 0, 0), None


# --------------------------------------------------------------------------- hands
def flesh(chains, mat, voxel=0.022, tris=2600, relax=5):
    """One smooth skin over swept balls. A chain is [(x, f, u, radius), ...]."""
    bm = bmesh.new()
    for ch in chains:
        for a, b in zip(ch, ch[1:]):
            L = (Vector(a[:3]) - Vector(b[:3])).length; n = max(1, int(L / (min(a[3], b[3]) * 0.3)))
            for i in range(n + 1):
                t = i / n; p = [a[k] + (b[k] - a[k]) * t for k in range(4)]
                bmesh.ops.create_icosphere(bm, subdivisions=2, radius=p[3], matrix=Matrix.Translation(p[:3]))
    ob = emit(bm, mat)
    m = ob.modifiers.new("r", "REMESH"); m.mode = "VOXEL"; m.voxel_size = voxel
    m = ob.modifiers.new("s", "SMOOTH"); m.factor = 0.5; m.iterations = relax
    dg = bpy.context.evaluated_depsgraph_get(); have = sum(len(p.vertices) - 2 for p in ob.evaluated_get(dg).data.polygons)
    m = ob.modifiers.new("d", "DECIMATE"); m.ratio = min(1, tris / have); return ob


def forearm(a, b):
    """Sleeve and armoured cuff from the wrist a to the elbow b."""
    a, b = Vector(a), Vector(b); L = (b - a).length; R = (b - a).to_track_quat("Y", "Z").to_matrix().to_4x4()
    lathe([(0.02, 0.2), (0.1, 0.235), (0.3, 0.25), (0.75, 0.3), (0.82, 0.33), (0.86, 0.31), (0.86, 0.2)], "Steel", a, R, 18, 0.014)
    for f, r in ((0.09, 0.238), (0.8, 0.325)): lathe([(f - 0.045, r - 0.03), (f - 0.045, r + 0.02), (f, r + 0.04), (f + 0.045, r + 0.02), (f + 0.045, r - 0.03)], "Brass", a, R, 18)
    lathe([(0.7, 0.24), (0.95, 0.27), (1.02, 0.3), (1.3, 0.29), (1.4, 0.32), (1.75, 0.31), (1.85, 0.34), (L, 0.34), (L, 0)], "Cloth", a, R, 18)
    for i in range(3):
        lathe([(0, 0.05), (0.03, 0.045), (0.045, 0)], "Brass", a + R.to_3x3() @ Vector((0.235 + i * 0.025, 0.25 + i * 0.2, 0.1)), R @ Matrix.Rotation(-TAU / 4, 4, "Z"), 8)


def HandRight():
    """A fist round a pistol grip, first finger on the trigger."""
    z = 0.26; ch = []
    ch.append([(0.25, -0.02, 0.06, 0.1), (0.27, 0.2, 0.07, 0.092), (0.2, 0.4, 0.05, 0.085), (0.05, 0.47, 0.02, 0.078)])
    for i, u in enumerate((-0.14, -0.32, -0.49)):
        r = (0.1, 0.098, 0.088)[i]; f = z * u
        ch.append([(0.25, f - 0.02, u, r), (0.27, f + 0.17, u, r), (0.13, f + 0.31, u, r), (-0.1, f + 0.3, u, r * 0.95), (-0.23, f + 0.14, u + 0.01, r * 0.9), (-0.23, f + 0.03, u + 0.02, r * 0.85)])
    ch.append([(0.23, -0.1, 0.03, 0.13), (0.23, -0.2, -0.45, 0.13)]); ch.append([(0.12, -0.27, 0.02, 0.13), (0.12, -0.36, -0.42, 0.14)]); ch.append([(0.12, -0.3, 0.0, 0.12), (0.2, -0.55, -0.26, 0.17)])
    ch.append([(0.12, -0.36, -0.4, 0.14), (0.2, -0.55, -0.28, 0.17), (0.26, -0.8, -0.36, 0.18)])
    ch.append([(0.04, -0.29, 0.03, 0.12), (-0.15, -0.2, 0.08, 0.105), (-0.24, -0.02, 0.09, 0.095), (-0.23, 0.15, 0.07, 0.085)])
    flesh(ch, "Glove")
    # armour: a plate on the back of the hand and one on each finger
    slab([(-0.3, 0.1), (-0.05, 0.13), (0.03, 0.0), (-0.05, -0.5), (-0.18, -0.56), (-0.36, -0.44), (-0.4, -0.15)], 0.1, "Steel", 0.035, 3, x=0.35)
    slab([(-0.25, 0.0), (-0.1, 0.02), (-0.13, -0.38), (-0.24, -0.4), (-0.3, -0.2)], 0.12, "Brass", 0.02, 2, x=0.365)
    for i, u in enumerate((0.07, -0.14, -0.32, -0.49)): box((0.345, z * min(u, 0) + 0.13, u), (0.07, 0.17, 0.135), "Steel", 0.03, (0, 0, 0.1))
    forearm((0.24, -0.72, -0.34), (0.62, -2.9, -1.15)); return (0, 0, 0), None


def HandLeft():
    """The same fist mirrored: fore grips, and reaching out with the grapple."""
    HandRight(); mirror(); return (0, 0, 0), None


def mirror():
    M = Matrix.Diagonal((-1, 1, 1, 1))
    for ob, _ in parts: ob.data.transform(M); ob.data.flip_normals()


def PalmLeft():
    """An open left hand, palm up, fingers a little curled: something floats above it."""
    ch = []
    for i, x in enumerate((0.25, 0.09, -0.08, -0.24)):
        r = (0.09, 0.098, 0.096, 0.084)[i]; L = (0.92, 1.0, 0.95, 0.78)[i]; sp = x * 1.35
        ch.append([(x, 0.2, 0.0, r * 1.12), (sp, 0.2 + 0.34 * L, 0.0, r), (sp * 1.08, 0.2 + 0.58 * L, 0.1, r * 0.92), (sp * 1.12, 0.2 + 0.72 * L, 0.26, r * 0.82)])
    ch += [[(0.17, 0.2, -0.02, 0.13), (0.13, -0.3, -0.03, 0.14)], [(0.0, 0.22, -0.03, 0.13), (0.0, -0.32, -0.03, 0.15)], [(-0.17, 0.2, -0.02, 0.13), (-0.12, -0.3, -0.03, 0.14)]]
    ch.append([(0.16, -0.28, 0.0, 0.14), (0.36, -0.08, 0.05, 0.115), (0.46, 0.13, 0.14, 0.098), (0.46, 0.3, 0.25, 0.085)])
    ch.append([(0.0, -0.3, -0.03, 0.17), (0.0, -0.55, -0.06, 0.17), (0.0, -0.8, -0.1, 0.18)])
    flesh(ch, "Glove")
    slab([(-0.38, -0.13, 1), (0.22, -0.12, 1), (0.16, -0.21), (-0.3, -0.22)], 0.44, "Steel", 0.035, 3)
    slab([(-0.28, -0.17, 1), (0.1, -0.17, 1), (0.05, -0.25), (-0.22, -0.255)], 0.26, "Brass", 0.02, 2)
    for i, x in enumerate((0.25, 0.09, -0.08, -0.24)): box((x * 1.25, 0.42, -0.1), (0.14, 0.19, 0.06), "Steel", 0.026)
    forearm((0.0, -0.7, -0.08), (0.0, -3.1, -0.5)); return (0, 0, 0), None


def PalmRight():
    PalmLeft(); mirror(); return (0, 0, 0), None


def Flame():
    """A teardrop of fire with smaller tongues round it."""
    def tongue(at, r, h, lean, turn):
        prof = [(0, 0), (h * 0.05, r * 0.6), (h * 0.2, r), (h * 0.38, r * 0.86), (h * 0.62, r * 0.45), (h * 0.85, r * 0.15), (h, 0)]
        ob = lathe(prof, "Glow", (0, 0, 0), "U", 9)
        for v in ob.data.vertices:
            k = max(0, v.co.z / h); a = turn + k * 2.2; b = lean * k * k
            v.co = Vector((v.co.x + math.cos(a) * b + at[0], v.co.y + math.sin(a) * b + at[1], v.co.z + at[2]))
    tongue((0, 0, -0.36), 0.36, 1.25, 0.16, 0.4)
    for i in range(4): a = TAU * i / 4 + 0.5; tongue((math.cos(a) * 0.2, math.sin(a) * 0.2, -0.3), 0.2, 0.72 + 0.12 * (i % 2), 0.22, a)
    return (0, 0, 0), None


def Storm():
    """A crystal held between two brass rings."""
    crystal((0, 0, 0), 0.24, 0.86, "U"); moving("Ring")
    lathe([(-0.045, 0.44), (-0.03, 0.49), (0.03, 0.49), (0.045, 0.44), (-0.045, 0.44)], "Brass", (0, 0, 0), "F", 28, ring=True)
    moving("Band"); lathe([(-0.04, 0.55), (-0.025, 0.595), (0.025, 0.595), (0.04, 0.55), (-0.04, 0.55)], "Steel", (0, 0, 0), "U", 30, ring=True)
    for i in range(4): a = TAU * i / 4; crystal((math.cos(a) * 0.58, math.sin(a) * 0.58, 0), 0.055, 0.24, "U")
    moving(); return (0, 0, 0), None


def arm():
    """A jointed iron arm reaching down from above. The tool hangs at the origin."""
    for s in (-1, 1):
        slab([(-0.3, 0.42), (-0.12, 0.5, 1), (-1.25, 2.3, 1), (-1.46, 2.22)], 0.09, "Iron", 0.025, x=s * 0.17)
        slab([(-1.2, 2.1), (-1.0, 2.2), (-0.55, 4.6, 1), (-0.8, 4.66, 1)], 0.1, "Iron", 0.025, x=s * 0.19)
        slab([(-0.42, 0.75), (-0.33, 0.8), (-1.16, 2.1), (-1.25, 2.04)], 0.05, "Brass", 0.012, x=s * 0.235)
    lathe([(-0.3, 0), (-0.3, 0.17), (-0.26, 0.2), (0.26, 0.2), (0.3, 0.17), (0.3, 0)], "Brass", (0, -1.22, 2.2), "X", 18, 0.01)
    lathe([(-0.34, 0), (-0.34, 0.08), (0.34, 0.08), (0.34, 0)], "Steel", (0, -1.22, 2.2), "X", 6)
    tube([(-0.36, 0.72), (-0.8, 1.5), (-1.2, 2.05), (-1.0, 2.9), (-0.74, 4.5)], 0.06, "Leather")
    lathe([(0.5, 0.085), (1.2, 0.085), (1.22, 0.12), (2.0, 0.12)], "Steel", (0, -0.06, 0.5), Matrix.Rotation(math.radians(122), 4, "X"), 12)
    lathe([(-0.27, 0), (-0.27, 0.2), (-0.22, 0.24), (0.22, 0.24), (0.27, 0.2), (0.27, 0)], "Iron", (0, -0.2, 0.45), "X", 18, 0.012)
    lathe([(-0.31, 0), (-0.31, 0.1), (0.31, 0.1), (0.31, 0)], "Brass", (0, -0.2, 0.45), "X", 6)
    box((0, -0.12, 0.2), (0.3, 0.4, 0.34), "Iron", 0.05)


def Mortar():
    """The arm that throws grenades: a stubby tube with the next one showing."""
    arm(); moving("Tube")
    lathe([(-0.62, 0), (-0.62, 0.2), (-0.52, 0.32), (-0.4, 0.35), (0.62, 0.33), (0.7, 0.4), (0.84, 0.43), (0.92, 0.4)], "Iron", (0, 0.1, -0.1), "F", 22, hollow=0.31)
    bands((-0.3, 0.3), 0.335, "Brass", 0.13, -0.1, 22); bands((0.82,), 0.42, "Brass", 0.08, -0.1, 22, lift=0.03)
    for s in (-1, 1): crystal((s * 0.345, 0.12, -0.1), 0.07, 0.42)
    slab([(0.3, 0.2, 1), (0.36, 0.42, 1), (0.44, 0.42, 1), (0.52, 0.2, 1)], 0.07, "Brass", 0.012)
    moving("Shot"); shell((0, 0.78, -0.1), 0.72); moving(); return (0, 1.05, -0.1), None


def shell(at, k):
    x, f, u = at
    ball = [(math.sin(t) * 0.38 * k, max(0, math.cos(t)) * 0.38 * k if abs(math.cos(t)) > 1e-6 else 0) for t in [TAU / 4 * (i / 5 - 1) for i in range(11)]]
    lathe([(a, r) for a, r in ball], "Iron", at, "F", 20)
    bands((f,), 0.37 * k, "Brass", 0.12 * k, u, 20, x, lift=0.03)
    lathe([(0.32 * k, 0.12 * k), (0.46 * k, 0.12 * k), (0.48 * k, 0.09 * k), (0.48 * k, 0)], "Brass", at, "F", 10)
    crystal((x, f + 0.52 * k, u), 0.07 * k, 0.26 * k)


def Grenade(): shell((0, 0, 0), 1.0); return (0, 0, 0), None


def Saw():
    """The arm that throws a saw blade."""
    arm(); box((0, 0.12, 0.06), (0.16, 0.6, 0.2), "Steel", 0.04); moving("Disc"); disc((0, 0.42, -0.1), 0.62); moving(); return (0, 0.42, -0.1), None


def disc(at, r):
    x, f, u = at; bm = bmesh.new(); n = 14; ring = []
    for i in range(n):
        a, b = TAU * i / n, TAU * (i + 0.62) / n
        ring += [(math.cos(a) * r * 0.82, math.sin(a) * r * 0.82), (math.cos(b) * r * 1.08, math.sin(b) * r * 1.08)]
    lo = [bm.verts.new((-0.035 + x, p[0] + f, p[1] + u)) for p in ring]; hi = [bm.verts.new((0.035 + x, p[0] + f, p[1] + u)) for p in ring]
    bm.faces.new(lo[::-1]); bm.faces.new(hi)
    for i in range(len(ring)): j = (i + 1) % len(ring); bm.faces.new((lo[i], lo[j], hi[j], hi[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); emit(bm, "Steel", 0.012)
    for s in (-1, 1):
        R = Matrix.Rotation(-s * TAU / 4, 4, "Z")
        lathe([(0.02, r * 0.6), (0.05, r * 0.58), (0.055, r * 0.5), (0.03, r * 0.48)], "Brass", (x, f, u), R, 24, ring=True)
        lathe([(0, r * 0.3), (0.08, r * 0.28), (0.11, r * 0.16), (0.11, 0)], "Brass", (x, f, u), R, 16)
        lathe([(0.1, r * 0.13), (0.15, 0)], "Glow", (x, f, u), R, 6)


def Blade(): disc((0, 0, 0), 0.62); return (0, 0, 0), None


def leaves(lo, hi, n, thin="u", mat="Paper"):
    """A block of paper between two corners, made of uneven leaves so its edges read as pages."""
    k = "xfu".index(thin); step = (hi[k] - lo[k]) / n; rnd = random.Random(7)
    for i in range(n):
        inset = rnd.uniform(0, 0.03); a, b = list(lo), list(hi)
        for q in range(3):
            if q != k: a[q] += inset; b[q] -= inset
        a[k] = lo[k] + i * step; b[k] = a[k] + step * 0.8
        box([(x + y) / 2 for x, y in zip(a, b)], [y - x for x, y in zip(a, b)], mat, 0.0)


def stroke(points, w=0.03, d=0.03, mat="Glow"):
    """A crooked line of (x, f, u) points: cracks and runes."""
    for a, b in zip(points, points[1:]):
        a, b = Vector(a), Vector(b); v = b - a
        bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1)
        bm.transform(Matrix.Translation((a + b) / 2) @ v.to_track_quat("Y", "Z").to_matrix().to_4x4() @ Matrix.Diagonal((w, v.length + w * 0.6, d, 1))); emit(bm, mat)


def turned(first, M):
    """Moves every piece made since `first`."""
    for ob, _ in parts[first:]:
        ob.data.transform(M)


def Embers():
    """Flamethrower: a burnt tome for a body. The lid bites open and the fire comes out through the bell."""
    grip("Leather", 0.22, 0.9, 0.32, "Brass", True); guard(0.14, 0.72, 0.16, 0.4)
    slab([(-0.5, 0.36, 1), (-0.42, 0.16, 1), (1.16, 0.14, 1), (1.3, 0.36, 1)], 0.4, "Iron", 0.04)
    # the tome, lying flat with its spine on the left and page ends toward you
    box((0, 0.28, 0.40), (0.74, 1.5, 0.09), "Char", 0.03)
    leaves((-0.30, -0.42, 0.45), (0.33, 0.96, 0.66), 6)
    box((0.02, 0.27, 0.675), (0.58, 1.3, 0.03), "Glow", 0.0)
    lathe([(-0.75, 0.0), (-0.75, 0.2), (0.75, 0.2), (0.75, 0.0)], "Char", (-0.33, 0.28, 0.58), "F", 16, 0.02, sx=0.42)
    for f in (-0.32, 0.08, 0.48, 0.88): lathe([(-0.04, 0.19), (-0.03, 0.225), (0.03, 0.225), (0.04, 0.19)], "Brass", (-0.33, f, 0.58), "F", 16, sx=0.5, ring=True)
    moving("Lid")
    box((0, 0.28, 0.76), (0.74, 1.5, 0.09), "Char", 0.03)
    for s in (-1, 1):
        for f in (-0.40, 0.96): box((0.27 * s if s > 0 else -0.24, f, 0.765), (0.22, 0.18, 0.12), "Brass", 0.03)
    # cracks still burning in the cover
    stroke([(-0.02, -0.28, 0.81), (0.07, -0.08, 0.81), (-0.05, 0.12, 0.81), (0.06, 0.34, 0.81), (-0.03, 0.56, 0.81), (0.08, 0.84, 0.81)], 0.05)
    stroke([(0.07, -0.08, 0.81), (0.24, 0.04, 0.81), (0.31, 0.2, 0.81)], 0.034); stroke([(-0.05, 0.12, 0.81), (-0.2, 0.22, 0.81), (-0.25, 0.44, 0.81)], 0.034); stroke([(-0.03, 0.56, 0.81), (0.16, 0.6, 0.81), (0.3, 0.74, 0.81)], 0.034)
    moving()
    # jaws of the clasp, then the bell
    slab([(0.94, 0.3, 1), (1.02, 0.84, 1), (1.18, 0.8, 1), (1.32, 0.66, 1), (1.32, 0.34, 1)], 0.5, "Iron", 0.04)
    lathe([(1.2, 0.2), (1.42, 0.17), (1.7, 0.19), (1.92, 0.27), (2.08, 0.4), (2.2, 0.5), (2.25, 0.5), (2.22, 0.44), (2.08, 0.34), (1.92, 0.21), (1.75, 0.12), (1.75, 0)], "Brass", (0, 0, 0.54), "F", 28)
    bands((1.38, 1.62), 0.19, "Iron", 0.1, 0.54); lathe([(1.74, 0.0), (1.9, 0.15), (2.12, 0.1), (2.42, 0.0)], "Glow", (0, 0, 0.54), "F", 6)
    for i in range(6): a = TAU * i / 6; lathe([(0, 0.035), (0.03, 0.03), (0.045, 0)], "Iron", (math.cos(a) * 0.47, 2.2, 0.54 + math.sin(a) * 0.47), Matrix.Rotation(a, 4, "Y").inverted() @ Matrix.Rotation(-TAU / 4, 4, "Z"), 8)
    # fuel
    moving("Tank")
    lathe([(0.78, 0.0), (0.78, 0.1), (0.84, 0.17), (1.5, 0.17), (1.56, 0.1), (1.56, 0.0)], "Glow", (0, 0, -0.04), "F", 14)
    bands((0.86, 1.17, 1.48), 0.165, "Brass", 0.1, -0.04); moving(); tube([(1.52, -0.04), (1.74, -0.02), (1.78, 0.18), (1.66, 0.36)], 0.045, "Leather")
    return (0, 2.24, 0.54), None


def shard(at, length, width, turn=0.0, tip=0.0, mat="Glow", n=5):
    """A jagged icicle pointing forward, turned sideways and tipped up."""
    lathe([(0, width * 0.75), (length * 0.22, width), (length * 0.6, width * 0.62), (length, 0.0)], mat, at, Matrix.Rotation(turn, 4, "Z") @ Matrix.Rotation(tip, 4, "X"), n)


def Winter():
    """Breech cannon: the book faces you and is the breech. Its cover opens like a vault door."""
    grip("Leather", 0.22, 0.9, 0.3, "Steel", True); guard(0.14, 0.72, 0.12, 0.4, "Steel")
    slab([(-0.4, 0.2, 1), (-0.36, 0.06, 1), (1.0, 0.06, 1), (1.2, 0.3, 1), (0.1, 0.3, 1)], 0.36, "Iron", 0.04)
    c = 0.54
    # front cover, spine, and pages cut out round the chamber
    box((0, 0.06, c), (0.94, 0.09, 0.8), "Rime", 0.03)
    lathe([(-0.4, 0.0), (-0.4, 0.23), (0.4, 0.23), (0.4, 0.0)], "Rime", (-0.44, -0.2, c), Matrix.Rotation(TAU / 4, 4, "X"), 16, 0.02, sx=0.45)
    for u in (-0.26, 0.0, 0.26): lathe([(-0.035, 0.22), (-0.03, 0.255), (0.03, 0.255), (0.035, 0.22)], "Steel", (-0.44, -0.2, c + u), Matrix.Rotation(TAU / 4, 4, "X"), 16, sx=0.5, ring=True)
    for x0, x1, u0, u1 in ((-0.4, -0.19, -0.35, 0.35), (0.19, 0.42, -0.35, 0.35), (-0.19, 0.19, 0.19, 0.35), (-0.19, 0.19, -0.35, -0.19)):
        leaves((x0, -0.41, c + u0), (x1, 0.02, c + u1), 6, "f")
    lathe([(-0.42, 0.19), (-0.40, 0.23), (-0.36, 0.23), (-0.36, 0.19)], "Steel", (0, 0, c), "F", 20, ring=True)
    # the cover you see: snowflake, corners and a latch
    moving("Door"); box((0, -0.46, c), (0.94, 0.09, 0.8), "Rime", 0.03)
    for x in (-0.38, 0.40):
        for u in (-0.32, 0.32): box((x, -0.465, c + u), (0.19, 0.12, 0.17), "Steel", 0.03)
    for i in range(3):
        a = TAU * i / 6 + TAU / 4; dx, du = math.cos(a), math.sin(a); stroke([(-dx * 0.25, -0.51, c - du * 0.25), (dx * 0.25, -0.51, c + du * 0.25)], 0.036, 0.036)
    for i in range(6):
        a = TAU * i / 6 + TAU / 4
        for q in (-0.6, 0.6): stroke([(math.cos(a) * 0.14, -0.51, c + math.sin(a) * 0.14), (math.cos(a) * 0.14 + math.cos(a + q) * 0.09, -0.51, c + math.sin(a) * 0.14 + math.sin(a + q) * 0.09)], 0.026, 0.03)
    moving(); box((0.5, -0.2, c), (0.07, 0.62, 0.16), "Steel", 0.025)
    moving("Shard"); shard((0, -0.36, c), 0.62, 0.15, n=6); lathe([(-0.4, 0.0), (-0.4, 0.15), (-0.34, 0.165), (-0.3, 0.15), (-0.3, 0.0)], "Steel", (0, 0, c), "F", 16)
    # short fat barrel with frost bitten into it
    moving(); lathe([(0.1, 0.36), (0.26, 0.38), (0.34, 0.29), (1.3, 0.27), (1.36, 0.36), (1.6, 0.4), (1.66, 0.36)], "Steel", (0, 0, c), "F", 10, 0.015, hollow=0.3)
    bands((0.52, 1.12), 0.285, "Iron", 0.12, c, 10)
    for i, (f, L) in enumerate(((0.56, 0.2), (0.76, 0.34), (0.94, 0.26), (1.2, 0.36), (1.42, 0.22))):
        for s in (-1, 1): lathe([(0, 0.06), (L * 0.3, 0.055), (L, 0.0)], "Glow", (s * 0.2, f + 0.04 * s, c - 0.18), Matrix.Rotation(-TAU / 4 + s * 0.0, 4, "X") @ Matrix.Rotation(-s * 0.3, 4, "Z"), 5)
    moving("Crown"); shard((0, 1.3, c), 1.2, 0.17, n=6)
    for i in range(6): a = TAU * i / 6 + 0.3; shard((math.cos(a) * 0.17, 1.34, c + math.sin(a) * 0.17), (0.72, 0.9)[i % 2], 0.1, -math.cos(a) * 0.24, math.sin(a) * 0.24)
    moving(); screw(0.2, 0.18, 0.37, 0.05); screw(0.85, 0.18, 0.37, 0.05)
    return (0, 2.3, c), None


def part_cradle(s):
    global part_of; keep, part_of = part_of, ""; box((s * 0.24, 0.2, 0.66), (0.06, 1.02, 0.14), "Brass", 0.025); part_of = keep


def Storms():
    """Coil rifle: the book stands in the top like a magazine; the barrel is a lightning rod."""
    grip("Leather", 0.22, 0.9, 0.3, "Brass", True); guard(0.14, 0.72, 0.16, 0.4)
    slab([(-0.62, 0.2, 1), (-0.7, 0.44, 1), (-0.56, 0.6, 1), (1.0, 0.6, 1), (1.12, 0.46, 1), (1.04, 0.14, 1), (0.1, 0.12, 1)], 0.4, "Iron", 0.045)
    lathe([(-0.92, 0.0), (-0.92, 0.09), (-0.86, 0.15), (-0.78, 0.09), (-0.7, 0.17), (-0.6, 0.17)], "Brass", (0, 0, 0.4), "F", 16); crystal((0, -0.95, 0.4), 0.06, 0.16)
    # the book, spine down in a brass cradle, pages up
    moving("Book")
    for s in (-1, 1):
        box((s * 0.2, 0.2, 0.87), (0.06, 0.94, 0.62), "Navy", 0.025); part_cradle(s)
        for f in (-0.2, 0.6): box((s * 0.205, f, 1.12), (0.085, 0.16, 0.16), "Brass", 0.025)
        stroke([(s * 0.238, 0.32, 1.13), (s * 0.238, 0.1, 0.94), (s * 0.238, 0.28, 0.94), (s * 0.238, 0.08, 0.76)], 0.05, 0.05)
    leaves((-0.16, -0.23, 0.62), (0.16, 0.63, 1.11), 9, "x")
    moving("Leaf")
    for i, (x, a) in enumerate(((-0.09, -0.3), (0.0, 0.06), (0.09, 0.34))):
        k = len(parts); box((0, 0.2, 0.1), (0.014, 0.8, 0.26), "Paper", 0.0); turned(k, Matrix.Translation((x, 0, 1.07)) @ Matrix.Rotation(a, 4, "Y"))
    moving()
    # rod, coils and fork
    lathe([(0.9, 0.17), (1.15, 0.17), (1.2, 0.075), (2.75, 0.06)], "Steel", (0, 0, 0.42), "F", 14)
    moving("Coil")
    for f, r in ((1.4, 0.34), (1.72, 0.28), (2.02, 0.22)):
        n, m = 26, 8; bm = bmesh.new(); rr = [[bm.verts.new(((r + math.cos(TAU * j / m) * 0.055) * math.cos(TAU * i / n), f + math.sin(TAU * j / m) * 0.055, 0.42 + (r + math.cos(TAU * j / m) * 0.055) * math.sin(TAU * i / n))) for j in range(m)] for i in range(n)]
        for i in range(n):
            for j in range(m): bm.faces.new((rr[i][j], rr[(i + 1) % n][j], rr[(i + 1) % n][(j + 1) % m], rr[i][(j + 1) % m]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces); emit(bm, "Brass")
        for i in range(3): a = TAU * i / 3 + f; box((math.cos(a) * r * 0.55, f, 0.42 + math.sin(a) * r * 0.55), (0.05, 0.06, r * 0.9), "Iron", 0.012, (0, -a + TAU / 4, 0))
    moving(); bands((1.56, 1.88, 2.2), 0.08, "Glow", 0.07, 0.42, 12)
    for s in (-1, 1): tube([(2.4, 0.42), (2.52, 0.42 + s * 0.22), (2.8, 0.42 + s * 0.27), (3.02, 0.42 + s * 0.13)], 0.045, "Brass")
    crystal((0, 2.88, 0.42), 0.09, 0.42); tube([(0.95, 0.5), (1.12, 0.84), (1.35, 0.86), (1.42, 0.74)], 0.032, "Leather"); screw(-0.45, 0.4, 0.4, 0.05); screw(0.85, 0.36, 0.4, 0.05)
    return (0, 3.05, 0.42), None


def Seekers():
    """Revolver: the cylinder is a wheel of pages, and a glass eye looks for the target."""
    grip("Wood", 0.3, 0.92, 0.32, "Brass"); guard(0.14, 0.72, 0.1, 0.4)
    slab([(-0.3, 0.2, 1), (-0.36, 0.52), (-0.2, 0.68, 1), (-0.08, 0.36), (0.2, 0.1, 1), (0.1, 0.02, 1)], 0.34, "Violet", 0.035)
    slab([(0.0, 0.14, 1), (0.0, 0.0, 1), (1.1, -0.02, 1), (1.3, 0.2, 1), (1.3, 0.74, 1), (1.12, 0.74, 1), (1.02, 0.2), (0.9, 0.1, 1)], 0.36, "Violet", 0.035)
    at = Vector((0, 0.52, 0.56))
    moving("Wheel")
    for i in range(22):
        k = len(parts); box((0, 0, 0.27), (0.42, 0.016, 0.36), "Paper", 0.0); turned(k, Matrix.Translation(at) @ Matrix.Rotation(TAU * i / 22, 4, "X"))
    for i in range(6):
        k = len(parts); box((0, 0, 0.28), (0.47, 0.03, 0.4), "Violet", 0.01); box((0, 0, 0.47), (0.2, 0.05, 0.05), "Glow", 0.0); turned(k, Matrix.Translation(at) @ Matrix.Rotation(TAU * (i + 0.25) / 6, 4, "X"))
    lathe([(-0.3, 0.0), (-0.3, 0.09), (0.3, 0.09), (0.3, 0.0)], "Steel", at, "X", 14, 0.01)
    moving()
    for s in (-1, 1):
        R = Matrix.Rotation(-s * TAU / 4, 4, "Z"); lathe([(0, 0.4), (0.05, 0.42), (0.08, 0.38), (0.05, 0.34), (0, 0.35)], "Brass", at + Vector((s * 0.26, 0, 0)), R, 28, ring=True)
        lathe([(0, 0.13), (0.08, 0.12), (0.11, 0.06), (0.11, 0)], "Brass", at + Vector((s * 0.26, 0, 0)), R, 14)
        for i in range(3): a = TAU * i / 3 + 0.5; box((s * 0.29, at.y + math.cos(a) * 0.24, at.z + math.sin(a) * 0.24), (0.04, 0.28, 0.06), "Brass", 0.012, (a, 0, 0))
        slab([(-0.24, 0.5, 1), (-0.2, 0.66, 1), (0.36, 0.66), (0.36, 0.46)], 0.05, "Iron", 0.015, x=s * 0.33); slab([(0.7, 0.48), (0.7, 0.64), (1.24, 0.66, 1), (1.24, 0.46, 1)], 0.05, "Iron", 0.015, x=s * 0.33)
        box((s * 0.25, 1.2, 0.56), (0.2, 0.12, 0.18), "Iron", 0.02); box((s * 0.25, -0.22, 0.58), (0.2, 0.1, 0.15), "Iron", 0.02)
    # three quills for barrels
    for i in range(3):
        a = TAU * i / 3 + TAU / 4; c, u = math.cos(a) * 0.13, 0.5 + math.sin(a) * 0.13
        lathe([(1.2, 0.09), (1.95, 0.075), (2.0, 0.1), (2.08, 0.1), (2.26, 0.035)], "Brass", (c, 0, u), "F", 12, 0.0, hollow=0.02); crystal((c, 2.24, u), 0.04, 0.26)
    bands((1.42, 1.84), 0.2, "Iron", 0.1, 0.5)
    # the eye, in a brass socket on top
    moving("Eye"); e = Vector((0, 1.16, 1.0))
    lathe([(-0.17, 0), (-0.147, 0.085), (-0.085, 0.147), (0, 0.17), (0.085, 0.147), (0.147, 0.085), (0.17, 0)], "Glow", e, "F", 16)
    lathe([(-0.2, 0.0), (-0.185, 0.06), (-0.15, 0.085)], "Iron", e, "F", 12); lathe([(0.15, 0.085), (0.185, 0.06), (0.2, 0.0)], "Iron", e, "F", 12)
    moving(); lathe([(-0.05, 0.17), (-0.045, 0.235), (0.045, 0.235), (0.05, 0.17)], "Brass", e, "F", 22, ring=True); slab([(1.08, 0.7, 1), (1.1, 0.82, 1), (1.22, 0.82, 1), (1.26, 0.7, 1)], 0.16, "Brass", 0.02)
    screw(-0.1, 0.3, 0.33, 0.05)
    return (0, 2.3, 0.5), None


def HandCradle():
    """A left hand under a fore end: palm up, thumb on the left, fingers on the right."""
    ch = []
    for i, f in enumerate((0.3, 0.12, -0.06, -0.23)):
        r = (0.095, 0.1, 0.097, 0.088)[i]; h = (0.0, 0.03, 0.02, -0.03)[i]
        ch.append([(-0.05, f, -0.18, r), (0.17, f, -0.15, r), (0.29, f + 0.01, 0.0, r * 0.95), (0.29, f + 0.02, 0.16 + h, r * 0.88), (0.24, f + 0.02, 0.25 + h, r * 0.8)])
    ch.append([(-0.1, 0.25, -0.2, 0.12), (-0.1, -0.25, -0.2, 0.13)]); ch.append([(0.05, 0.2, -0.2, 0.11), (0.03, -0.25, -0.2, 0.12)])
    ch.append([(-0.15, -0.18, -0.18, 0.13), (-0.28, 0.0, -0.08, 0.11), (-0.3, 0.2, 0.05, 0.095), (-0.28, 0.36, 0.14, 0.085)])
    ch.append([(-0.05, -0.2, -0.22, 0.14), (-0.12, -0.45, -0.32, 0.17), (-0.2, -0.7, -0.44, 0.18)])
    flesh(ch, "Glove")
    slab([(-0.3, -0.27, 1), (0.28, -0.27, 1), (0.2, -0.36), (-0.2, -0.38)], 0.3, "Steel", 0.035, 3, x=-0.06)
    slab([(-0.2, -0.3, 1), (0.16, -0.3, 1), (0.1, -0.395), (-0.12, -0.41)], 0.18, "Brass", 0.02, 2, x=-0.06)
    for i, f in enumerate((0.31, 0.13, -0.05, -0.22)): box((0.365, f, 0.01), (0.06, 0.135, 0.17), "Steel", 0.028)
    forearm((-0.18, -0.62, -0.4), (-0.95, -2.7, -1.45)); return (0, 0, 0), None


# --------------------------------------------------------------------------- finish
def finish(edge=0.3):
    """Apply modifiers, join per material, refine, then bake shading. Returns {mat: object}."""
    dg = bpy.context.evaluated_depsgraph_get(); groups = {}
    for ob, mat in parts:
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg)); groups.setdefault(mat, bmesh.new()).from_mesh(me)
    out = {}
    for mat, bm in groups.items():
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-4)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        glow = kind(mat) == "Glow"
        if not glow:
            for _ in range(3):  # long edges carry no shading detail, so split them
                es = [e for e in bm.edges if e.calc_length() > edge]
                if not es: break
                bmesh.ops.subdivide_edges(bm, edges=es, cuts=1); bmesh.ops.triangulate(bm, faces=bm.faces)
        me = bpy.data.meshes.new("G_" + mat); bm.to_mesh(me); bm.free(); ob = bpy.data.objects.new("G_" + mat, me); bpy.context.collection.objects.link(ob)
        bpy.context.view_layer.objects.active = ob; ob.select_set(True)
        for p in me.polygons: p.use_smooth = not glow
        if not glow:
            me.set_sharp_from_angle(angle=math.radians(38)); m = ob.modifiers.new("w", "WEIGHTED_NORMAL"); m.keep_sharp = True; m.weight = 60
            bpy.ops.object.modifier_apply(modifier="w")
        ob.select_set(False); out[mat] = ob
    for ob, _ in parts: bpy.data.objects.remove(ob)
    parts.clear()
    V, F = [], []
    for ob in out.values():
        k = len(V); V += [v.co.copy() for v in ob.data.vertices]; F += [[i + k for i in p.vertices] for p in ob.data.polygons]
    tree = BVHTree.FromPolygons(V, F); rnd = random.Random(4)
    dirs = []
    while len(dirs) < 40:
        d = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1)))
        if 0.05 < d.length < 1: dirs.append(d.normalized())
    for mat, ob in out.items():
        me = ob.data; wear = MATS[kind(mat)][3]; at = me.color_attributes.new("Shade", "FLOAT_COLOR", "POINT"); nb = [[] for _ in me.vertices]
        for e in me.edges: a, b = e.vertices; nb[a].append(b); nb[b].append(a)
        occ, cur = [], []
        for v in me.vertices:
            o = v.co + v.normal * 0.012; h = t = 0.0
            for d in dirs:
                c = d.dot(v.normal)
                if c <= 0.05: continue
                t += c; hit = tree.ray_cast(o, d, 0.55)
                if hit[0] is not None: h += c * (1 - hit[3] / 0.55) ** 0.6
            occ.append(h / t if t else 0)
            q = [(me.vertices[j].co - v.co).normalized().dot(v.normal) for j in nb[v.index]]; cur.append(-sum(q) / len(q) if q else 0)
        for v in me.vertices:
            i = v.index; s = 1.0
            if kind(mat) != "Glow":
                ao = 1 - 0.82 * min(1, occ[i] * 1.25); w = max(0, min(1, (cur[i] - 0.06) * 3.2)) * wear
                grime = 0.92 + 0.08 * math.sin(v.co.y * 9 + v.co.z * 7) * math.cos(v.co.x * 11 + v.co.y * 4)
                if kind(mat) == "Wood": grime *= 0.86 + 0.14 * math.sin(v.co.z * 58 + 2.2 * math.sin(v.co.y * 3.1) + v.co.x * 9)
                s = min(1, 0.60 * ao * grime + 0.4 * w * (0.4 + 0.6 * ao))
            at.data[i].color = (s, s, s, 1)
    return out


LEFT = dict(SMG="HandLeft", Launcher="HandLeft", Shotgun="HandCradle", Rifle="HandCradle", Marksman="HandCradle")
SIGHT = dict(Pistol=0.88, SMG=1.08, Shotgun=0.84, Rifle=1.17, Revolver=1.16, Marksman=1.36, Launcher=1.52)


# Where each moving part turns, as (x, f, u). GunMoves says how.
PIVOT = dict(
    Pistol=dict(Slide=(0, 0, 0.6), Hammer=(0, -0.27, 0.54), Mag=(0, -0.1, -0.3)),
    SMG=dict(Mag=(0, 0.98, -0.16), Bolt=(0, 0.72, 0.68)),
    Shotgun=dict(Barrels=(0, 0.86, 0.16), Hammer=(0, -0.12, 0.62), Shells=(0, 0.75, 0.5)),
    Rifle=dict(Mag=(0, 0.93, 0.16), Bolt=(0, 0.62, 0.71)),
    Revolver=dict(Cylinder=(0, 0.55, 0.44), Hammer=(0, -0.2, 0.72)),
    Marksman=dict(Bolt=(0, 0, 0.5), Mag=(0, 0.77, 0.1)),
    Launcher=dict(Core=(0, -0.2, 0.78), Ball=(0, 1.3, 0.78)),
    Embers=dict(Lid=(0, -0.45, 0.72), Tank=(0, 1.17, -0.04)),
    Winter=dict(Door=(-0.44, -0.46, 0.54), Shard=(0, -0.2, 0.54), Crown=(0, 1.5, 0.54)),
    Storms=dict(Book=(0, 0.2, 0.87), Coil=(0, 1.7, 0.42), Leaf=(0, 0.2, 1.07)),
    Seekers=dict(Wheel=(0, 0.52, 0.56), Eye=(0, 1.16, 1.0)),
    Storm=dict(Ring=(0, 0, 0), Band=(0, 0, 0)),
    Mortar=dict(Tube=(0, 0, 0.1), Shot=(0, 0.78, -0.1)),
    Saw=dict(Disc=(0, 0.42, -0.1)),
)


def export(name, objs, muzzle, left, path):
    """One folder per gun, one module per material: Studio refuses scripts over 200,000 characters."""
    d = os.path.join(path, "server", "GunMeshData", name); os.makedirs(d, exist_ok=True); total = [0, 0, 0]; head = "-- Generated by tools/blender_guns.py. Do not edit by hand.\n"
    b64 = lambda b: base64.b64encode(b).decode()
    for mat, ob in objs.items():
        me = ob.data; col = me.color_attributes["Shade"].data; seen = {}; vb = bytearray(); tb = bytearray(); nrm = me.corner_normals
        for p in me.polygons:
            for li in p.loop_indices:
                vi = me.loops[li].vertex_index; c = me.vertices[vi].co; n = nrm[li].vector if kind(mat) != "Glow" else p.normal
                sh = col[vi].color[0] if kind(mat) != "Glow" else 0.72 + 0.28 * max(0, n.dot(Vector((0.3, -0.4, 0.86))))
                key = (round(c.x * 4000), round(c.z * 4000), round(-c.y * 4000), round(n.x * 127), round(n.z * 127), round(-n.y * 127), round(sh * 51) * 5)
                if key not in seen: seen[key] = len(seen); vb += struct.pack("<hhhbbbB", *key)
                tb += struct.pack("<H", seen[key])
        t = head + 'return {\n\tVertices = "%s",\n\tTriangles = "%s",\n}\n' % (b64(bytes(vb)), b64(bytes(tb)))
        assert len(seen) < 65536 and len(t) < 195000, (name, mat, len(t)); total[0] += len(seen); total[1] += len(me.polygons); total[2] += len(t)
        open(os.path.join(d, mat + ".luau"), "w", newline="\n").write(t)
    v3 = lambda p: "Vector3.new(%.3f, %.3f, %.3f)" % (p[0], p[2], -p[1])
    s = head + "return {\n\tMuzzle = %s,\n" % v3(muzzle) + ("\tLeftGrip = %s,\n" % v3(left) if left else "") + ('\tLeftHand = "%s",\n' % LEFT[name] if left else "") + ("\tPivots = {\n" + "".join("\t\t%s = %s,\n" % (k, v3(v)) for k, v in PIVOT[name].items()) + "\t},\n" if name in PIVOT else "") + "}\n"
    if name in SIGHT or name in PIVOT:
        q = os.path.join(path, "shared", "Modules", "GunInfo"); os.makedirs(q, exist_ok=True); open(os.path.join(q, name + ".luau"), "w", newline="\n").write(s)
    print("GUN", name, "verts", total[0], "tris", total[1], "KB", total[2] // 1024)


GLOW = dict(Pistol=(1, .72, .28), SMG=(.3, .8, 1), Shotgun=(1, .4, .16), Rifle=(.35, 1, .45), Revolver=(1, .2, .2), Marksman=(.62, .4, 1), Launcher=(1, .6, .12), Crystal=(.3, .8, 1))


def render(name, objs, path, view=None, aim=False):
    for o in [o for o in bpy.context.scene.objects if o.type in ("LIGHT", "CAMERA")]: bpy.data.objects.remove(o)
    sc = bpy.context.scene; pts = [ob.matrix_world @ v.co for ob in objs.values() for v in ob.data.vertices]
    lo = Vector([min(p[i] for p in pts) for i in range(3)]); hi = Vector([max(p[i] for p in pts) for i in range(3)]); c = (lo + hi) / 2
    for mat, ob in objs.items():
        if view: mat = mat[0]; ob.matrix_world = view
        m = bpy.data.materials.new(mat); m.use_nodes = True; nt = m.node_tree; b = nt.nodes["Principled BSDF"]; col, me, ro, _ = MATS[kind(mat)]
        if kind(mat) == "Glow":
            g = GLOW.get(name, (1, 1, 1)); b.inputs["Base Color"].default_value = (*g, 1); b.inputs["Emission Color"].default_value = (*g, 1); b.inputs["Emission Strength"].default_value = 2.2
        else:
            a = nt.nodes.new("ShaderNodeVertexColor"); a.layer_name = "Shade"; mx = nt.nodes.new("ShaderNodeMix"); mx.data_type = "RGBA"; mx.blend_type = "MULTIPLY"; mx.inputs[0].default_value = 1
            mx.inputs[6].default_value = (*[min(1, x * 1.7) for x in col], 1); nt.links.new(a.outputs[0], mx.inputs[7]); nt.links.new(mx.outputs[2], b.inputs["Base Color"]); b.inputs["Metallic"].default_value = me * 0.75; b.inputs["Roughness"].default_value = ro
        ob.data.materials.clear(); ob.data.materials.append(m)
    sc.render.engine = "CYCLES"; pr = bpy.context.preferences.addons["cycles"].preferences; pr.compute_device_type = "OPTIX"; pr.get_devices()
    for d in pr.devices: d.use = d.type == "OPTIX"
    sc.cycles.device = "GPU"; sc.cycles.samples = 48; sc.cycles.use_denoising = True; sc.view_settings.view_transform = "AgX"
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.32, .35, .4, 1); w.node_tree.nodes["Background"].inputs[1].default_value = .8
    for loc, e, sz in (((5, 3, 6), 520, 3), ((6, -5, 1), 220, 4), ((-5, 0, 5), 320, 3)):
        l = bpy.data.lights.new("l", "AREA"); l.energy = e; l.size = sz; o = bpy.data.objects.new("l", l); o.location = c + Vector(loc); o.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler(); sc.collection.objects.link(o)
    cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co; cam.type = "ORTHO"; d = Vector((1, .32, .3)).normalized()
    cam.ortho_scale = max((hi.y - lo.y) * 1.06, (hi.z - lo.z) * 2.1); co.location = c + d * 20; co.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    if view:
        cam.type = "PERSP"; cam.sensor_fit = "VERTICAL"; cam.angle_y = math.radians(52 if aim else 80); cam.clip_start = 0.1; co.location = (0, 0, 0); co.rotation_euler = (TAU / 4, 0, 0)
        for o in list(sc.objects):
            if o.type == "LIGHT": o.location = Vector((2, -1, 4)) if o.data.energy > 400 else Vector((-3, 0, 2)) if o.data.energy > 300 else Vector((0, -2, 1)); o.rotation_euler = (Vector((0.2, 1.2, -0.3)) - o.location).to_track_quat("-Z", "Y").to_euler(); o.data.energy *= 0.22
        sc.render.resolution_x = 1280; sc.render.resolution_y = 720; sc.render.filepath = os.path.join(path, "fp_" + name + ("_aim" if aim else "") + ".png"); bpy.ops.render.render(write_still=True); return
    sc.render.resolution_x = 1100; sc.render.resolution_y = 560; sc.render.filepath = os.path.join(path, name + ".png"); bpy.ops.render.render(write_still=True)


def first_person(name, objs, left, path, place, k):
    """What the player sees: the same framing as ViewModelController."""
    hands = [("HandRight", (0, 0, 0))] + ([(LEFT[name], left)] if left else [])
    groups = [objs]
    for h, at in hands:
        parts.clear(); globals()[h](); o = finish(); groups.append(o)
        for ob in o.values(): ob.data.transform(Matrix.Translation(at))
    allobs = {}
    for i, g in enumerate(groups):
        for m, ob in g.items(): allobs[(m, i)] = ob
    for aim in (False, True):
        at = Vector((0, 0.62, -SIGHT[name] * k)) if aim else Vector(place)
        M = Matrix.Translation(at) @ (Matrix.Identity(4) if aim else Matrix.Rotation(math.radians(2.5), 4, "Z") @ Matrix.Rotation(math.radians(1.0), 4, "X")) @ Matrix.Scale(k, 4)
        render(name, allobs, path, M, aim)


def main():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []; out = rend = fp = keep = None; names = []
    while a:
        x = a.pop(0)
        if x == "--out": out = a.pop(0)
        elif x == "--render": rend = os.path.abspath(a.pop(0))
        elif x == "--keep": keep = os.path.abspath(a.pop(0))  # finished meshes as .blend files, for previews
        elif x == "--fp": fp = os.path.abspath(a.pop(0))
        else: names.append(x)
    for name in names or ["Pistol", "SMG", "Shotgun", "Rifle", "Revolver", "Marksman", "Launcher", "Crystal", "HandRight", "HandLeft", "PalmLeft", "PalmRight", "Flame", "Storm", "Mortar", "Saw", "Grenade", "Blade", "Embers", "Winter", "Storms", "Seekers"]:
        bpy.ops.wm.read_factory_settings(use_empty=True); parts.clear()
        if rend or fp: bpy.ops.preferences.addon_enable(module="cycles")
        muzzle, left = globals()[name](); objs = finish()
        if out: export(name, objs, muzzle, left, out)
        if keep:
            for k, ob in objs.items(): ob.name = ob.data.name = name + "/" + k
            os.makedirs(keep, exist_ok=True); bpy.data.libraries.write(os.path.join(keep, name + ".blend"), {ob.data for ob in objs.values()}, fake_user=True)
        if rend: render(name, objs, rend)
        if fp:
            first_person(name, objs, left, fp, (0.36, 0.78, -0.40) if left else (0.34, 0.8, -0.38), 0.28 if name == "Launcher" else 0.36 if left else 0.46)


if __name__ == "__main__": main()
