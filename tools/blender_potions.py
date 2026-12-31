"""
The four health potions. Same toolkit and options as blender_shop.py. Each is in pieces, because
you see them drunk: Body the metal, Glass (made see-through in Studio), Liquid, which sinks as it
goes down, and Cork, which comes out.

    blender -b --python tools/blender_potions.py -- [--only Mossbrew] [--render DIR] [--wide 4] [--out DIR]
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blender_shop as s
from blender_shop import (p, T, R, V, rgb, hull, blob, cone, oval, box, bar, stack, flame, coin, on, ring, star,
                          WHITE, INK, CREAM, GOLD, GOLD_L, HOT, HOTTER, CYAN, ICE_L, WOOD, WOOD_L, WOOD_D, IRON, IRON_L, RED, RED_L)

GLASS, GLASS_L = rgb(196, 224, 232), WHITE
ROPE, ROPE_L = rgb(176, 138, 84), rgb(224, 190, 130)


def bottle(prof, col, light, n=12, thick=.13, fill=1.0):
    """`prof` is (height, radius) from the bottom up. The liquid is the same shape, a little smaller."""
    on("Glass")
    for (a, r), (b, q) in zip(prof, prof[1:]): hull(ring(a, r, n) + ring(b, q, n), GLASS, .02, None, GLASS_L)
    on("Liquid"); top = prof[-1][0] * fill
    for (a, r), (b, q) in zip(prof, prof[1:]):
        if a >= top: break
        if b > top: q = r + (q - r) * (top - a) / (b - a); b = top
        hull(ring(a + (thick if a == prof[0][0] else 0), max(r - thick, .05), n) + ring(b, max(q - thick, .05), n), col, .02, None, light)


def cork(z, r, tall=.5):
    on("Cork"); hull(ring(z - .22, r * .82, 9) + ring(z + tall, r * 1.12, 9), WOOD, .05, None, WOOD_L)


def leaf(m, w, l, col, top): hull([(x * w, y, z * l) for x, z in ((0, 0), (.5, .4), (0, 1), (-.5, .4)) for y in (-.05, .07)], col, .02, m, top)
def heart(m, r, col, top):
    for q in (-1, 1): hull([(q * x * r, y, z * r) for x, z in ((-.02, .5), (.3, .82), (.72, .8), (.98, .42), (.86, .0), (0, -.92)) for y in (-.12, .12)], col, .03, m, top)


def Mossbrew():
    """A round little jar tied up with cord, moss and a leaf."""
    G, GL = rgb(70, 178, 58), rgb(178, 246, 112); M, ML = rgb(52, 104, 48), rgb(112, 170, 74)
    bottle([(.1, .72), (.42, 1.1), (1.05, 1.24), (1.62, 1.0), (1.98, .56), (2.36, .54)], G, GL, fill=.7)
    on("Body"); hull(ring(2.28, .66) + ring(2.5, .68), ROPE, .04, None, ROPE_L)
    for z in (1.92, 2.06): hull(ring(z - .07, .7) + ring(z + .07, .7), ROPE, .04, None, ROPE_L)
    hull(ring(0, .84) + ring(.24, .98), M, .06, None, ML)
    for a in range(0, 360, 60): blob((math.cos(math.radians(a)) * .86, math.sin(math.radians(a)) * .86, .2), (.28, .28, .2), M, ML, None, 7, .04)
    for q in (-1, 1): leaf(T((0, .74, 1.96)) @ R(24, 0, 0) @ R(0, 180 + q * 38, 0), .44, .8, M if q < 0 else rgb(72, 140, 56), GL)
    blob((0, .8, 1.98), (.17, .14, .17), RED, RED_L, None, 7, .03); cork(2.44, .5)


def Hearthbrew():
    """A stout amber bottle in iron, with a flame stamped on it."""
    A, AL = rgb(240, 124, 22), rgb(255, 208, 84)
    bottle([(.12, 1.02), (.3, 1.12), (1.5, 1.12), (1.9, .84), (2.12, .48), (2.72, .46)], A, AL, 8, fill=.68)
    on("Body")
    for z, r in ((.2, 1.2), (1.5, 1.2)): hull(ring(z - .13, r, 8) + ring(z + .13, r, 8), IRON, .04, None, IRON_L)
    hull(ring(0, 1.0, 8) + ring(.12, 1.14, 8), IRON, .03, None, IRON_L); hull(ring(2.6, .58, 8) + ring(2.84, .6, 8), IRON, .04, None, IRON_L)
    for i in range(4): hull([(x, y, z) for x in (-.11, .11) for y in (1.02, 1.17) for z in (.2, 1.5)], IRON, .03, R(0, 0, 90 * i + 45), IRON_L)
    hull([(math.cos(math.tau * i / 10) * .5, y, .86 + math.sin(math.tau * i / 10) * .5) for i in range(10) for y in (.98, 1.16)], rgb(70, 40, 40), .03, None, IRON_L)
    m = T((0, 1.2, .64)); hull([(x, y, z) for x, z in ((-.26, .0), (.26, .0), (.33, .24), (.0, .66), (-.33, .24)) for y in (-.06, .06)], HOT, .02, m, HOTTER); hull([(x, y, z) for x, z in ((-.13, .02), (.13, .02), (.0, .38)) for y in (0, .1)], HOTTER, .01, m, WHITE)
    cork(2.78, .44)


def Kingsblood():
    """A tall faceted bottle of deep red in gold, with a crown for a collar."""
    B, BL = rgb(196, 16, 48), rgb(255, 86, 92)
    bottle([(.3, .5), (.62, 1.02), (1.36, 1.2), (2.02, .82), (2.3, .42), (2.96, .4)], B, BL, 6, fill=.74)
    on("Body"); hull(ring(0, .92, 6) + ring(.16, .86, 6), GOLD, .04, None, GOLD_L); hull(ring(.12, .4, 6) + ring(.4, .62, 6), GOLD, .03, None, GOLD_L)
    hull(ring(2.18, .56, 10) + ring(2.36, .6, 10), GOLD, .03, None, GOLD_L)
    for i in range(6):
        m = R(0, 0, 60 * i + 30); hull([(x, y, z) for x, z in ((-.24, 2.34), (.24, 2.34), (0, 2.8)) for y in (.5, .62)], GOLD, .02, m, GOLD_L); blob((0, .58, 2.84), (.09, .09, .09), RED if i % 2 else CYAN, WHITE, m, 6, .01)
        hull([(x, y, z) for x, (y, z) in [(x, q) for x in (-.05, .05) for q in ((.92, .62), (1.02, .62), (1.12, 1.36), (1.02, 1.36))]], GOLD, .01, R(0, 0, 60 * i + 60) @ T((0, .14, 0)), GOLD_L)
    heart(T((0, 1.12, 1.24)), .42, GOLD, GOLD_L); hull(ring(2.88, .5, 10) + ring(3.06, .52, 10), GOLD, .03, None, GOLD_L)
    on("Cork"); hull(ring(2.8, .32, 6) + ring(3.16, .4, 6), GOLD, .03, None, GOLD_L); hull([(math.cos(math.tau * i / 6) * .34, math.sin(math.tau * i / 6) * .34, 3.32) for i in range(6)] + [(0, 0, 3.12), (0, 0, 3.72)], RED, .03, None, RED_L)


def PhoenixDraught():
    """Living fire in a teardrop, held by two golden wings."""
    F, FL = rgb(255, 98, 20), rgb(255, 232, 110)
    bottle([(.32, .42), (.6, .92), (1.1, 1.2), (1.66, 1.04), (2.2, .58), (2.56, .36), (3.0, .36)], F, FL, 14, fill=.78)
    on("Body"); hull(ring(0, .9) + ring(.2, .8), GOLD, .05, None, GOLD_L); hull(ring(.16, .4) + ring(.48, .66), GOLD, .04, None, GOLD_L)
    for q in (-1, 1):
        for i, (a, l, w) in enumerate(((58, 1.1, .34), (36, 1.55, .36), (14, 1.9, .34))):
            hull([(q * x * w, y, z * l) for x, z in ((-.5, 0), (.5, 0), (.62, .62), (.1, 1), (-.4, .55)) for y in (-.07 - .03 * i, .07 + .03 * i)], GOLD if i != 1 else rgb(255, 150, 40), .03, T((q * .84, .0, .74 + .1 * i)) @ R(0, q * a, 0), GOLD_L if i != 1 else HOTTER)
    hull(ring(2.44, .5) + ring(2.62, .5), GOLD, .03, None, GOLD_L); hull(ring(2.9, .46) + ring(3.08, .48), GOLD, .03, None, GOLD_L)
    star(T((0, 1.16, 1.14)), .5, HOTTER, WHITE, .1)
    on("Cork"); hull(ring(2.8, .28) + ring(3.18, .36), GOLD, .03, None, GOLD_L); flame((0, 0, 3.12), .8, .32); blob((0, 0, 3.2), (.3, .3, .16), HOT, HOTTER, None, 8, .03)


p.ALL = (Mossbrew, Hearthbrew, Kingsblood, PhoenixDraught)
if __name__ == "__main__": p.main()
