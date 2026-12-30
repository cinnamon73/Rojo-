"""
The gun goblin, built in Blender.

    blender -b --python tools/blender_goblin.py -- [--render DIR] [--out DIR]

Authored in studs as (x = his right, y = forward, z = up), feet on z = 0, which
becomes Roblox's (x, z, -y). Every piece is a chamfered convex block given to one
bone. Colour and shading are baked into vertex colours, so he needs no texture.
--out writes one Luau module per bone for the uploader, plus Rig.luau (joints).
"""
import bpy, bmesh, math, sys, os, struct, base64, random, traceback
from mathutils import Vector, Matrix, Euler
from mathutils.bvhtree import BVHTree

V = Vector
rgb = lambda r, g, b: (r / 255, g / 255, b / 255)
SKIN, SKIN_L, SKIN_D = rgb(104, 158, 62), rgb(142, 188, 84), rgb(66, 112, 46)
BROW, HAIR = rgb(50, 98, 46), rgb(34, 50, 40)
AMBER, PUPIL, WHITE, TUSK, DARK = rgb(255, 190, 44), rgb(30, 26, 30), rgb(255, 250, 238), rgb(232, 228, 218), rgb(32, 26, 32)
LEATHER, LEATHER_D, STRAP, BRASS = rgb(134, 74, 46), rgb(82, 50, 42), rgb(70, 42, 38), rgb(212, 158, 82)
RED, RED_D, NAVY, NAVY_L = rgb(184, 48, 32), rgb(150, 36, 28), rgb(38, 41, 60), rgb(50, 54, 78)
TAN, SOLE = rgb(150, 98, 54), rgb(70, 42, 34)
STEEL, STEEL_D, ORANGE, COPPER, BOLT, PALE = rgb(92, 90, 112), rgb(50, 51, 68), rgb(214, 108, 38), rgb(140, 72, 50), rgb(128, 146, 176), rgb(176, 180, 190)
GLOW = rgb(255, 255, 255)

J = {  # joint: (parent bone, bone, position)
    "Pelvis": ("Root", "LowerTorso", (0, 0, 2.0)), "Waist": ("LowerTorso", "UpperTorso", (0, 0, 2.25)),
    "Head": ("UpperTorso", "Head", (0, 0, 3.36)),
    "EarR": ("Head", "EarRight", (1.16, -0.1, 4.36)), "EarL": ("Head", "EarLeft", (-1.16, -0.1, 4.36)),
    "Cloth": ("LowerTorso", "Loincloth", (0, 0.78, 2.02)),
    "ShoulderR": ("UpperTorso", "RightUpperArm", (1.04, 0, 3.02)), "ElbowR": ("RightUpperArm", "RightLowerArm", (1.5, -0.26, 2.42)),
    "WristR": ("RightLowerArm", "RightHand", (1.56, 0.26, 2.12)), "Grip": ("RightHand", "Gun", (1.56, 0.52, 2.06)),
    "ShoulderL": ("UpperTorso", "LeftUpperArm", (-1.04, 0, 3.02)), "ElbowL": ("LeftUpperArm", "LeftLowerArm", (-1.5, -0.1, 2.42)),
    "WristL": ("LeftLowerArm", "LeftHand", (-1.64, 0.1, 1.86)),
    "HipR": ("LowerTorso", "RightUpperLeg", (0.52, 0, 1.78)), "KneeR": ("RightUpperLeg", "RightLowerLeg", (0.64, 0.08, 1.14)),
    "AnkleR": ("RightLowerLeg", "RightFoot", (0.72, -0.06, 0.52)),
    "HipL": ("LowerTorso", "LeftUpperLeg", (-0.52, 0, 1.78)), "KneeL": ("LeftUpperLeg", "LeftLowerLeg", (-0.64, 0.08, 1.14)),
    "AnkleL": ("LeftLowerLeg", "LeftFoot", (-0.72, -0.06, 0.52)),
}
GLOWS = {"GunGlow"}; PLAIN = {"GunGlow", "Gun"}  # painted by the game; not split up
BRIGHT = {AMBER, WHITE, TUSK}  # colours that shadows barely darken
EDGE = {}; LENS = 62; CENTRE = 2.75; FAR = 1; SHAPE = (700, 740)  # how bright a bone's bevels are (1.14 if not listed); where the camera looks, and from how far
pieces = []; bone = ""; place = Matrix.Identity(4)


def on(name, at=None):
    global bone, place; bone = name; place = at or Matrix.Identity(4)


def R(x=0, y=0, z=0): return Euler([math.radians(a) for a in (x, y, z)], "XYZ").to_matrix().to_4x4()


def hull(pts, col, bev=0.035, m=None, top=None):
    """Convex block round some points. top = colour blended in towards its upper side."""
    bm = bmesh.new()
    for p in pts: bm.verts.new(p)
    r = bmesh.ops.convex_hull(bm, input=bm.verts)
    bmesh.ops.delete(bm, geom=list({g for g in r["geom_interior"] + r["geom_unused"] if isinstance(g, bmesh.types.BMVert)}), context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(2), verts=bm.verts, edges=bm.edges)
    lay = bm.faces.layers.int.new("edge")
    if bev:
        old = set(bm.faces)
        res = bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bev, segments=1, profile=0.5, affect="EDGES", clamp_overlap=True)
        for f in res["faces"]: f[lay] = 1
    bm.transform(place @ (m or Matrix.Identity(4)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    pieces.append((bone, col, top, bm))


def box(c, s, col, bev=0.035, rot=(0, 0, 0), top=None, taper=(1, 1)):
    x, y, z = [a / 2 for a in s]; tx, ty = taper
    pts = [(sx * x * (tx if sz > 0 else 1), sy * y * (ty if sz > 0 else 1), sz * z) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
    hull(pts, col, bev, Matrix.Translation(c) @ R(*rot), top)


def ring8(z, hx, yf, yb, c): return [(sx * (hx - c), y, z) for sx in (-1, 1) for y in (yf, yb)] + [(sx * hx, y, z) for sx in (-1, 1) for y in (yf - c, yb + c)]


def stack(rings, col, bev=0.04, m=None, top=None): hull([p for r in rings for p in ring8(*r)], col, bev, m, top)


def bar(a, b, w, t, col, bev=0.03, up=(0, 1, 0), w2=None, t2=None):
    """Beam from a to b, w wide and t thick; `up` is the thickness direction."""
    a, b = V(a), V(b); d = (b - a).normalized(); u = V(up); u = (u - d * u.dot(d)).normalized(); s = d.cross(u); w2 = w2 or w; t2 = t2 or t
    hull([a + s * i * w / 2 + u * k * t / 2 for i in (-1, 1) for k in (-1, 1)] + [b + s * i * w2 / 2 + u * k * t2 / 2 for i in (-1, 1) for k in (-1, 1)], col, bev)


def disc(y0, y1, r0, r1, col, n=8, bev=0.02, c=(0, 0), off=0.5):
    hull([(c[0] + math.cos(math.tau * (i + off) / n) * r, y, c[1] + math.sin(math.tau * (i + off) / n) * r) for y, r in ((y0, r0), (y1, r1)) for i in range(n)], col, bev)


def poly(tris, col):
    """Loose flat faces, for things that are not convex."""
    bm = bmesh.new(); bm.faces.layers.int.new("edge")
    for t in tris: bm.faces.new([bm.verts.new(p) for p in t])
    bm.normal_update(); bm.transform(place); pieces.append((bone, col, None, bm))


def frame(c, w, h, b, t, col, rot=(0, 0, 0)):
    """Square buckle."""
    m = Matrix.Translation(c) @ R(*rot)
    for s in (-1, 1):
        hull([(s * (w / 2 - b / 2) + i * b / 2, j * t / 2, k * h / 2) for i in (-1, 1) for j in (-1, 1) for k in (-1, 1)], col, 0.018, m)
        hull([(i * (w / 2 - b * .6), j * t / 2.3, s * (h / 2 - b / 2) + k * b / 2) for i in (-1, 1) for j in (-1, 1) for k in (-1, 1)], col, 0.018, m)


def head():
    on("Head")
    stack([(5.24, .82, .5, -.62, .26), (4.82, 1.22, .92, -.95, .4), (4.15, 1.26, 1.0, -.9, .42), (3.62, 1.04, .9, -.7, .36), (3.34, .72, .6, -.5, .22)], SKIN, .045, top=SKIN_L)
    hull([(sx * x, y, z) for sx in (-1, 1) for x, y, z in ((.8, .7, 3.4), (.66, 1.16, 3.4), (.84, .7, 3.7), (.74, 1.24, 3.7))], SKIN, .045)              # jaw
    hull([(sx * x, y, z) for sx in (-1, 1) for x, y, z in ((.8, .7, 3.8), (.7, 1.2, 3.8), (.8, .7, 4.1), (.52, 1.1, 4.12))], SKIN, .045, top=SKIN_L)   # lip
    box((0, .93, 3.75), (1.42, .5, .2), DARK, .01)
    for s in (-1, 1):
        hull([(s * .6 + a, 1.2 + b, 3.62) for a in (-.12, .12) for b in (-.09, .08)] + [(s * .66 + a, 1.24 + b, 4.1) for a in (-.022, .022) for b in (-.02, .02)], TUSK, .02)
        # eyes: black socket, amber, pupil, glint
        eye = Matrix.Translation((s * .57, 1.0, 4.4)) @ R(4, s * -13, s * -7)
        q = lambda x0, x1, z0, z1, y0, y1, col, b=.012: hull([(s * x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)], col, b, eye)
        q(-.34, .40, -.22, .24, -.12, .02, DARK); q(-.3, .33, -.18, .2, -.1, .045, AMBER)
        q(-.17, .0, -.18, .2, -.05, .06, PUPIL); 
        hull([(x - .055 * 0, y, z) for x in (-.03, .055) for y in (0, .075) for z in (-.02, .08)], WHITE, .008, eye)
        # brow, low in the middle
        hull([(s * x, y, z) for x, y, z in ((.12, .92, 4.4), (.12, 1.27, 4.43), (.14, .9, 4.58), (.14, 1.24, 4.62), (1.1, .84, 4.73), (1.04, 1.1, 4.76), (1.09, .8, 4.95), (1.02, 1.05, 4.97))], BROW, .035)
        box((s * .15, 1.41, 4.035), (.12, .1, .07), DARK, .01, (0, s * 12, 0))
    hull([(x * k, y, z) for k in (-1, 1) for x, y, z in ((.13, .95, 4.6), (.11, 1.2, 4.6), (.33, .95, 4.1), (.32, 1.33, 4.12), (.17, 1.5, 4.16), (.2, 1.4, 4.0), (.3, 1.0, 4.0), (.16, 1.4, 4.34))], SKIN, .035, top=SKIN_L)
    for x, y, h, r, lx, ly in ((-.5, .12, .3, .24, -.2, -.1), (-.2, .2, .46, .3, -.12, -.16), (.16, .06, .74, .34, .02, -.3), (-.08, -.3, .56, .34, -.1, -.34), (.5, 0, .44, .26, .16, -.26), (.12, -.62, .4, .28, 0, -.3)):
        hull([(x + a * r, y + b * r * 1.25, 5.14) for a, b in ((-1, 0), (0, 1), (1, 0), (0, -1))] + [(x + lx, y + ly, 5.24 + h), (x + lx * .4 - r * .5, y, 5.24 + h * .35)], HAIR, .012)
    for s, name in ((1, "EarRight"), (-1, "EarLeft")):
        on(name)
        a, t, l, b = V((s * 1.02, 0, 4.78)), V((s * 2.42, -.34, 5.1)), V((s * 1.86, -.2, 4.36)), V((s * 1.02, 0, 3.94))
        hull([p + V((0, y, 0)) for p, ys in ((a, (.06, -.3)), (b, (.1, -.26)), (l, (.02, -.14)), (t, (0, -.03))) for y in ys], SKIN, .025, top=SKIN_L)
        c = (a + t + l + b) / 4; f = V((0, .115, 0)); k = lambda p, u: p.lerp(c, u)
        hull([k(p, u) + V((0, y, 0)) for p, u, y0, y1 in ((a, .32, 0, .11), (t, .26, -.05, .03), (l, .2, -.08, .055), (b, .34, 0, .13)) for y in (y0, y1)], SKIN_D, .012)
    on("EarLeft")
    m = Matrix.Translation((-1.42, .12, 3.9)) @ R(0, 0, 14); n = 8
    for i in range(n):
        a0, a1 = math.tau * (i + .5) / n, math.tau * (i + 1.5) / n
        hull([(math.cos(a) * r, y, math.sin(a) * r) for a in (a0, a1) for r in (.15, .24) for y in (-.05, .05)], BRASS, .01, m)


def body():
    on("UpperTorso")
    stack([(2.16, .92, .64, -.6, .24), (2.62, 1.03, .74, -.68, .26), (3.04, 1.02, .62, -.64, .26), (3.34, .62, .42, -.46, .16)], SKIN, .045, top=SKIN_L)
    for s in (-1, 1): hull([(s * x, y, z) for x, y, z in ((.05, .6, 3.1), (.78, .5, 3.1), (.04, .82, 2.76), (.74, .74, 2.76), (.06, .72, 2.62), (.66, .7, 2.62))], SKIN, .035, top=SKIN_L)
    stack([(3.12, .86, .74, -.68, .3), (3.4, .74, .66, -.62, .28)], RED_D, .05)                                                             # scarf
    stack([(3.26, .94, .82, -.76, .32), (3.46, .8, .72, -.68, .3)], RED, .05)
    hull([(-.62, .74, 3.34), (.62, .74, 3.34), (-.6, .9, 3.24), (.6, .9, 3.24), (0, .98, 2.74), (0, .84, 2.74), (0, 1.0, 3.2)], RED, .025)
    box((-.92, .42, 3.3), (.36, .34, .26), RED, .05, (0, 18, -30)); bar((-.95, .34, 3.24), (-1.12, -.1, 2.86), .3, .08, RED_D, .02, (1, 0, 0), .16)
    bar((.8, .56, 3.22), (.3, .92, 2.84), .32, .13, STRAP, .03, (0, 1, .4)); bar((.36, .9, 2.88), (-.9, .72, 2.26), .32, .13, STRAP, .03, (0, 1, .1))
    frame((.33, .98, 2.86), .42, .42, .1, .12, BRASS, (0, 27, 6)); box((.33, .95, 2.86), (.2, .1, .2), STRAP, .01, (0, 27, 6))
    bar((.84, .5, 3.24), (.8, -.6, 3.2), .34, .12, STRAP, .03, (0, 0, 1)); bar((.76, -.68, 3.18), (-.88, -.74, 2.3), .32, .12, STRAP, .03, (0, 1, 0)); bar((-.98, .68, 2.34), (-.98, -.7, 2.34), .28, .12, STRAP, .03, (1, 0, 0))
    on("LowerTorso")
    stack([(1.74, .84, .6, -.6, .24), (2.1, .96, .68, -.66, .26)], NAVY, .04)
    stack([(2.0, 1.02, .76, -.74, .28), (2.3, 1.05, .79, -.77, .29)], LEATHER_D, .035)
    frame((.0, .84, 2.15), .56, .42, .1, .14, BRASS); box((0, .82, 2.15), (.34, .1, .22), NAVY, .01)
    box((-.72, .84, 1.98), (.58, .32, .44), LEATHER, .05, (0, 0, 12)); box((-.72, .9, 2.12), (.64, .34, .2), TAN, .04, (-6, 0, 12)); box((-.755, 1.08, 2.02), (.11, .07, .12), BRASS, .015, (0, 0, 12))
    box((.74, -.72, 1.98), (.42, .26, .4), LEATHER_D, .045, (0, 0, 8))
    hull([(x, y, z) for x, z in ((-.42, 2.04), (.42, 2.04), (-.38, 1.4), (.32, 1.4)) for y in (-.72, -.8)], RED_D, .015)
    on("Loincloth")
    f = lambda pts, y0=.74, y1=.83: hull([(x, y, z) for x, z in pts for y in (y0, y1)], RED, .018)
    f([(-.5, 2.08), (.5, 2.08), (-.46, 1.5), (.44, 1.5)]); f([(.44, 1.54), (0, 1.54), (.4, 1.4), (.2, 1.2)]); f([(.06, 1.54), (-.46, 1.54), (-.42, 1.32), (-.24, 1.38)])


def arms():
    sh, el, wr = [V(J[k][2]) for k in ("ShoulderR", "ElbowR", "WristR")]
    on("RightUpperArm")
    d = (el - sh).normalized()
    bar(sh + V((-.12, 0, .06)), el - d * .02, .56, .56, SKIN, .06, (0, 1, 0), .5, .5)
    m = Matrix.Translation(sh + V((.2, .0, .2))) @ R(0, 34, 0) @ Matrix.Diagonal((1.16, 1.2, 1.25, 1)) # shoulder pad
    hull([(x, y, z) for x, y, z in ((-.5, -.4, .14), (-.5, .4, .14), (-.3, -.42, .3), (-.3, .42, .3), (.34, -.46, .24), (.34, .46, .24), (.44, -.5, -.02), (.44, .5, -.02), (-.4, -.46, -.1), (-.4, .46, -.1))], LEATHER, .045, m, TAN)
    hull([(x, y, z) for x in (.3, .47) for y in (-.52, .52) for z in (-.1, .16)], LEATHER_D, .03, m)
    for y in (-.3, 0, .3): hull([(.36 + a * .1, y + b * .1, .16) for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1))] + [(.36, y, .33)], BRASS, .01, m)
    for y in (-.28, 0, .28): hull([(.44, y + b * .09, .06 + a * .09) for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1))] + [(.56, y, .06)], BRASS, .01, m)
    on("RightLowerArm"); d = (wr - el).normalized()
    bar(el - d * .1, wr + d * .02, .48, .5, SKIN, .06, (0, 0, 1), .56, .54)
    bar(el + d * .2, wr - d * .02, .66, .64, LEATHER_D, .045, (0, 0, 1), .74, .7); bar(wr - d * .13, wr + d * .02, .8, .76, TAN, .03, (0, 0, 1))
    # hands. Right one is a fist round the grip, fingers forward
    g = V(J["Grip"][2])
    on("RightHand", Matrix.Translation(g))
    hull([(x, y, z) for x in (-.27, .27) for y, z in ((-.34, -.3), (-.34, .22), (.02, .26), (.02, -.36))], SKIN, .06, top=SKIN_L)
    for i in range(3):
        z = .12 - i * .19
        box((0, .16, z), (.62 - i * .02, .34, .18), SKIN, .045, (0, 0, 0), SKIN_L)
    box((-.27, .06, .26), (.18, .5, .17), SKIN, .045, (6, 0, 6), SKIN_L)
    on("LeftUpperArm"); sh, el, wr = [V(J[k][2]) for k in ("ShoulderL", "ElbowL", "WristL")]; d = (el - sh).normalized()
    bar(sh + V((.12, 0, .08)), el, .62, .62, SKIN, .07, (0, 1, 0), .5, .52)
    m = Matrix.Translation(sh.lerp(el, .66)) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()
    hull([(x, y, z) for x in (-.34, .34) for y in (-.34, .34) for z in (-.09, .1)], RED, .03, m)
    bar(sh.lerp(el, .62) + V((-.1, -.33, 0)), sh.lerp(el, .62) + V((-.2, -.52, -.34)), .16, .06, RED_D, .015, (0, 1, 0), .1)
    on("LeftLowerArm"); d = (wr - el).normalized()
    bar(el - d * .1, wr + d * .02, .5, .5, SKIN, .06, (0, 1, 0), .58, .58)
    bar(el + d * .2, wr - d * .02, .66, .66, LEATHER_D, .045, (0, 1, 0), .76, .76); bar(wr - d * .14, wr + d * .02, .84, .84, TAN, .03, (0, 1, 0))
    on("LeftHand", Matrix.Translation(wr + V((-.02, .04, -.3))))
    box((.02, -.04, .04), (.56, .56, .5), SKIN, .07, (0, 0, 0), SKIN_L)
    for i in range(4): box((.02, .27 - i * .185, -.13), (.66, .175, .36), SKIN, .045, (0, 0, 0), SKIN_L)
    box((.16, .3, .06), (.24, .24, .4), SKIN, .05, (-14, 14, 0), SKIN_L)


def gun():
    on("Gun", Matrix.Translation(J["Grip"][2]))
    bar((0, .02, .3), (0, -.06, -.46), .3, .34, STRAP, .04, (0, 1, 0)); box((0, -.07, -.5), (.42, .46, .14), PALE, .03, (8, 0, 0))
    hull([(x, y, z) for x in (-.24, .24) for y, z in ((-.52, .3), (-.52, .84), (.86, .92), (.98, .8), (.98, .34), (.8, .26))], ORANGE, .045)
    hull([(x, y, z) for x in (-.29, .29) for y, z in ((-.5, .22), (-.5, .4), (1.0, .4), (1.0, .3), (.86, .2))], STEEL_D, .035)
    hull([(x, y, z) for x in (-.26, .26) for y, z in ((-.84, .34), (-.84, .8), (-.46, .9), (-.46, .3))], RED, .06)
    hull([(x, y, z) for x in (-.29, .29) for y, z in ((-.98, .4), (-.98, .76), (-.8, .86), (-.8, .28))], STEEL_D, .05)
    bar((0, -.4, .93), (0, .84, .99), .32, .14, STEEL_D, .03, (0, 0, 1)); bar((0, -.1, 1.02), (0, .7, 1.06), .18, .1, NAVY, .02, (0, 0, 1))
    box((0, -.34, 1.07), (.22, .24, .2), BRASS, .035)
    for s in (-1, 1):
        hull([(s * x, y, z) for x in (.2, .275) for y, z in ((-.12, .48), (-.06, .76), (.62, .8), (.56, .5))], BRASS, .015)
        for i in range(3): hull([(s * x, y + i * .18, z) for x in (.24, .3) for y, z in ((-.0, .53), (.09, .53), (.1, .74), (.19, .74))], NAVY, .008)
        for y, z in ((-.3, .5), (-.3, .76), (.74, .5), (.74, .82)): hull([(s * .22, y + a * .085, z + b * .085) for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1))] + [(s * .31, y + a * .05, z + b * .05) for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1))], BOLT, .008)
    c = (0, .6)
    disc(.92, 1.08, .42, .42, BRASS, 8, .025, c); disc(1.06, 1.2, .46, .46, STEEL_D, 8, .025, c)
    for i in range(8):
        a = math.tau * i / 8; m = Matrix.Translation((0, 0, .6)) @ R(0, math.degrees(a), 0)
        hull([(x, y, z) for x, z in ((-.12, .36), (.12, .36), (-.08, .54), (.08, .54)) for y in (.94, 1.09)], TAN, .02, m)
    disc(1.15, 1.66, .3, .32, COPPER, 8, .025, c)
    for i in range(8):
        m = Matrix.Translation((0, 0, .6)) @ R(0, 45 * i, 0)
        hull([(x, y, z) for x in (-.05, .05) for y in (1.27, 1.52) for z in (.25, .315)], DARK, .008, m)
    disc(1.6, 1.74, .4, .46, BRASS, 8, .025, c); disc(1.7, 2.12, .44, .42, STEEL_D, 8, .02, c)
    for i in range(8):                                                                                                                    # toothed muzzle
        m = Matrix.Translation((0, 0, .6)) @ R(0, 45 * i, 0); col = ORANGE if i % 2 else STEEL
        hull([(x, y, z) for x, y, z in ((-.17, 1.72, .32), (.17, 1.72, .32), (-.2, 1.76, .5), (.2, 1.76, .5), (-.15, 1.8, .6), (.15, 1.8, .6), (-.15, 2.1, .58), (.15, 2.1, .58), (-.19, 2.2, .46), (.19, 2.2, .46), (-.14, 2.2, .35), (.14, 2.2, .35))], col, .025, m)
    box((0, 1.92, 1.2), (.17, .22, .12), RED, .025)
    bar((0, .5, .2), (0, 1.12, .26), .34, .2, LEATHER_D, .04, (0, 0, 1)); bar((0, .62, .1), (0, 1.02, .16), .36, .1, TAN, .025, (0, 0, 1))
    bar((0, .26, .22), (0, .3, .02), .1, .06, STEEL_D, .012, (0, 1, 0)); bar((0, .28, .0), (0, .56, .06), .12, .06, STEEL_D, .012, (0, 0, 1)); bar((0, .56, .05), (0, .6, .24), .12, .06, STEEL_D, .012, (0, 1, 0))
    on("GunGlow", Matrix.Translation(J["Grip"][2])); n = 16; t = []
    pt = lambda i, r, y: (math.cos(math.tau * i / n) * r, y, .6 + math.sin(math.tau * i / n) * r)
    ro = lambda i: .37 if i % 2 == 0 else .28; ri = lambda i: .235 if i % 2 == 0 else .165
    for i in range(n): t += [[pt(i, ro(i), 2.135), pt(i, ri(i), 2.14), pt(i + 1, ri(i + 1), 2.14), pt(i + 1, ro(i + 1), 2.135)]]
    poly(t, GLOW)


def legs():
    for s, side in ((1, "Right"), (-1, "Left")):
        k = side[0]; hip, kn, an = [V(J[j + k][2]) for j in ("Hip", "Knee", "Ankle")]
        on(side + "UpperLeg")
        hull([(s * x, y, z) for x, y, z in ((.04, .52, 2.0), (.84, .5, 2.0), (.04, -.54, 2.0), (.84, -.5, 2.0), (.1, .62, 1.18), (1.08, .6, 1.12), (.1, -.52, 1.18), (1.06, -.5, 1.12), (1.0, 0, 2.0), (1.16, .04, 1.14))], NAVY, .05, top=NAVY_L)
        bar(hip + V((s * .04, 0, -.1)), kn + V((0, 0, -.1)), .54, .56, SKIN, .05, (0, 1, 0))
        on(side + "LowerLeg")
        bar(kn + V((0, -.02, .08)), an + V((0, .02, -.02)), .56, .58, SKIN, .06, (0, 1, 0), .54, .56)
        box(kn.lerp(an, .62) + V((0, 0, 0)), (.74, .74, .34), LEATHER_D, .05, (0, 0, 0), None, (1.06, 1.06))
        box(kn.lerp(an, .5) + V((0, 0, .03)), (.84, .84, .13), TAN, .03, (0, s * 9, 0)); box(kn.lerp(an, .9), (.68, .7, .12), LEATHER, .03, (0, s * -7, 0))
        on(side + "Foot", Matrix.Translation((an.x, an.y, 0)) @ R(0, 0, -s * 8))
        hull([(x, y, z) for x, y in ((-.42, -.38), (.42, -.38), (-.52, .2), (.52, .2), (-.52, .84), (.52, .84), (-.44, .94), (.44, .94)) for z in (0, .15)], SOLE, .03)
        hull([(x, y, z) for x, y, z in ((-.32, -.32, .13), (.32, -.32, .13), (-.32, -.3, .56), (.32, -.3, .56), (-.42, .54, .13), (.42, .54, .13), (-.38, .5, .4), (.38, .5, .4), (-.3, .1, .6), (.3, .1, .6))], SKIN, .05, top=SKIN_L)
        for i in (-1, 0, 1): box((i * .3, .68 + (0 if i else .04), .29), (.29, .42, .32), SKIN, .05, (0, 0, 0), SKIN_L)
        for i in (-1, 0, 1): box((i * .3, .84 + (0 if i else .04), .23), (.27, .16, .22), SKIN_L, .04)
        bar((-.42, .3, .3), (.42, .3, .3), .2, .5, LEATHER, .03, (0, 0, 1)); box((s * -.36, .1, .34), (.12, .5, .16), LEATHER, .025, (-14, 0, 0)); box((s * .36, .1, .34), (.12, .5, .16), LEATHER, .025, (-14, 0, 0))


def finish():
    """Splits long faces, bakes shading, returns {bone: [(three points, normal, three colours)]}."""
    vs, ts = [], []
    for b, col, top, bm in pieces:
        if b not in PLAIN:
            for _ in range(2):
                long = [e for e in bm.edges if e.calc_length() > .62]
                if long: bmesh.ops.subdivide_edges(bm, edges=long, cuts=1, use_grid_fill=True)
        bmesh.ops.triangulate(bm, faces=bm.faces); bm.normal_update()
        n = len(vs); bm.verts.index_update(); vs += [v.co.copy() for v in bm.verts]; ts += [[n + v.index for v in f.verts] for f in bm.faces]
    tree = BVHTree.FromPolygons(vs, ts); rnd = random.Random(4); rays = []
    while len(rays) < 56:
        d = V((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized(); rays.append(d)
    out = {}
    for b, col, top, bm in pieces:
        lay = bm.faces.layers.int["edge"]; zs = [v.co.z for v in bm.verts]; lo, hi = min(zs), max(zs)
        for f in bm.faces:
            if f.calc_area() < 1e-7: continue
            n = f.normal; c = f.calc_center_median(); cols = []
            for v in f.verts:
                if b in GLOWS: cols.append((1, 1, 1)); continue
                p = v.co.lerp(c, .12) + n * .012; hit = tot = 0
                for d in rays:
                    k = d.dot(n)
                    if k < 0: d = -d; k = -k
                    tot += k; r = tree.ray_cast(p, d, .95)
                    if r[0]: hit += k * (1 - (r[3] / .95) ** 1.2 * .8)
                ao = 1 - hit / max(tot, 1); base = V(col)
                if col in BRIGHT: ao = max(ao, .9)
                if top: base = base.lerp(V(top), max(0, (v.co.z - lo) / (hi - lo + 1e-6) - .35) / .65 * (.55 + .45 * max(0, n.z)))
                k = (.42 + .58 * ao ** .9) * (1.0 + .10 * n.z) * (EDGE.get(b, 1.14) if f[lay] else 1)
                cols.append(tuple(max(0, min(1, x * k)) for x in base))
            out.setdefault(b, []).append(([v.co.copy() for v in f.verts], n.copy(), cols))
    return out


def export(data, path):
    os.makedirs(path, exist_ok=True); b64 = lambda b: base64.b64encode(bytes(b)).decode(); total = 0
    for name, faces in data.items():
        seen = {}; vb = bytearray(); tb = bytearray()
        for pts, n, cols in faces:
            for p, c in zip(pts, cols):
                key = (round(p.x * 4000), round(p.z * 4000), round(-p.y * 4000), round(n.x * 127), round(n.z * 127), round(-n.y * 127), *[round(x * 255) for x in c])
                if key not in seen: seen[key] = len(seen); vb += struct.pack("<hhhbbbBBB", *key)
                tb += struct.pack("<H", seen[key])
        t = 'return {\n\tVertices = "%s",\n\tTriangles = "%s",\n}\n' % (b64(vb), b64(tb)); assert len(t) < 195000 and len(seen) < 65536, (name, len(t))
        open(os.path.join(path, name + ".luau"), "w", newline="\n").write(t); total += len(faces)
    s = "return {\n" + "".join('\t{ "%s", "%s", "%s", Vector3.new(%.4f, %.4f, %.4f) },\n' % (k, a, b, p[0], p[2], -p[1]) for k, (a, b, p) in J.items()) + "}\n"
    open(os.path.join(path, "Rig.luau"), "w", newline="\n").write(s); return total


def render(data, path, tweak=None):
    sc = bpy.context.scene; lin = lambda x: x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4
    for name, faces in data.items():
        me = bpy.data.meshes.new(name); me.from_pydata([p for f in faces for p in f[0]], [], [(i * 3, i * 3 + 1, i * 3 + 2) for i in range(len(faces))])
        a = me.color_attributes.new("C", "FLOAT_COLOR", "CORNER")
        for i, c in enumerate(c for f in faces for c in f[2]): a.data[i].color = (*[lin(x) for x in c], 1)
        ob = bpy.data.objects.new(name, me); sc.collection.objects.link(ob); m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; b = nt.nodes["Principled BSDF"]; me.materials.append(m)
        b.inputs["Roughness"].default_value = .65
        if name in GLOWS: b.inputs["Emission Color"].default_value = (1, .13, .03, 1); b.inputs["Emission Strength"].default_value = 9
        else: v = nt.nodes.new("ShaderNodeVertexColor"); v.layer_name = "C"; nt.links.new(v.outputs[0], b.inputs["Base Color"])
    if tweak: tweak()
    sc.render.engine = "CYCLES"; pr = bpy.context.preferences.addons["cycles"].preferences; pr.compute_device_type = "OPTIX"; pr.get_devices()
    for d in pr.devices: d.use = d.type == "OPTIX"
    sc.cycles.device = "GPU"; sc.cycles.samples = 48; sc.cycles.use_denoising = True; sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.10, .15, .18, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 1.6
    for loc, e, sz in (((-4, 5, 8), 620, 3), ((6, 4, 3), 160, 4), ((0, -6, 6), 260, 3)):
        l = bpy.data.lights.new("l", "AREA"); l.energy = e; l.size = sz; o = bpy.data.objects.new("l", l); o.location = loc; o.rotation_euler = (V((0, 0, 2.6)) - V(loc)).to_track_quat("-Z", "Y").to_euler(); sc.collection.objects.link(o)
    cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co; cam.lens = LENS
    sc.render.resolution_x, sc.render.resolution_y = SHAPE
    for name, d in dict(front=(.05, 11, 1.2), quarter=(-4, 10.2, 1.8), side=(11, 1.0, 1), back=(-4.5, -10, 2.4)).items():
        c = V((.1, .3, CENTRE)); co.location = c + V(d) * FAR; co.rotation_euler = (-V(d)).to_track_quat("-Z", "Y").to_euler(); sc.render.filepath = os.path.join(path, name + ".png"); bpy.ops.render.render(write_still=True)


def main():
    a = sys.argv[sys.argv.index("--") + 1:]; bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.preferences.addon_enable(module="cycles")
    opt = dict(zip(a[::2], a[1::2])); log = opt.get("--log")
    try:
        for f in (head, body, arms, gun, legs): f()
        data = finish(); msg = "tris %d %s" % (sum(map(len, data.values())), {k: len(v) for k, v in data.items()})
        if "--out" in opt: export(data, opt["--out"])
        if "--render" in opt: render(data, opt["--render"])
    except Exception: msg = traceback.format_exc()
    if log: open(log, "w").write(msg)
    print(msg)


if __name__ == "__main__": main()
