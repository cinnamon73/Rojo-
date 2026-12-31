"""
What enemies drop now and then: the six boons. Same toolkit and options as blender_shop.py.

    blender -b --python tools/blender_boons.py -- [--only Doombell] [--render DIR] [--wide 3] [--out DIR]
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blender_shop as s
from blender_shop import (p, T, R, V, rgb, hull, blob, cone, oval, box, bar, stack, flame, coin, on, ring, star, flask,
                          WHITE, INK, CREAM, GOLD, GOLD_L, HOT, HOTTER, CYAN, ICE_L, WOOD, WOOD_L, WOOD_D, IRON, IRON_L, RED, RED_L, PURPLE, PURPLE_L)

STONE, STONE_L, STONE_D = rgb(112, 108, 128), rgb(168, 164, 186), rgb(62, 58, 78)
BONE, BONE_D = rgb(236, 226, 202), rgb(48, 14, 28)


def Wyrmblood():
    """A flask of dragon's blood, held in the claws it came from."""
    flask(rgb(190, 16, 26), rgb(255, 74, 50), IRON); G, GL = rgb(44, 66, 58), rgb(92, 132, 104)
    hull(ring(-.3, 1.12, 8) + ring(.12, 1.3, 8), G, .08, None, GL)
    for i in range(4):
        m = R(0, 0, 45 + 90 * i)
        for a, b, r, q in (((0, 1.1, -.05), (0, 1.66, .7), .3, .27), ((0, 1.66, .7), (0, 1.5, 1.5), .27, .2)):
            hull([(x * k, y + yy * k, z) for (_, y, z), k in ((a, r), (b, q)) for x, yy in ((-1, 0), (1, 0), (0, -1), (0, 1))], G, .05, m, GL)
        hull([(x, y, 1.42) for x, y in ((-.19, 1.5), (.19, 1.5), (0, 1.7), (0, 1.3))] + [(0, .94, 2.12)], CREAM, .02, m, WHITE)
    for a, x, z, h in ((0, 0, 1.0, 1.1),): hull([(x + u * .5, 1.16 + v, z + w * h) for u, w in ((0, 1), (.62, .1), (.42, -.24), (0, -.4), (-.42, -.24), (-.62, .1)) for v in (-.1, .16)], HOT, .04, None, HOTTER)


def ReapersDue():
    """Death's own skull under a hood, before a scythe."""
    on("Body"); C, CL = rgb(44, 32, 74), rgb(92, 68, 148); G, GL = rgb(60, 240, 150), rgb(200, 255, 220)
    m = T((.1, -.5, 1.6)) @ R(0, 24, 0); bar((0, 0, -2.3), (0, 0, 2.2), .15, .13, WOOD_D, .03) if False else hull([(math.cos(math.tau * i / 6) * .15, math.sin(math.tau * i / 6) * .15, z) for i in range(6) for z in (-2.3, 2.3)], WOOD, .03, m, WOOD_L)
    pts = [(math.radians(a), r, w) for a, r, w in ((4, 0, .42), (24, 0, .44), (46, 0, .4), (68, 0, .3), (90, 0, .02))]
    for (a, _, w), (b, _, v) in zip(pts, pts[1:]):
        arc = lambda t, k: (.1 - math.sin(t) * (2.5 - k), .5 + math.cos(t) * (1.6 - k) + .1)
        hull([(x, y, z) for (x, z), y in [(arc(a, 0), .02), (arc(a, 0), -.02), (arc(b, 0), .02), (arc(b, 0), -.02), (arc(a, w), .1), (arc(a, w), -.1), (arc(b, v), .1), (arc(b, v), -.1)]], IRON_L, .02, m, WHITE)
    hull([(math.cos(math.tau * i / 6) * .24, math.sin(math.tau * i / 6) * .24, z) for i in range(6) for z in (1.75, 2.35)], GOLD, .04, m, GOLD_L)
    hull(ring(.0, 1.3, 10, .8) + ring(.6, 1.06, 10, .8) + ring(1.3, .9, 10, .8), C, .1, None, CL)
    blob((0, -.12, 1.86), (1.12, .92, 1.16), C, CL, None, 12, .08); hull([(-.5, -.3, 2.5), (.5, -.3, 2.5), (0, .5, 2.7), (0, -.9, 3.3), (0, -.9, 2.2)], C, .1, None, CL)
    blob((0, .42, 1.92), (.76, .66, .72), BONE, WHITE, None, 12, .05); hull([(x, y, z) for x, z in ((-.42, 1.5), (.42, 1.5), (.34, .98), (-.34, .98)) for y in (.2, .92)], BONE, .06, None, WHITE)
    for q in (-1, 1): blob((q * .3, .98, 1.86), (.21, .13, .23), BONE_D, None, None, 9, .02); blob((q * .3, 1.08, 1.86), (.1, .07, .11), G, GL, None, 8, .01)
    hull([(x, y, z) for x, z in ((-.09, 1.5), (.09, 1.5), (0, 1.7)) for y in (.9, 1.08)], BONE_D, .01)
    for x in (-.22, 0, .22): box((x, .92, 1.2), (.05, .1, .34), BONE_D, .005)


def Doombell():
    """A bell nobody wants to hear: cracked, and lit from inside."""
    on("Body"); B, BL, BD = rgb(120, 74, 38), rgb(206, 146, 74), rgb(66, 38, 28); F = rgb(255, 120, 30)
    prof = [(.35, 1.5), (.62, 1.34), (1.1, 1.08), (1.7, .92), (2.2, .78), (2.52, .44)]
    for (a, r), (b, q) in zip(prof, prof[1:]): hull(ring(a, r, 14) + ring(b, q, 14), B, .03, None, BL)
    hull(ring(.2, 1.62, 14) + ring(.46, 1.52, 14), GOLD, .05, None, GOLD_L); hull(ring(1.78, 1.0, 14) + ring(1.96, .95, 14), GOLD, .04, None, GOLD_L); hull(ring(.17, 1.3, 14) + ring(.24, 1.3, 14), F, .01, None, HOTTER)
    hull([(math.cos(math.tau * i / 6) * .1, math.sin(math.tau * i / 6) * .1, z) for i in range(6) for z in (-.1, .4)], IRON, .02); blob((0, 0, -.22), (.36, .36, .34), IRON, IRON_L, None, 9, .04)
    for q in (-1, 1): hull([(q * x, y, z) for x, z in ((.2, 2.45), (.5, 2.5), (.52, 2.98), (.26, 2.9)) for y in (-.18, .18)], B, .06, None, BL)
    hull([(x, y, z) for x in (-.54, .54) for y in (-.18, .18) for z in (2.86, 3.14)], B, .07, None, BL)
    for a, b in (((-.1, 1.7), (.16, 1.34)), ((.16, 1.34), (-.12, 1.08)), ((-.12, 1.08), (.2, .66)), ((.2, .66), (.06, .44))):
        ya, yb = 1.02 + max(0, 1.7 - a[1]) * .4, 1.02 + max(0, 1.7 - b[1]) * .4
        hull([(x + d, y + e, z) for (x, z), y in ((a, ya), (b, yb)) for d in (-.07, .07) for e in (-.3, .04)], F, .01, None, HOTTER)


def EndlessPowder():
    """A powder keg with bullets round its middle and its fuse alight."""
    on("Body"); prof = [(.0, 1.0), (.5, 1.2), (1.2, 1.28), (1.9, 1.2), (2.4, 1.0)]
    for (a, r), (b, q) in zip(prof, prof[1:]): hull(ring(a, r, 12) + ring(b, q, 12), WOOD, .04, None, WOOD_L)
    for z, r in ((.3, 1.2), (2.02, 1.22)): hull(ring(z - .13, r, 12) + ring(z + .13, r, 12), IRON, .04, None, IRON_L)
    hull(ring(2.36, .8, 12) + ring(2.46, .8, 12), WOOD_D, .02); n = 9
    hull(ring(.86, 1.33, 18) + ring(1.24, 1.33, 18), rgb(92, 48, 32), .02, None, rgb(130, 72, 44))
    for i in range(n):
        m = R(0, 0, 360 / n * i + 20) @ T((0, 1.4, 0)); r = .19
        hull([(math.cos(math.tau * k / 7) * r, math.sin(math.tau * k / 7) * r, z) for k in range(7) for z in (.62, 1.4)], GOLD, .03, m, GOLD_L); hull([(math.cos(math.tau * k / 7) * r, math.sin(math.tau * k / 7) * r, 1.36) for k in range(7)] + [(math.cos(math.tau * k / 7) * .11, math.sin(math.tau * k / 7) * .11, 1.66) for k in range(7)] + [(0, 0, 1.8)], rgb(206, 92, 52), .02, m, rgb(255, 160, 104))
    for a, b in (((0, 0, 2.4), (.12, .05, 2.8)), ((.12, .05, 2.8), (.42, .1, 3.02))): hull([(x + d, y + e, z) for x, y, z in (a, b) for d, e in ((.09, 0), (-.09, 0), (0, .09), (0, -.09))], CREAM, .02)
    star(T((.52, .1, 3.12)), .52, HOT, HOTTER, .1); blob((.52, .1, 3.12), (.2, .2, .2), HOTTER, WHITE, None, 8, .02)


def Stillglass():
    """An hourglass whose sand has frozen on its way down."""
    on("Body"); I, IL = rgb(70, 160, 236), rgb(180, 236, 255); S1, SL = rgb(196, 206, 224), WHITE
    for z in (0, 2.84):
        hull(ring(z, 1.22, 10) + ring(z + .26, 1.22, 10), rgb(56, 70, 118), .05, None, rgb(110, 130, 190)); hull(ring(z + .07, 1.3, 10) + ring(z + .19, 1.3, 10), S1, .03, None, SL)
    hull(ring(.24, .86) + ring(.9, .84) + ring(1.5, .24), I, .05, None, IL); hull(ring(1.58, .24) + ring(2.2, .84) + ring(2.86, .86), I, .05, None, IL); hull(ring(1.42, .32) + ring(1.68, .32), S1, .03, None, SL)
    for i in range(3):
        m = R(0, 0, 120 * i + 60) @ T((0, 1.06, 0)); hull([(math.cos(math.tau * k / 6) * .13, math.sin(math.tau * k / 6) * .13, z) for k in range(6) for z in (.2, 2.9)], S1, .03, m, SL); blob((0, 0, 1.55), (.23, .23, .23), S1, SL, m, 7, .03)
    for i, (l, a) in enumerate(((.9, 0), (.55, 60), (.7, 130), (.5, 215), (.8, 290))): hull([(x, y, .0) for x, y in ((-.16, 0), (.16, 0), (0, .16), (0, -.16))] + [(0, 0, -l)], ICE_L, .01, R(0, 0, a) @ T((0, 1.2, .08)), WHITE)
    for q in range(3): m = T((0, .92, 2.16)) @ R(0, 60 * q, 0); hull([(x, y, z) for x in (-.06, .06) for z in (-.42, .42) for y in (-.1, .06)], WHITE, .01, m)


def Stoneheart():
    """The castle's own heart: stone, mended with gold, and still warm."""
    on("Body")
    for q in (-1, 1): hull([(q * x, y * k, z) for x, z, k in ((-.1, 2.36, .8), (.36, 2.9, .7), (.9, 2.92, .7), (1.36, 2.46, .8), (1.32, 1.86, .8), (.0, .36, .5), (-.1, 1.3, 1)) for y in (-.66, .66)], STONE, .14, None, STONE_L)
    for (x, z), (c, d) in (((-.2, 2.5), (.12, 2.0)), ((.12, 2.0), (-.26, 1.62)), ((-.26, 1.62), (.1, 1.2)), ((.1, 1.2), (0, .72)), ((-.26, 1.62), (-.86, 1.86)), ((.12, 2.0), (.8, 2.16))):
        ya, yb = (.68 if z > 1 else .56), (.68 if d > 1 else .5); hull([(u + e, y + f, w) for u, w, y in ((x, z, ya), (c, d, yb)) for e, w2 in ((-.07, 0), (.07, 0)) for f in (-.3, .05)] + [(u, y + f, w + .07) for u, w, y in ((x, z, ya), (c, d, yb)) for f in (-.3, .05)], GOLD_L, .01, None, WHITE)
    for i, (x, w) in enumerate(((-.72, .4), (0, .44), (.72, .4))): box((x, 0, 3.02 if x else 2.74), (w, 1.0, .5 if x else .4), STONE, .05, (0, 0, 0), STONE_L)
    for q in (-1, 1): hull([(q * x, y, z) for x, z in ((1.2, 1.5), (1.5, 1.56), (1.46, 2.2), (1.2, 2.2)) for y in (-.4, .4)], IRON, .05, None, IRON_L)


p.ALL = (Wyrmblood, ReapersDue, Doombell, EndlessPowder, Stillglass, Stoneheart)
if __name__ == "__main__": p.main()
