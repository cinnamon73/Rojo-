"""
The upgrade trinkets that hang on the guns, built with the guns' own tools and materials.

    blender -b --python tools/blender_trinkets.py -- --out src [CharmDamage ...]

One function per upgrade, called T_ and the upgrade's id. Each is about one stud
across, hangs from (0, 0, .5) and is read from behind (-f), where the player is.
Dark metal and brass, with one glowing piece in the upgrade's colour. Writes
src/server/GunMeshData/Charm<Id>/. Then run GunPublisher. Where they hang on each
gun is in CharmConfig; the relics are in blender_charms.py.
"""
import bpy, math, os, sys, traceback
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blender_guns as o
from blender_guns import lathe, box, slab, tube, turned, parts
from mathutils import Matrix, Vector
T = math.tau
FACE = Matrix.Rotation(-T / 4, 4, "Z")  # a side outline (f, u) becomes a front one (x, u)


def plate(pts, d, mat, f=0.0, bev=0.02, n=5, seg=2, crown=0.0):
    k = len(parts); slab(pts, d, mat, bev, seg, -f, n, crown); turned(k, FACE)
def wire(pts, r, mat, f=0.0, n=8, k=5, flat=1.0, closed=False):
    i = len(parts); tube(pts, r, mat, -f, n, k, flat, closed); turned(i, FACE)
def oval(x, u, a, b, r, mat, f=0.0, m=8, n=8): wire([(x + math.cos(T * i / m) * a, u + math.sin(T * i / m) * b) for i in range(m)], r, mat, f, n, 2, 1.0, True)
def face(prof, mat, x=0.0, u=0.0, f=0.0, n=20): lathe([(-a, r) for a, r in prof][::1], mat, (x, f, u), "F", n)  # along counts towards the player
def ring(u=0.5, r=0.07): oval(0, u, r, r, 0.022, "Brass", 0, 8, 6)
def ball(at, r, mat, n=18, m=8, su=1.0): lathe([(-math.cos(math.pi * i / m) * r * su, math.sin(math.pi * i / m) * r) for i in range(m + 1)], mat, at, "U", n)
def gem(x, u, r, f, d=0.06): lathe([(0, 0), (d * .55, r * .62), (d * 1.6, r), (d * 2, r)], "Glow", (x, f - d, u), "F", 8)


def T_Damage():
    ring(.52); lathe([(-.55, 0), (-.55, .2), (-.5, .215), (-.46, .2), (-.45, .165), (-.4, .165), (-.38, .205), (.06, .195), (.1, .165), (.13, .165)], "Brass", n=18, axis="U")
    lathe([(-.12, .2), (-.1, .212), (-.03, .21), (-.01, .195)], "Glow", n=18, axis="U"); lathe([(.1, .155), (.18, .155), (.28, .135), (.38, .09), (.45, .035), (.46, 0)], "Steel", n=18, axis="U")
def T_FireRate():
    ring(.5); wire([(-.3, .3), (-.38, .0), (-.22, -.34), (.1, -.42), (.36, -.2), (.38, .1), (.3, .3)], .045, "Brass", flat=1.6)
    plate([(-.42, .28, 1), (.42, .28, 1), (.34, .43), (.0, .46), (-.34, .43)], .2, "Iron", 0, .03)
    wire([(.06, .3), (.1, .1), (.02, -.08), (-.12, -.2)], .055, "Steel", flat=1.5, k=7); gem(0, .36, .055, -.1); gem(.075, .06, .035, -.08, .03)
def T_Magazine():
    ring(.55); plate([(-.33, .14, 1), (.33, .14, 1), (.35, -.2), (.24, -.44), (-.24, -.44), (-.35, -.2)], .32, "Leather", 0, .07, seg=3)
    plate([(-.36, .2), (.36, .2), (.37, .05), (.16, -.08), (0, -.16), (-.16, -.08), (-.37, .05)], .38, "Leather", 0, .03)
    face([(.18, .085), (.21, .085), (.23, .06), (.23, 0)], "Brass", 0, -.05, n=14); gem(0, -.05, .04, -.225, .03)
    for x in (-.2, 0, .2): lathe([(.1, .075), (.33, .075), (.35, .06)], "Brass", (x, 0, 0), "U", 12); lathe([(.33, .06), (.42, .045), (.49, 0)], "Steel", (x, 0, 0), "U", 12)
def T_Reload():
    ring(.52); lathe([(-.5, .0), (-.5, .05), (-.1, .05), (-.08, .08), (-.02, .08), (0, .055), (.06, .055)], "Steel", n=14, axis="U")
    for s in (-1, 1): oval(s * .2, .24, .17, .19, .05, "Brass", 0, 8, 8)
    lathe([(.04, .09), (.08, .105), (.38, .105), (.42, .08), (.42, 0)], "Brass", n=14, axis="U"); gem(0, .24, .07, -.09)
    box((.11, 0, -.4), (.18, .06, .09), "Steel", .015); box((.09, 0, -.26), (.13, .06, .07), "Steel", .015)
def T_Pierce():
    ring(.55); lathe([(-.62, 0), (-.3, .075), (.05, .125), (.12, .125), (.16, .09), (.3, .09)], "Steel", n=6, axis="U"); lathe([(.1, .15), (.13, .2), (.2, .2), (.23, .15)], "Brass", n=18, axis="U")
    lathe([(.26, .09), (.3, .15), (.42, .15), (.48, .07), (.48, 0)], "Iron", n=18, axis="U"); lathe([(.23, .105), (.27, .105)], "Glow", n=16, axis="U"); oval(0, -.1, .3, .3, .035, "Brass", 0, 10)
    for s in (-1, 1): box((s * .19, 0, -.1), (.2, .05, .05), "Brass", .012)
def T_CritChance():
    ring(.54); lathe([(-.1, .33), (-.12, .4), (-.08, .44), (.06, .44), (.12, .4), (.12, .3), (.12, 0)], "Brass", n=26, axis="F")
    lathe([(-.125, .0), (-.12, .16), (-.09, .32), (.05, .34)], "Steel", n=24, axis="F"); face([(.1, .19), (.14, .185), (.155, .16), (.155, 0)], "Glow", n=20); face([(.14, .085), (.18, .08), (.19, .04), (.19, 0)], "Iron", n=14)
    for s, a in ((1, .27), (-1, -.24)): plate([(-.36, a * .55), (0, a * 1.45), (.36, a * .55), (0, a * .95)], .12, "Iron", -.13, .02, n=6)
    for i in range(6): a = T * (i + .5) / 6; face([(.08, .035), (.13, .03), (.13, 0)], "Steel", math.cos(a) * .4, math.sin(a) * .4, n=8)
def T_CritDamage():
    ring(.56); lathe([(-.58, 0), (-.58, .05), (-.5, .065), (-.46, .045), (.4, .04), (.5, .06), (.5, 0)], "Wood", n=12, axis="U")
    for s in (-1, 1):
        plate([(s * .05, .3, 1), (s * .05, .04, 1), (s * .2, -.02), (s * .33, -.2, 1), (s * .47, .02), (s * .47, .32), (s * .33, .54, 1), (s * .2, .36)], .085, "Iron", 0, .02)
        plate([(s * .33, -.25, 1), (s * .54, .0), (s * .54, .34), (s * .33, .59, 1), (s * .42, .3), (s * .42, .04)], .06, "Steel", 0, .02)
    lathe([(0, .07), (.02, .1), (.32, .1), (.34, .07)], "Brass", n=14, axis="U"); lathe([(-.62, .03), (-.6, .075), (-.52, .075), (-.5, .05)], "Brass", n=12, axis="U"); gem(0, .17, .075, -.08)
def T_Explode():
    ball((0, 0, -.12), .38, "Iron", 22, 10); lathe([(.18, .16), (.22, .175), (.3, .165), (.34, .13), (.34, 0)], "Brass", n=18, axis="U"); lathe([(-.155, .384), (-.15, .4), (-.09, .4), (-.085, .384)], "Brass", n=24, axis="U")
    wire([(0, .3), (.02, .42), (.1, .5), (.2, .48)], .03, "Leather", k=6); k = len(parts); lathe([(-.09, 0), (0, .05), (.13, 0)], "Glow", (.23, 0, .5), "U", 6); lathe([(-.09, 0), (0, .035), (.09, 0)], "Glow", (.23, 0, .5), "X", 6); face([(-.02, .1), (.05, .1)], "Brass", 0, -.12, -.36, 16); gem(0, -.12, .075, -.4)
def T_Health():
    ring(.53); P = lambda k: [(-.4 * k, .36 * k, 1), (0, .43 * k), (.4 * k, .36 * k, 1), (.39 * k, .0), (.24 * k, -.32 * k), (0, -.53 * k, 1), (-.24 * k, -.32 * k), (-.39 * k, .0)]
    plate(P(1), .1, "Brass", 0, .03); plate(P(.84), .1, "Iron", -.035, .025); box((0, -.09, -.02), (.065, .03, .68), "Steel", .012); box((0, -.09, .08), (.6, .03, .065), "Steel", .012)
    face([(.08, .17), (.12, .16), (.13, .11)], "Brass", 0, .08, n=20); gem(0, .08, .115, -.12, .05); [face([(.05, .03), (.075, .025), (.075, 0)], "Steel", x, z, n=8) for x, z in ((-.33, .3), (.33, .3), (0, -.44))]
def T_HealOnKill():
    ring(.55); k = len(parts); lathe([(.25, .17), (.1, .17), (-.1, .145), (-.3, .09), (-.45, .04), (-.54, 0)][::-1], "Steel", n=16, axis="U", bev=0)
    for v in parts[k][0].data.vertices: v.co.x += .55 * max(0, .2 - v.co.z) ** 2 - .05; v.co.y *= .8
    lathe([(.16, .18), (.18, .21), (.24, .21), (.27, .185), (.36, .17), (.42, .11), (.46, .05), (.46, 0)], "Brass", (-.04, 0, 0), "U", 18); lathe([(.1, .175), (.12, .19), (.15, .175)], "Steel", (-.045, 0, 0), "U", 18); gem(-.04, .3, .07, -.16)
def T_Magnet():
    ring(.53); wire([(-.29, -.26), (-.3, .02), (-.22, .26), (0, .37), (.22, .26), (.3, .02), (.29, -.26)], .1, "Iron", n=10, k=5, flat=1.15)
    for s in (-1, 1): lathe([(-.47, 0), (-.47, .1), (-.44, .115), (-.3, .115)], "Steel", (s * .29, 0, 0), "U", 14); lathe([(-.32, .125), (-.24, .125)], "Glow", (s * .29, 0, 0), "U", 14); lathe([(-.25, .11), (-.23, .135), (-.17, .135), (-.15, .11)], "Brass", (s * .291, 0, 0), "U", 14)
    lathe([(-.08, .125), (-.06, .15), (.06, .15), (.08, .125)], "Brass", (0, 0, .365), "X", 14)
def T_MoveSpeed():
    ring(.55); slab([(-.2, .42, 1), (.12, .42, 1), (.12, .05), (.2, -.14), (.42, -.24), (.46, -.4, 1), (-.22, -.4, 1), (-.24, -.1), (-.18, .1)], .28, "Leather", crown=.05); turned(len(parts) - 1, FACE)
    plate([(-.25, -.37, 1), (.49, -.37, 1), (.49, -.46, 1), (.12, -.46, 1), (.08, -.43, 1), (-.06, -.43, 1), (-.08, -.53, 1), (-.25, -.53, 1)], .3, "Iron", 0, .015); plate([(-.235, .33), (.155, .33), (.155, .45), (-.235, .45)], .33, "Leather", 0, .03)
    box((-.04, 0, .06), (.33, .31, .06), "Brass", .015); box((-.06, 0, -.12), (.4, .3, .05), "Brass", .015)
    for i in range(3): plate([(-.08, .02 + i * .1, 1), (-.2, .04 + i * .12), (-.42 - i * .06, .2 + i * .15, 1), (-.22, .15 + i * .12), (-.08, .1 + i * .1, 1)], .035, "Glow", -.18 - i * .012, 0, n=3)
    face([(.16, .06), (.2, .055), (.21, 0)], "Brass", -.07, .1, n=12)
def T_AirJump():
    ring(.55); k = len(parts)
    for s in (-1, 1):
        for i in range(8): u = .24 - i * .09; w = .22 * math.sin(math.pi * (.2 + .72 * (i + 1) / 9)); plate([(0, u + .1, 1), (s * w * .7, u + .02), (s * w, u - .15, 1), (s * w * .6, u - .16), (0, u - .1, 1)], .035, "Glow" if i in (6, 7) else "Steel", -.004 * i, 0, n=3)
    wire([(0, .5), (0, .3), (.0, -.3), (.03, -.56)], .022, "Brass", n=8); lathe([(.3, .03), (.33, .065), (.42, .065), (.46, .03)], "Brass", n=14, axis="U")
    for ob, _ in parts[k:]:
        for v in ob.data.vertices: v.co.x += .35 * (v.co.z - .45) ** 2 * .35
def T_Grapple():
    ring(.55); lathe([(-.42, .05), (.3, .05)], "Steel", n=12, axis="U"); lathe([(.22, .06), (.25, .11), (.36, .11), (.4, .07), (.46, .05), (.46, 0)], "Brass", n=16, axis="U")
    for i in range(4): lathe([(-.03, .05), (0, .08), (.03, .05)], "Leather", (0, 0, .17 - i * .06), "U", 12)
    for i in range(3):
        k = len(parts); tube([(0, -.42), (.2, -.44), (.36, -.28), (.38, -.06)], .042, "Steel", k=6, n=8); lathe([(0, .055), (.06, .05), (.2, 0)], "Steel", (0, .385, -.1), "U", 8); turned(k, Matrix.Rotation(T / 4 + T * i / 3, 4, "Z"))
    lathe([(-.52, 0), (-.5, .07), (-.36, .1), (-.33, .06)], "Brass", n=16, axis="U"); lathe([(-.32, .062), (-.26, .062)], "Glow", n=12, axis="U")
def T_Recharge():
    ring(.56)
    for s in (-1, 1): lathe([(-.045, .27), (-.03, .3), (.02, .3), (.045, .25), (.06, .1), (.06, 0)] if s > 0 else [(-.06, 0), (-.06, .1), (-.045, .25), (-.02, .3), (.03, .3), (.045, .27), (.045, 0)], "Brass", (0, 0, s * .42), "U", 22)
    lathe([(-.38, 0), (-.38, .2), (-.3, .215), (-.16, .16), (-.05, .05), (0, .032), (.05, .05), (.16, .16), (.2, .18), (.2, 0)], "Glow", n=16, axis="U"); lathe([(.2, .18), (.3, .215), (.38, .2)], "Steel", n=16, axis="U"); lathe([(-.03, .05), (0, .07), (.03, .05)], "Brass", n=14, axis="U")
    for i in range(3): a = T * i / 3 + T / 4; lathe([(-.38, .022), (-.05, .022), (0, .04), (.05, .022), (.38, .022)], "Brass", (math.cos(a) * .25, math.sin(a) * .25, 0), "U", 8)
def T_Area():
    ring(.54); face([(-.05, .24), (.05, .24), (.08, .21), (.08, 0)], "Brass", n=24); face([(.07, .16), (.11, .15), (.11, .1)], "Iron", n=20); gem(0, 0, .12, -.1, .05)
    for i in range(12):
        k = len(parts); L = .5 if i % 2 == 0 else .38; w = .085 if i % 2 == 0 else .055; lathe([(.2, w), (.27, w), (L, 0)], "Brass" if i % 2 == 0 else "Steel", (0, 0, 0), "U", 4); turned(k, Matrix.Diagonal((1, .45, 1, 1))); turned(k, Matrix.Rotation(T * i / 12, 4, "Y"))
def T_Echo():
    ring(.57); wire([(-.22, .3), (-.1, .43), (0, .48), (.12, .4), (.19, .22), (.2, .02)], .028, "Steel", k=6)
    for x, f, u, s in ((-.21, -.05, 0, 1.0), (.2, .06, -.2, .85)):
        lathe([(-.3 * s, .25 * s), (-.27 * s, .265 * s), (-.23 * s, .235 * s), (-.1 * s, .175 * s), (.08 * s, .15 * s), (.19 * s, .1 * s), (.23 * s, .04 * s), (.3 * s, .035 * s), (.3 * s, 0)], "Brass", (x, f, u), "U", 20); lathe([(-.075 * s, .172 * s), (-.07 * s, .185 * s), (-.02 * s, .175 * s), (-.015 * s, .16 * s)], "Glow", (x, f, u), "U", 20); ball((x, f, u - .32 * s), .065 * s, "Iron", 10, 6)
def T_Ability():
    ring(.56, .085); lathe([(.3, .05), (.42, .05), (.43, .075), (.49, .075), (.5, .05)], "Brass", n=12, axis="U"); face([(-.1, 0), (-.1, .3), (-.06, .38), (.05, .4), (.09, .375), (.1, .33), (.07, .315)], "Brass", 0, -.05, n=28); face([(.0, .32), (.08, .315), (.08, 0)], "Steel", 0, -.05, n=28)
    for i in range(12): a = T * i / 12; k = len(parts); box((0, -.082, .27), (.022 if i % 3 else .04, .02, .05 if i % 3 else .075), "Iron" if i % 3 else "Glow", 0); turned(k, Matrix.Translation((0, 0, -.05)) @ Matrix.Rotation(a, 4, "Y"))
    for a, L, w in ((.9, .17, .04), (-.35, .24, .028)): k = len(parts); box((0, -.09, L / 2), (w, .015, L), "Iron", 0); turned(k, Matrix.Translation((0, 0, -.05)) @ Matrix.Rotation(a, 4, "Y"))
    face([(.06, .035), (.11, .03), (.11, 0)], "Brass", 0, -.05, n=10)
def T_Kindling():
    ring(.56)
    for x, f, a, h in ((-.13, .02, -.16, .0), (.0, -.06, .03, .06), (.14, .03, .2, -.02), (.03, .1, -.06, .02)):
        k = len(parts); lathe([(-.55, 0), (-.55, .055), (.16, .05), (.16, 0)], "Wood", n=7, axis="U"); lathe([(.1, .055), (.17, .07), (.26, .055), (.4, 0)], "Glow", n=7, axis="U"); lathe([(.06, .053), (.13, .058)], "Char", n=7, axis="U"); turned(k, Matrix.Translation((x, f, h - .02)) @ Matrix.Rotation(a, 4, "Y"))
    for u in (-.12, -.19, -.26): lathe([(-.035, .19), (0, .235), (.035, .19)], "Leather", (.01, .02, u), "U", 14)
    face([(.2, .07), (.25, .06), (.25, 0)], "Brass", 0, -.19, n=12); wire([(-.02, .5), (-.2, .2), (-.2, -.1)], .018, "Steel", .02); wire([(.02, .5), (.22, .2), (.21, -.1)], .018, "Steel", .02)
def T_Wildfire():
    ring(.58, .06); lathe([(-.54, 0), (-.54, .24), (-.49, .27), (-.44, .27), (-.4, .22), (-.38, .1)], "Brass", n=20, axis="U"); lathe([(.2, .25), (.22, .28), (.26, .27), (.34, .17), (.42, .11), (.46, .1), (.5, .05), (.52, 0)], "Brass", n=20, axis="U"); lathe([(-.4, .12), (-.33, .1), (-.3, 0)], "Iron", n=12, axis="U")
    k = len(parts); lathe([(-.33, .05), (-.24, .13), (-.14, .135), (0, .075), (.1, .03), (.17, 0)], "Glow", n=8, axis="U")
    for i in range(6): a = T * (i + .5) / 6; k = len(parts); tube([(.21, -.42), (.265, -.25), (.265, .05), (.23, .23)], .02, "Iron", n=6, k=3); turned(k, Matrix.Rotation(a, 4, "Z"))
    lathe([(-.13, .262), (-.12, .28), (-.09, .28), (-.08, .262)], "Iron", n=20, axis="U", ring=True)
def T_DeepCold():
    ring(.55); oval(0, 0, .42, .42, .04, "Steel", 0, 12, 8)
    for i in range(6):
        k = len(parts); box((0, 0, .19), (.055, .06, .4), "Glow", 0)
        for s in (-1, 1): j = len(parts); box((0, 0, .07), (.04, .05, .15), "Glow", 0); turned(j, Matrix.Translation((0, 0, .2)) @ Matrix.Rotation(s * .9, 4, "Y"))
        face([(-.05, .05), (.05, .05), (.065, .03), (.065, 0)], "Brass", 0, .42, n=10); turned(k, Matrix.Rotation(T * i / 6, 4, "Y"))
    face([(-.05, .1), (.05, .1), (.08, .07), (.08, 0)], "Steel", n=6)
def T_Shatter():
    ring(.55); lathe([(.24, .11), (.28, .14), (.36, .13), (.44, .06), (.46, 0)], "Brass", n=16, axis="U")
    for x, f, a, L, w in ((0, -.03, 0, .84, .135), (-.12, .03, .3, .6, .09), (.13, .02, -.36, .56, .085), (.05, .1, -.12, .66, .09)): k = len(parts); lathe([(0, w * .5), (-L * .25, w), (-L * .62, w * .8), (-L, 0)][::-1], "Glow", n=6, axis="U"); turned(k, Matrix.Translation((x * .5, f, .3)) @ Matrix.Rotation(a, 4, "Y"))
    for i in range(4): a = T * (i + .5) / 4; k = len(parts); tube([(.1, .3), (.2, .16), (.21, .0), (.14, -.12)], .026, "Brass", n=6, k=4); turned(k, Matrix.Rotation(a, 4, "Z"))
def T_Conductor():
    ring(.57, .05); lathe([(-.55, 0), (-.55, .27), (-.51, .3), (-.46, .3), (-.42, .25), (-.42, 0)], "Iron", n=22, axis="U"); lathe([(-.43, .23), (-.4, .24), (-.37, .2)], "Brass", n=20, axis="U"); lathe([(-.4, .1), (.2, .1)], "Wood", n=12, axis="U")
    for i in range(8): lathe([(-.036, .13), (-.018, .165 - i * .005), (.018, .165 - i * .005), (.036, .13)], "Brass", (0, 0, -.32 + i * .066), "U", 14)
    lathe([(.18, .09), (.2, .15), (.24, .16), (.26, .1)], "Iron", n=16, axis="U"); ball((0, 0, .37), .145, "Glow", 12, 6); oval(0, .37, .19, .19, .025, "Steel", 0, 10, 6)
def T_Overcharge():
    ring(.57, .06)
    for u, s in ((-.44, 1), (.3, 1)): lathe([(-.09, 0), (-.09, .2), (-.06, .25), (-.03, .235), (0, .25), (.05, .25), (.08, .2), (.08, 0)], "Brass", (0, 0, u), "U", 20)
    lathe([(-.4, .165), (.26, .165)], "Glow", n=14, axis="U"); lathe([(.36, .1), (.4, .1), (.42, .07), (.48, .07), (.49, 0)], "Steel", n=14, axis="U")
    for i in range(5): a = T * (i + .5) / 5 + T / 4; box((math.cos(a) * .2, math.sin(a) * .2, -.07), (.045, .045, .64), "Iron", .012)
    lathe([(-.11, .2), (-.1, .225), (-.04, .225), (-.03, .2)], "Iron", n=20, axis="U", ring=True)
def Chain():
    """An eye bolt in the gun's side, a slim arm and three links."""
    k = len(parts); lathe([(-.5, .05), (-.44, .05), (-.43, .1), (-.38, .11), (-.36, .07), (-.34, .035), (-.03, .03)], "Brass", (0, 0, .44), "X", 12); oval(0, .42, .06, .06, .024, "Brass", 0, 8, 6)
    for i, u in enumerate((.29, .15, .01)):
        j = len(parts); oval(0, u, .055, .095, .021, "Brass", 0, 8, 6)
        if i % 2 == 0: turned(j, Matrix.Rotation(T / 4, 4, "Z"))


def main():
    a = sys.argv[sys.argv.index("--") + 1:]; out = a[a.index("--out") + 1]; names = [n for n in a if n not in ("--out", out)]
    try:
        for f in [n for n in globals() if n.startswith("T_")] + ["Chain"]:
            name = "Charm" + f.replace("T_", "")
            if names and name not in names: continue
            bpy.ops.wm.read_factory_settings(use_empty=True); parts.clear(); globals()[f]()
            o.export(name, o.finish(), (0, 0, 0), None, out)
    except Exception: traceback.print_exc()


if __name__ == "__main__": main()
