"""
The war wolf, built in Blender with blender_goblin.py's tools and style.

    blender -b --python tools/blender_wolf.py -- [--render DIR] [--out DIR]

Same axes: (x = its right, y = forward, z = up), paws on z = 0. EyeGlow is
painted by the game.
"""
import bpy, math, sys, os, traceback
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blender_goblin as g
from blender_goblin import V, R, rgb, hull, box, bar, frame, on, Matrix

FUR, FUR_L, FUR_D = rgb(76, 84, 112), rgb(116, 128, 160), rgb(44, 48, 70)
MANE, MANE_L, PALE, PALE_L = rgb(38, 40, 62), rgb(66, 72, 108), rgb(158, 164, 184), rgb(204, 208, 220)
NOSE, GUM, TONGUE, TOOTH, CLAW, INNER, SCAR = rgb(26, 24, 34), rgb(96, 34, 48), rgb(206, 84, 98), rgb(240, 234, 216), rgb(222, 212, 190), rgb(122, 74, 96), rgb(188, 132, 140)
g.J = {
    "Hips": ("Root", "Hips", (0, -1.0, 2.8)), "Chest": ("Hips", "Chest", (0, -.2, 2.85)), "Neck": ("Chest", "Neck", (0, .95, 3.2)), "Head": ("Neck", "Head", (0, 1.7, 3.8)),
    "Jaw": ("Head", "Jaw", (0, 2.2, 3.52)), "EarR": ("Head", "EarRight", (.5, 1.85, 4.6)), "EarL": ("Head", "EarLeft", (-.5, 1.85, 4.6)), "EyeGlow": ("Head", "EyeGlow", (0, 2.7, 4.2)),
    "Hackles": ("Chest", "Hackles", (0, .2, 3.75)), "Tag": ("Neck", "Tag", (0, 1.62, 2.72)),
    "Tail1": ("Hips", "Tail1", (0, -2.1, 3.15)), "Tail2": ("Tail1", "Tail2", (0, -2.85, 2.95)), "Tail3": ("Tail2", "Tail3", (0, -3.65, 2.8)),
}
for s, k in ((1, "R"), (-1, "L")):
    n = "Right" if s > 0 else "Left"
    g.J.update({"Shoulder" + k: ("Chest", n + "Arm", (s * .72, .95, 2.65)), "Elbow" + k: (n + "Arm", n + "Forearm", (s * .82, .4, 1.62)), "Wrist" + k: (n + "Forearm", n + "Paw", (s * .84, .95, .5)),
                "Hip" + k: ("Hips", n + "Thigh", (s * .62, -1.35, 2.6)), "Knee" + k: (n + "Thigh", n + "Shin", (s * .78, -.75, 1.68)), "Hock" + k: (n + "Shin", n + "Foot", (s * .78, -1.78, 1.02))})
g.GLOWS = {"EyeGlow"}; g.PLAIN = {"EyeGlow", "Tag"}; g.CENTRE = 2.55; g.LENS = 47
at = lambda k: V(g.J[k][2])
BIG = Matrix.Translation(at("Head")) @ Matrix.Scale(1.16, 4) @ Matrix.Translation(-at("Head"))                                                                                          # the whole head, a size up
for k in ("Jaw", "EarR", "EarL", "EyeGlow"): g.J[k] = (*g.J[k][:2], tuple(BIG @ at(k)))


def ring(y, hw, lo, hi, c):
    """Eight points round the body at one y."""
    return [(s * (hw - c), y, z) for s in (-1, 1) for z in (lo, hi)] + [(s * hw, y, z) for s in (-1, 1) for z in (lo + c, hi - c)]


def loft(rings, col, bev=.05, top=None, m=None): hull([p for r in rings for p in ring(*r)], col, bev, m, top)


def tuft(p, d, L, w, col, t=.16, top=None, up=(0, 0, 1)):
    """One thick, pointed lock of fur."""
    p, d = V(p), V(d).normalized(); u = V(up); u = (u - d * u.dot(d)).normalized(); s = d.cross(u)
    hull([p + s * a * w / 2 + u * b * t / 2 - d * .1 for a in (-1, 1) for b in (-1, 1)] + [p + s * a * w * .46 + u * b * t * .45 + d * L * .45 for a in (-1, 1) for b in (-1, 1)] + [p + d * L - u * .02], col, .018, None, top)


def body():
    on("Hips")
    loft([(.05, .74, 2.12, 3.58, .26), (-1.2, .8, 2.2, 3.56, .28), (-2.0, .64, 2.45, 3.46, .24), (-2.32, .34, 2.75, 3.28, .14)], FUR, .06, FUR_L)
    loft([(.0, .5, 1.98, 2.4, .14), (-1.3, .5, 2.08, 2.5, .14)], PALE, .04)
    for y, L in ((-.35, .5), (-.95, .46), (-1.5, .4)): tuft((0, y, 3.52), (0, -1, .28), L + .2, .5, MANE, .22, MANE_L)
    for s in (-1, 1):
        for y, z in ((-.3, 2.3), (-.85, 2.36)): tuft((s * .5, y, z), (s * .12, -1, -.45), .5, .3, PALE, .14, None, (s, 0, 0))
    on("Chest")
    loft([(1.42, .6, 2.15, 3.5, .24), (.85, 1.0, 1.85, 3.84, .36), (0, .96, 1.86, 3.84, .34), (-.45, .8, 2.06, 3.64, .28)], FUR, .06, FUR_L)
    hull([(s * x, y, z) for s in (-1, 1) for x, y, z in ((.5, 1.42, 3.0), (.58, 1.2, 2.2), (.36, 1.1, 1.74), (.44, .2, 1.76), (.2, 1.62, 2.6))], PALE, .05, None, PALE_L)          # breast
    for x, z, L in ((0, 2.5, .62), (-.3, 2.72, .5), (.3, 2.72, .5), (-.2, 2.16, .5), (.2, 2.16, .5)): tuft((x, 1.42, z), (x * .3, .42, -1), L, .36, PALE_L, .16, None, (0, 1, 0))
    for i, z in enumerate((3.05, 2.84, 2.63)): bar((.97, .28 - i * .04, z + .1), (1.0, -.2 - i * .04, z - .1), .035, .07, SCAR, .008, (1, 0, 0), .02)                                        # old claw marks
    on("Hackles")
    for y, z, L, w in ((.55, 3.72, .78, .62), (.1, 3.76, .8, .66), (-.3, 3.68, .7, .58)):
        tuft((0, y, z), (0, -1, .52), L, w, MANE, .28, MANE_L)
        for s in (-1, 1): tuft((s * .36, y - .06, z - .06), (s * .3, -1, .3), L * .82, w * .7, MANE, .22, MANE_L, (s * .5, 0, 1))


def neck():
    on("Neck")
    loft([(.62, .74, 2.6, 3.86, .28), (1.2, .74, 2.8, 4.2, .28), (1.85, .62, 3.2, 4.5, .24)], MANE, .05, MANE_L)
    for y, z, r, L, n, off in ((1.62, 3.72, .72, .74, 9, 0), (1.16, 3.42, .78, .82, 9, .5)):                                                                                             # two rows of ruff
        for i in range(n):
            a = math.radians(-62 + (i + off) * 304 / n); x, u = math.cos(a), math.sin(a); low = u < -.55
            tuft((x * r, y - u * .22, z + u * r * .92), (x * .52, -.92, u * .5 - (.35 if low else 0)), L, .52, PALE if low else MANE, .2, PALE_L if low else MANE_L, (x, 0, u))
    # spiked collar, sat in the ruff
    m = Matrix.Translation((0, 1.72, 3.55)) @ R(-38, 0, 0); n = 12
    for i in range(n):
        a0, a1 = math.tau * i / n, math.tau * (i + 1) / n
        hull([(math.cos(a) * r, y, math.sin(a) * r * 1.02) for a in (a0, a1) for r in (.86, .99) for y in (-.15, .15)], g.LEATHER, .015, m, g.TAN)
        c = (a0 + a1) / 2; o = V((math.cos(c), 0, math.sin(c))); q = V((-math.sin(c), 0, math.cos(c)))
        hull([o * .96 + q * a * .1 + V((0, b * .1, 0)) for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1))] + [o * 1.34], g.STEEL if i % 2 else g.PALE, .008, m)
    on("Tag"); p = at("Tag")
    frame(p + V((0, .02, -.1)), .2, .24, .055, .07, g.BRASS); frame(p + V((0, .03, -.29)), .2, .24, .055, .07, g.STEEL, (0, 0, 80)); hull([p + V((x, y, z)) for y in (0, .07) for x, z in ((-.17, -.4), (.17, -.4), (.2, -.56), (0, -.78), (-.2, -.56))], g.BRASS, .015)


def head():
    on("Head", BIG)
    loft([(1.35, .66, 3.55, 4.56, .24), (1.95, .88, 3.5, 4.78, .3), (2.5, .8, 3.52, 4.62, .28), (2.72, .6, 3.6, 4.4, .2)], FUR, .05, FUR_L)
    loft([(2.5, .5, 3.52, 4.2, .16), (3.3, .4, 3.5, 3.98, .13), (3.74, .32, 3.54, 3.92, .1)], PALE, .04, PALE_L)                                                                          # muzzle
    hull([(s * x, y, z) for s in (-1, 1) for x, y, z in ((.2, 2.5, 4.42), (.26, 2.62, 4.16), (.17, 3.3, 4.03), (.13, 3.62, 3.96), (.1, 2.7, 4.36), (.12, 3.3, 3.8))], FUR, .03, None, FUR_L)              # bridge
    hull([(s * x, y, z) for s in (-1, 1) for x, y, z in ((.19, 3.66, 3.98), (.16, 3.88, 3.94), (.1, 3.88, 3.74), (.12, 3.66, 3.72), (.15, 3.7, 4.03))], NOSE, .025)
    for s in (-1, 1):
        m = Matrix.Translation((s * .51, 2.66, 4.2)) @ R(6, s * -16, s * -22)                                                                                                          # socket, slanted
        hull([(s * x, y, z) for x, z in ((-.28, -.12), (-.1, -.2), (.22, -.14), (.34, .1), (.1, .2), (-.24, .04)) for y in (-.14, .05)], NOSE, .015, m)
        hull([(s * x, y, z) for x, y, z in ((.1, 2.6, 4.28), (.1, 2.9, 4.27), (.12, 2.5, 4.5), (.12, 2.8, 4.47), (.86, 2.3, 4.42), (.82, 2.66, 4.42), (.84, 2.2, 4.62), (.78, 2.52, 4.62))], MANE, .035, None, MANE_L)   # brow
        for y, z, L, d in ((2.35, 3.98, .62, .05), (2.2, 3.72, .66, -.25), (2.02, 3.5, .56, -.5)): tuft((s * .74, y, z), (s * .62, -.8, d), L, .36, PALE, .16, PALE_L, (s, .4, 0))                    # cheeks
        for y, x, L in ((3.58, .24, .3), (3.3, .32, .16), (3.06, .37, .17), (2.82, .41, .15)): hull([(s * x + a * .06, y + b * .075, 3.56) for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1))] + [(s * x, y, 3.54 - L)], TOOTH, .008)
        hull([(s * x, y, z) for x, y, z in ((.3, 3.35, 3.52), (.45, 2.6, 3.52), (.34, 3.35, 3.6), (.5, 2.6, 3.62), (.2, 2.6, 3.5), (.2, 3.35, 3.5))], GUM, .012)
    for x in (-.12, 0, .12): box((x, 3.7, 3.51), (.09, .07, .11), TOOTH, .012)
    bar((-.5, 2.6, 4.62), (-.55, 2.78, 4.4), .06, .06, SCAR, .01, (0, 1, .3), .07); bar((-.62, 2.7, 4.03), (-.68, 2.66, 3.74), .07, .07, SCAR, .01, (0, 1, 0), .03)
    for x, y, z, L in ((0, 2.42, 4.66, .66), (-.24, 2.2, 4.7, .6), (.24, 2.2, 4.7, .6), (0, 1.95, 4.76, .7)): tuft((x, y, z), (x * .5, -1, .55), L, .36, MANE, .2, MANE_L)                       # forelock
                                                                                                     # scar through the eye
    on("EyeGlow", BIG)
    for s in (-1, 1):
        m = Matrix.Translation((s * .51, 2.69, 4.2)) @ R(6, s * -16, s * -22)
        hull([(s * x, y, z) for x, z in ((-.2, -.08), (-.04, -.13), (.18, -.07), (.25, .08), (.06, .11), (-.16, .01)) for y in (-.05, .06)], (1, 1, 1), 0, m)
    on("Jaw", BIG)
    loft([(2.2, .46, 3.16, 3.5, .1), (3.1, .33, 3.2, 3.4, .07), (3.5, .24, 3.24, 3.4, .06)], PALE, .035); loft([(2.3, .36, 3.4, 3.51, .03), (3.36, .2, 3.36, 3.43, .02)], GUM, .01)
    hull([(s * x, y, z) for s in (-1, 1) for x, y, z in ((.18, 2.4, 3.44), (.18, 2.4, 3.55), (.17, 3.1, 3.42), (.17, 3.1, 3.5), (.1, 3.38, 3.42), (.1, 3.38, 3.47))], TONGUE, .02)
    for s in (-1, 1):
        for y, x, L in ((3.4, .18, .28), (3.12, .27, .14), (2.86, .32, .14)): hull([(s * x + a * .05, y + b * .065, 3.38) for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1))] + [(s * x, y, 3.4 + L)], TOOTH, .008)
        tuft((s * .3, 2.35, 3.22), (s * .3, -.8, -.6), .46, .3, PALE, .14, PALE_L)
    for s, n in ((1, "EarRight"), (-1, "EarLeft")):
        on(n, BIG); f = lambda x, y, z: (s * x, y, z)
        hull([f(.2, 2.02, 4.62), f(.82, 1.95, 4.5), f(.24, 1.66, 4.62), f(.8, 1.62, 4.5), f(.3, 1.98, 5.05), f(.86, 1.86, 5.0), f(.34, 1.72, 5.04), f(.82, 1.7, 5.0), f(.74, 1.7, 5.66)], FUR, .03, None, MANE)
        hull([f(.32, 1.95, 4.7), f(.72, 1.92, 4.64), f(.32, 2.06, 4.7), f(.72, 2.01, 4.64), f(.4, 1.96, 5.04), f(.74, 1.9, 5.02), f(.68, 1.8, 5.44)], INNER, .012)


def paw(c, s, yaw, back):
    """A big four-toed paw on the ground, its middle at c."""
    m = Matrix.Translation(c) @ R(0, 0, yaw)
    hull([(x * a, y, z) for a in (-1, 1) for x, y, z in ((.34, -.36, 0), (.42, .2, 0), (.3, -.34, .36), (.38, .16, .42), (.42, -.1, .1))], FUR_D, .05, m, FUR)
    for i in range(4):
        x = (i - 1.5) * .215; y = .3 + (.07 if i in (1, 2) else 0)
        box(m @ V((x, y, .17)), (.22, .42, .34), FUR_D, .055, (0, 0, yaw - (i - 1.5) * 5), FUR_L)
        hull([(x + a, y + .17, z) for a in (-.05, .05) for z in (.08, .2)] + [(x, y + .42, .015)], CLAW, .008, m)


def legs():
    for s, k, n in ((1, "R", "Right"), (-1, "L", "Left")):
        sh, el, wr = at("Shoulder" + k), at("Elbow" + k), at("Wrist" + k)
        on(n + "Arm")
        hull([(s * x, y, z) for x, y, z in ((.5, 1.35, 3.0), (.5, .4, 3.1), (1.02, 1.22, 2.95), (1.04, .45, 3.0), (.56, 1.42, 2.4), (1.08, 1.3, 2.35), (1.06, .2, 2.2), (.6, .12, 2.1), (.62, .16, 1.5), (1.02, .18, 1.5), (.62, .7, 1.52), (1.02, .7, 1.52))], FUR, .06, None, FUR_L)
        tuft((s * .84, .2, 1.8), (s * .1, -.8, -.55), .56, .38, FUR_D, .2, None, (s, 0, 0))
        on(n + "Forearm"); d = (wr - el).normalized()
        bar(el - d * .12, wr + d * .06, .5, .6, FUR, .055, (0, 1, 0), .4, .4); bar(el + d * .5, wr + d * .04, .47, .47, FUR_D, .04, (0, 1, 0), .45, .45)
        for t, w in ((.62, .56), (.86, .53)): bar(el + d * t, el + d * (t + .16), w, w, g.LEATHER, .025, (0, 1, 0))                                                                                     # wraps
        tuft(el + d * .4 + V((0, -.22, 0)), (0, -.75, -.8), .4, .3, FUR_D, .16, None, (0, -1, 0))
        on(n + "Paw"); hull([(wr.x + a * .2, wr.y + b * .2, z) for a in (-1, 1) for b in (-1, 1) for z in (.3, .62)], FUR_D, .04); paw(V((wr.x, wr.y + .12, 0)), s, -s * 5, False)
        hp, kn, hk = at("Hip" + k), at("Knee" + k), at("Hock" + k)
        on(n + "Thigh")
        hull([(s * x, y, z) for x, y, z in ((.4, -.8, 3.0), (.4, -1.95, 2.95), (.88, -.9, 2.95), (.88, -1.85, 2.85), (.46, -.52, 2.3), (1.04, -.58, 2.25), (1.04, -1.75, 2.15), (.46, -1.85, 2.1), (.54, -.46, 1.56), (1.0, -.48, 1.56), (.56, -1.05, 1.42), (.98, -1.05, 1.42))], FUR, .06, None, FUR_L)
        tuft((s * .78, -1.6, 2.0), (s * .1, -.8, -.6), .55, .42, FUR_D, .2, None, (s, 0, 0))
        on(n + "Shin"); d = (hk - kn).normalized(); bar(kn - d * .08, hk + d * .06, .44, .56, FUR, .05, (0, 0, 1), .32, .32); tuft(hk - d * .25 + V((0, -.02, .12)), (0, -1, .25), .4, .28, FUR_D, .14)
        on(n + "Foot"); bar(hk + V((0, 0, .1)), (hk.x, -1.52, .22), .34, .36, FUR_D, .045, (0, 1, 0), .4, .4); paw(V((hk.x, -1.38, 0)), s, -s * 6, True)


def tail():
    a, b, c = at("Tail1"), at("Tail2"), at("Tail3"); e = V((0, -4.75, 2.98))
    on("Tail1"); bar(a + V((0, .25, .02)), b + V((0, -.12, 0)), .44, .44, FUR, .05, (0, 0, 1), .62, .6)
    for s in (-1, 1): tuft(a.lerp(b, .5) + V((s * .22, 0, 0)), (s * .4, -1, -.1), .6, .4, FUR, .2, FUR_L)
    tuft(a.lerp(b, .55) + V((0, 0, .2)), (0, -1, .15), .66, .44, MANE, .2, MANE_L); tuft(a.lerp(b, .7) + V((0, 0, -.22)), (0, -1, -.4), .6, .4, FUR_D)
    on("Tail2"); bar(b + V((0, .14, 0)), c + V((0, -.16, 0)), .66, .64, FUR, .06, (0, 0, 1), .82, .76)
    for s in (-1, 1): tuft(b.lerp(c, .6) + V((s * .32, 0, 0)), (s * .42, -1, 0), .74, .46, FUR, .24, FUR_L)
    tuft(b.lerp(c, .6) + V((0, 0, .3)), (0, -1, .3), .76, .52, MANE, .22, MANE_L); tuft(b.lerp(c, .7) + V((0, 0, -.3)), (0, -1, -.34), .7, .46, FUR_D)
    on("Tail3")
    hull([c + V((x, y, z)) for x in (-.36, .36) for y, z in ((.16, -.3), (.16, .3), (-.62, -.3), (-.62, .4))], MANE, .05, None, MANE_L); hull([c + V((x, y, z)) for x in (-.35, .35) for y, z in ((-.5, -.26), (-.5, .37), (-.8, -.16), (-.8, .34))] + [e + V((0, -.2, .1))], PALE, .05, None, PALE_L)
    for s in (-1, 1): tuft(c + V((s * .3, -.25, 0)), (s * .24, -1, .1), .95, .4, FUR, .24, FUR_L)
    tuft(c + V((0, -.45, .24)), (0, -1, .35), .9, .4, PALE, .24, PALE_L); tuft(c + V((0, -.2, -.22)), (0, -1, -.06), .8, .4, FUR_D, .2)


def tint():
    b = bpy.data.materials["EyeGlow"].node_tree.nodes["Principled BSDF"]; b.inputs["Emission Color"].default_value = (1, .03, .02, 1); b.inputs["Emission Strength"].default_value = 5


def main():
    a = sys.argv[sys.argv.index("--") + 1:]; bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.preferences.addon_enable(module="cycles"); opt = dict(zip(a[::2], a[1::2]))
    try:
        for f in (body, neck, head, legs, tail): f()
        data = g.finish(); msg = "tris %d %s" % (sum(map(len, data.values())), {k: len(v) for k, v in data.items()})
        if "--out" in opt: g.export(data, opt["--out"])
        if "--render" in opt: g.render(data, opt["--render"], tint)
    except Exception: msg = traceback.format_exc()
    if "--log" in opt: open(opt["--log"], "w").write(msg)
    print(msg)


if __name__ == "__main__": main()
