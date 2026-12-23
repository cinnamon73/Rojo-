"""
The spitting slime, built in Blender with blender_goblin.py's tools and style.

    blender -b --python tools/blender_slime.py -- [--render DIR] [--out DIR]

Same axes: (x = its right, y = forward, z = up), base on z = 0. The Body is
see-through and hangs on SpitSlimeMoves' bone cage. The mouth is three meshes
(MouthU, MouthD, Maw) that the uploader joins, so each lip can move by itself.
"""
import bpy, bmesh, math, sys, os, traceback
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blender_goblin as g
from blender_goblin import V, R, rgb, hull, box, bar, disc, on, Matrix

DEEP, MINT, LIP, GLOSS = rgb(22, 150, 128), rgb(150, 246, 150), rgb(16, 104, 98), rgb(226, 255, 232)
BONE, BONE_D = rgb(232, 222, 196), rgb(58, 46, 48)
PROFILE = [(0, 1.92), (.14, 2.16), (.44, 2.04), (.95, 1.80), (1.5, 1.68), (2.05, 1.44), (2.5, 1.04), (2.8, .56)]
N = 12
g.J = {k: ("Body", k, p) for k, p in dict(EyeR=(.64, 1.46, 1.78), EyeL=(-.64, 1.46, 1.78), PupilR=(.64, 1.46, 1.78), PupilL=(-.64, 1.46, 1.78),
       BrowR=(.64, 1.42, 2.1), BrowL=(-.64, 1.42, 2.1), Core=(.1, -.35, 1.0), Skull=(-1.02, .62, .62), Boot=(1.05, .35, .66), Loot=(0, -.9, 1.1),
       Sword=(-.42, -.5, 2.45), Arrows=(1.1, -.8, 1.75)).items()}
g.GLOWS = {"Core"}; g.PLAIN = {"Core", "Sword", "Arrows", "Skull", "Boot", "Loot"}; g.EDGE = {"Body": 1.05}; g.CENTRE = 1.7


def radius(z):
    for (z0, r0), (z1, r1) in zip(PROFILE, PROFILE[1:]):
        if z <= z1: return r0 + (r1 - r0) * (z - z0) / (z1 - z0)
    return .4


def lobe(a, z):
    """Fat drips round the skirt."""
    low = max(0, 1 - z / .8); return 1 + low * (.13 * math.cos(a * 4 + .6) + .06 * math.cos(a * 3 - 1))


def out(u, z, push=0.0):
    """A point on the front; u is radians from straight ahead, towards its right."""
    a = math.pi / 2 - u; r = radius(z) * lobe(a, z) * .985 + push; return V((math.cos(a) * r, math.sin(a) * r, z))


def body():
    on("Body"); bm = bmesh.new(); rings = []
    for i, (z, r) in enumerate(PROFILE):
        off = .5 if i % 2 else 0                                                     # staggered, so the facets are triangles that catch light
        rings.append([bm.verts.new((math.cos(a) * r * lobe(a, z), math.sin(a) * r * lobe(a, z) - max(0, z - 1.9) * .12, z)) for a in (math.tau * (k + off) / N for k in range(N))])
    for i, (a, b) in enumerate(zip(rings, rings[1:])):
        for k in range(N):
            j = (k + 1) % N
            if i % 2 == 0: bm.faces.new((a[k], a[j], b[k])); bm.faces.new((a[j], b[j], b[k]))
            else: bm.faces.new((a[k], a[j], b[j])); bm.faces.new((a[k], b[j], b[k]))
    tip = bm.verts.new((.1, -.26, 3.06))
    for k in range(N): bm.faces.new((rings[-1][k], rings[-1][(k + 1) % N], tip))
    bm.faces.new(rings[0][::-1]); bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    lay = bm.faces.layers.int.new("edge")
    for f in bmesh.ops.bevel(bm, geom=[e for e in bm.edges if min(v.co.z for v in e.verts) > .01], offset=.028, segments=1, profile=.5, affect="EDGES", clamp_overlap=True)["faces"]: f[lay] = 1
    g.pieces.append(("Body", DEEP, MINT, bm))
    # wet highlights
    for u, z, w, h, t in ((-.95, 2.12, .5, .2, -24), (-1.18, 1.72, .2, .16, -20), (.98, 2.2, .3, .13, 22), (2.5, 2.1, .5, .18, 0), (-2.5, 1.7, .24, .3, 0)):
        p = out(u, z, .005); n = V((p.x, p.y, 0)).normalized(); m = Matrix.Translation(p) @ n.to_track_quat("Y", "Z").to_matrix().to_4x4() @ R(24, t, 0)
        hull([(x * w / 2, y, zz * h / 2) for x, zz in ((-1, -.4), (-1, .4), (-.6, 1), (.6, 1), (1, .4), (1, -.4), (.6, -1), (-.6, -1)) for y in (-.03, .035)], GLOSS, .01, m)


def mouth():
    n = 8; cols = [-1 + 2 * i / n for i in range(n + 1)]; wide = .62
    top = lambda u: 1.12 + .20 * u * u; low = lambda u: top(u) - .13 * math.sqrt(max(0, 1 - u * u * .96))
    for a, b in zip(cols, cols[1:]):
        on("Maw"); mid = [(u, z) for u in (a, b) for z in (top(u) + .03, low(u) - .03)]
        hull([out(u * wide, z, p) for u, z in mid for p in (-.16, .03)], rgb(48, 16, 34), 0)
        on("MouthU"); hull([out(u * wide, z, p) for u in (a, b) for z, p in ((top(u), -.05), (top(u), .1), (top(u) + .13, .07), (top(u) + .15, -.05))], LIP, .022, top=DEEP)
        on("MouthD"); hull([out(u * wide, z, p) for u in (a, b) for z, p in ((low(u), -.05), (low(u), .11), (low(u) - .13, .08), (low(u) - .16, -.05))], LIP, .022, top=DEEP)

    def tooth(bone, u, z0, z1, w):
        on(bone); c = out(u * wide, z0, .05); t = out(u * wide, z1, .13); s = V((c.y, -c.x, 0)).normalized(); f = V((c.x, c.y, 0)).normalized()
        hull([c + s * i * w + f * k * w * .7 for i in (-1, 1) for k in (-1, 1)] + [t + s * i * .018 for i in (-1, 1)], g.TUSK, .012)
    for s in (-1, 1): tooth("MouthD", s * .66, low(.66) - .03, low(.66) + .5, .1); tooth("MouthD", s * .24, low(.24) - .03, low(.24) + .2, .065); tooth("MouthU", s * .42, top(.42) + .03, top(.42) - .22, .07)
    tooth("MouthU", 0, top(0) + .03, top(0) - .17, .06)


def face():
    for s, k in ((1, "R"), (-1, "L")):
        m = Matrix.Translation(g.J["Eye" + k][2]) @ R(13, 0, -s * 23) @ R(0, -s * 7, 0)
        q = lambda x0, x1, z0, z1, y0, y1, col, b=.015: hull([(s * x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)], col, b, m)
        on("Eye" + k); q(-.4, .42, -.29, .3, -.12, .06, g.DARK, .03); q(-.345, .36, -.235, .25, -.1, .09, g.AMBER, .02)
        on("Pupil" + k); q(-.2, .02, -.225, .24, .05, .112, g.PUPIL); q(-.04, .07, .03, .15, .07, .13, g.WHITE, .008)
        on("Brow" + k); hull([(s * x, y, z) for x, y, z in ((-.5, -.1, .1), (-.5, .24, .08), (-.48, -.1, .3), (-.48, .2, .32), (.52, -.1, .34), (.52, .2, .33), (.46, -.1, .62), (.46, .14, .6))], LIP, .04, m, DEEP)


def junk():
    on("Core"); disc(-.4, .4, .2, .2, (1, 1, 1), 6, 0, (0, 0)); g.pieces.pop()
    c = V(g.J["Core"][2]); hull([c + V((math.cos(math.tau * (i + o) / 7) * r, math.sin(math.tau * (i + o) / 7) * r, z)) * .85 for z, r, o in ((-.42, .14, 0), (-.24, .36, .5), (.04, .44, 0), (.28, .32, .5), (.42, .12, 0)) for i in range(7)], (1, 1, 1), 0)
    on("Skull", Matrix.Translation(g.J["Skull"][2]) @ R(-14, 20, 52))
    g.stack([(.0, .3, .3, -.36, .1), (.24, .42, .36, -.42, .14), (.5, .3, .22, -.3, .12)], BONE, .035); box((0, .2, -.12), (.4, .3, .26), BONE, .03)
    for s in (-1, 1): box((s * .17, .33, .16), (.19, .1, .2), BONE_D, .02, (0, s * 12, 0))
    box((0, .36, -.0), (.08, .06, .1), BONE_D, .01)
    for i in (-1, 0, 1): box((i * .12, .35, -.2), (.03, .04, .14), BONE_D, 0)
    on("Boot", Matrix.Translation(g.J["Boot"][2]) @ R(28, -34, -40))
    box((0, -.12, .16), (.38, .4, .56), g.LEATHER, .05); box((0, .12, -.18), (.38, .82, .3), g.LEATHER, .06, (0, 0, 0), g.TAN); box((0, .12, -.35), (.42, .88, .1), g.SOLE, .02); box((0, -.12, .43), (.46, .48, .13), g.TAN, .03); box((0, .0, .04), (.42, .5, .09), g.STRAP, .02); box((0, .26, .04), (.13, .06, .13), g.BRASS, .015)
    on("Loot", Matrix.Translation(g.J["Loot"][2]))
    for x, y, z, a, b in ((.3, 0, .25, 20, 40), (-.35, .1, -.3, 70, 10), (.05, -.25, -.45, 100, 60)):
        m = Matrix.Translation((x, y, z)) @ R(a, b, 0); hull([(math.cos(math.tau * i / 8) * .2, y2, math.sin(math.tau * i / 8) * .2) for i in range(8) for y2 in (-.04, .04)], g.BRASS, .015, m); box((x, y, z), (.1, .1, .1), rgb(250, 206, 110), .01, (a, b, 0))
    a, b = V((-.55, -.1, .35)), V((-.1, -.35, .62)); bar(a, b, .11, .11, BONE, .02)
    for e in (a, b):
        for d in (-.07, .07): box(e + V((d * .5, d, d)), (.17, .17, .17), BONE, .035)
    for x, y, z, r in ((.75, .6, .6, .13), (.55, .45, .95, .09), (-.75, .75, .85, .11), (-.6, 1.0, -.4, .1), (.95, 1.0, .1, .1), (.15, .3, 1.25, .1)):
        hull([(x + i * r, y + j * r, z + k * r) for i, j, k in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))], MINT, .02)
    on("Sword", Matrix.Translation(g.J["Sword"][2]) @ R(20, -24, 18))                                                                                   # still stuck in the top
    hull([(x, y, z) for x, y, z in ((-.13, 0, .3), (.13, 0, .3), (0, .05, .3), (0, -.05, .3), (-.12, 0, -.95), (.12, 0, -.95), (0, .045, -.95), (0, -.045, -.95), (0, 0, -1.25))], g.PALE, .008)
    box((0, 0, .34), (.72, .16, .14), g.BRASS, .03); box((0, 0, .36), (.2, .22, .2), g.RED, .03); box((0, 0, .6), (.13, .13, .42), g.STRAP, .02)
    for z in (.5, .62, .74): box((0, 0, z), (.16, .16, .045), g.TAN, .01)
    box((0, 0, .88), (.24, .2, .2), g.BRASS, .04)
    on("Arrows")
    for p, d, l in (((1.02, -.78, 1.72), (.8, -.62, .42), 1.0), ((.72, -1.2, 1.35), (.36, -.95, .2), .85)):
        p, d = V(p), V(d).normalized(); e = p + d * l; bar(p - d * .5, e, .07, .07, g.TAN, .012, (0, 0, 1)); hull([p - d * .5 + V((x, 0, z)) for x, z in ((.08, 0), (-.08, 0), (0, .08), (0, -.08))] + [p - d * .78], g.PALE, .008)
        side = d.cross(V((0, 0, 1))).normalized(); up = side.cross(d)
        for w in (side, up): hull([e - d * q + w * k + n for q, k in ((.36, .05), (.28, .17), (0, .17), (.04, -.17), (.32, -.17), (.36, -.05)) for n in (d.cross(w) * .012, d.cross(w) * -.012)], g.RED, 0)


def main():
    a = sys.argv[sys.argv.index("--") + 1:]; bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.preferences.addon_enable(module="cycles")
    opt = dict(zip(a[::2], a[1::2])); data = {}
    try:
        # Shaded in groups, or everything inside would come out black.
        for group in ((body,), (mouth, face), (junk,)):
            g.pieces.clear()
            for f in group: f()
            data.update(g.finish())
        msg = "tris %d %s" % (sum(map(len, data.values())), {k: len(v) for k, v in data.items()})
        if "--out" in opt: g.export(data, opt["--out"])
        if "--render" in opt:
            g.render(data, opt["--render"], lambda: glass("Body"))
    except Exception: msg = traceback.format_exc()
    if "--log" in opt: open(opt["--log"], "w").write(msg)
    print(msg)


def glass(name):
    m = bpy.data.materials[name]; b = m.node_tree.nodes["Principled BSDF"]; b.inputs["Alpha"].default_value = .55
    b = bpy.data.materials["Core"].node_tree.nodes["Principled BSDF"]; b.inputs["Emission Color"].default_value = (.45, 1, .3, 1); b.inputs["Emission Strength"].default_value = 1.2


if __name__ == "__main__": main()
