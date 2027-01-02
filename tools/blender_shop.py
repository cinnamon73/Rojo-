"""
What the shops sell, as little models for the pictures on their cards: potions, perks,
heaps of coins, the chest, the present and the lucky wheel. Same toolkit and the same
options as blender_pets.py, which does the packing and the pictures.

    blender -b --python tools/blender_shop.py -- [--only Dice,Gift] [--render DIR] [--wide 4] [--out DIR]
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blender_pets as p
from blender_pets import (T, R, V, rgb, hull, blob, cone, oval, box, bar, stack, flame, coin, clover, on,
                          WHITE, INK, CREAM, GOLD, GOLD_L, HOT, HOTTER, CYAN, ICE_L)

WOOD, WOOD_L, WOOD_D, IRON, IRON_L = rgb(150, 88, 46), rgb(196, 128, 70), rgb(96, 54, 34), rgb(92, 98, 120), rgb(150, 158, 182)
RED, RED_L, PURPLE, PURPLE_L = rgb(214, 44, 64), rgb(255, 104, 104), rgb(108, 50, 176), rgb(178, 108, 244)


def ring(z, r, n=12, sq=1): return [(math.cos(math.tau * (i + .5) / n) * r, math.sin(math.tau * (i + .5) / n) * r * sq, z) for i in range(n)]
def star(m, r, col, top, deep=.12):
    for q in range(5): hull([(x * r, y, z * r) for x, z in ((-.24, .3), (.24, .3), (0, 1), (0, -.05)) for y in (-deep, deep * (1 if 1 else 0))], col, .015, m @ R(0, 72 * q, 0), top)
    hull([(math.sin(math.tau * i / 5 + math.pi / 5) * r * .42, y, math.cos(math.tau * i / 5 + math.pi / 5) * r * .42) for i in range(5) for y in (-deep, deep)], col, .01, m, top)


def flask(col, light, band=GOLD):
    on("Body"); hull(ring(.14, .82) + ring(.42, 1.2) + ring(1.1, 1.32) + ring(1.7, 1.02) + ring(2.1, .5), col, .07, None, light)
    hull(ring(2.0, .5) + ring(2.72, .46), light, .03, None, WHITE); hull(ring(2.02, .58) + ring(2.24, .56), band, .03, None, GOLD_L); hull(ring(2.64, .6) + ring(2.86, .62), band, .04, None, GOLD_L)
    hull(ring(2.8, .4) + ring(3.26, .48), WOOD, .05, None, WOOD_L); hull(ring(.02, .96) + ring(.2, 1.0), band, .03, None, GOLD_L)
    for x, z, r in ((-.82, 1.62, .17), (-.98, 1.24, .11)): blob((x, .62, z), (r, .1, r * 1.5), WHITE, None, None, 7, .02)
def CoinPotion():
    flask(rgb(236, 142, 24), rgb(255, 206, 74)); coin(T((0, 1.3, 1.1)) @ R(4, 0, 0), .72, .12)
def LuckPotion():
    flask(rgb(30, 150, 72), rgb(120, 236, 112)); clover(T((0, 1.38, 1.12)) @ R(4, 8, 0), .74, rgb(150, 250, 120), WHITE)
def PetPotion():
    flask(rgb(206, 44, 92), rgb(255, 124, 140)); m = T((0, 1.3, .92)) @ R(4, 0, 0); oval(m, .48, .4, -.1, .13, CREAM, 10, .04)
    for x, z, r in ((-.52, .44, .19), (-.2, .7, .21), (.2, .7, .21), (.52, .44, .19)): oval(m @ T((x, 0, z)), r, r * 1.25, -.1, .12, CREAM, 8, .03)
def StarPotion():
    flask(rgb(40, 84, 214), rgb(110, 196, 255)); star(T((0, 1.34, 1.08)) @ R(4, 0, 0), .84, HOTTER, WHITE)


def LuckyEgg():
    """The pass for better eggs: a cream egg in gold bands, a big clover on its front."""
    on("Body"); E, EL = rgb(246, 236, 206), WHITE
    egg = [(0, .66), (.34, 1.06), (.9, 1.32), (1.5, 1.32), (2.1, 1.1), (2.66, .76), (3.06, .32)]
    for (a, r), (b, q) in zip(egg, egg[1:]): hull(ring(a, r, 14) + ring(b, q, 14), E, .03, None, EL)
    for a, b, r, q in ((.2, .46, 1.02, 1.18), (2.24, 2.46, 1.1, .98)): hull(ring(a, r, 14) + ring(b, q, 14), GOLD, .03, None, GOLD_L)
    clover(T((0, 1.42, 1.42)) @ R(4, 8, 0), .86, rgb(24, 176, 74), rgb(110, 240, 120)); oval(T((0, 1.58, 1.42)) @ R(4, 0, 0), .17, .17, -.06, .1, GOLD_L, 8, .02)
    for s in (-1, 1):
        for i, (l, up) in enumerate(((1.15, 40), (.95, 14), (.72, -12))): m = T((s * 1.16, -.2, 1.72 - i * .3)) @ R(0, -s * up, 0); hull([(s * x * l, y, z) for x, z in ((0, -.18), (0, .2), (.7, .26), (1, .1), (.72, -.14)) for y in (-.09, .09)], GOLD_L, .04, m, WHITE)
    for x, z, r in ((-1.1, 2.75, .2), (1.15, 2.9, .16)): hull([(x + a, y, z + b) for a, b in ((r, 0), (-r, 0), (0, r * 1.5), (0, -r * 1.5)) for y in (-.02, .02)] + [(x, y, z) for y in (-.1, .1)], HOTTER, .01, None, WHITE)


def WingHeart():
    on("Body")
    for s in (-1, 1): hull([(s * x, y * k, z) for x, z, k in ((-.1, 2.36, .8), (.36, 2.84, .7), (.84, 2.86, .7), (1.24, 2.46, .8), (1.22, 1.94, .8), (.0, .56, .5), (-.1, 1.3, 1)) for y in (-.56, .56)], RED, .16, None, RED_L)
    blob((-.62, .62, 2.38), (.22, .1, .17), WHITE, None, R(0, -20, 0) @ T((.6, 0, .1)), 8, .03)
    for s in (-1, 1):
        for i, (l, a) in enumerate(((1.5, 34), (1.26, 8), (.94, -18))): m = T((s * .98, -.22 - i * .06, 2.1 - i * .34)) @ R(0, -s * a, 0); hull([(s * x * l, y, z) for x, z in ((0, -.2), (0, .22), (.7, .3), (1, .1), (.72, -.16)) for y in (-.09, .09)], CREAM, .04, m, WHITE)


def WingBoot():
    B, BL = rgb(128, 72, 40), rgb(196, 124, 66)
    on("Body", (0, 0, 0)); m = R(0, 0, 62)
    hull([(x, y, z) for x in (-.48, .48) for y, z in ((-.72, .16), (1.4, .16), (1.56, .5), (1.2, .92), (.2, 1.2), (-.76, 1.2))], B, .12, m, BL); hull([(x, y, z) for x in (-.5, .5) for y, z in ((-.78, 1.0), (.36, 1.0), (.5, 2.5), (-.9, 2.5))], B, .1, m, BL)
    hull([(x, y, z) for x in (-.56, .56) for y, z in ((-.84, 0), (1.56, 0), (1.62, .22), (-.86, .22))], WOOD_D, .04, m); hull([(x, y, z) for x in (-.62, .62) for y, z in ((-1.02, 2.4), (.64, 2.4), (.66, 2.84), (-1.04, 2.84))], CREAM, .09, m, WHITE)
    box((0, 0, 0), (1.12, 1.62, .2), GOLD, .03, (0, 0, 0)) if 0 else hull([(x, y, z) for x in (-.55, .55) for y, z in ((-.84, 1.4), (.5, 1.4), (.52, 1.64), (-.86, 1.64))], GOLD, .03, m, GOLD_L)
    for i, (l, a) in enumerate(((1.7, 48), (1.4, 28), (1.04, 8))): hull([(.56 + y, -.34 - x * l, z) for x, z in ((0, -.18), (0, .22), (.7, .32), (1, .12), (.72, -.16)) for y in (0, .16)], CREAM, .04, m @ T((0, -.34, 1.86 - i * .32)) @ R(-a, 0, 0) @ T((0, .34, 0)), WHITE)


def Dice():
    on("Body")
    for c, rot, s, col, top in (((-.6, .1, .84), (0, 0, 24), .78, RED, RED_L), ((.7, -.35, 2.0), (28, 24, 40), .72, PURPLE, PURPLE_L)):
        m = T(c) @ R(*rot); hull([(a * s, b * s, d * s) for a in (-1, 1) for b in (-1, 1) for d in (-1, 1)], col, .16, m, top)
        for face, spots in ((m, ((0, 0), (-.5, .5), (.5, -.5), (.5, .5), (-.5, -.5))), (m @ R(0, 0, -90), ((-.42, .42), (.42, -.42), (0, 0))), (m @ R(0, 0, 90), ((-.42, .42), (.42, -.42))), (m @ R(90, 0, 0), ((0, 0),)), (m @ R(0, 0, 180), ((0, 0),))):
            for x, z in spots: oval(face @ T((x * s, s, z * s)), s * .19, s * .19, -.05, .025, WHITE, 9, .008)


def CoinBag():
    B, BL = rgb(168, 112, 62), rgb(222, 168, 104)
    on("Body"); hull(ring(.02, .96) + ring(.4, 1.36) + ring(1.0, 1.36) + ring(1.6, .94) + ring(1.98, .5), B, .1, None, BL); hull(ring(1.94, .5) + ring(2.12, .52), GOLD, .04, None, GOLD_L); hull(ring(2.08, .46) + ring(2.6, .86), B, .06, None, BL)
    coin(T((0, 1.32, .92)) @ R(8, 0, 0), .6, .1)
    for x, y, r, a in ((-1.2, .9, .44, 20), (1.14, 1.1, .42, -30)): coin(T((x, y, .14)) @ R(90, 0, a), r, .12)
def Backpack():
    B, BL, BD = rgb(46, 116, 122), rgb(98, 190, 184), rgb(26, 70, 82)
    on("Body"); hull([(x, y, z) for x in (-1.16, 1.16) for y, z in ((-.62, .1), (.62, .1), (.72, .5), (.6, 2.0), (.2, 2.5), (-.62, 2.5))], B, .2, None, BL)
    hull([(x, y, z) for x in (-1.24, 1.24) for y, z in ((-.7, 2.1), (-.62, 2.72), (.3, 2.72), (.82, 2.3), (.86, 1.56), (.6, 1.56))], WOOD, .12, None, WOOD_L)
    hull([(x, y, z) for x in (-.78, .78) for y, z in ((.5, .22), (1.06, .26), (1.08, 1.02), (.5, 1.16))], BD, .1, None, B); hull([(x, y, z) for x in (-.84, .84) for y, z in ((.5, .9), (1.16, .82), (1.1, 1.18), (.5, 1.26))], WOOD, .06, None, WOOD_L)
    for s in (-1, 1): hull([(s * .66 + a, y, z) for a in (-.13, .13) for y, z in ((.86, 2.2), (.96, 2.2), (.98, 1.26), (.8, 1.26))], WOOD_D, .02); box((s * .66, .98, 1.5), (.4, .12, .3), GOLD, .03, (0, 0, 0), GOLD_L); hull([(s * x, y, z) for x in (1.06, 1.5) for y, z in ((-.4, .2), (.42, .2), (.42, 1.1), (-.4, 1.2))], BD, .1, None, B)
    coin(T((0, 1.14, .62)), .24, .06, 10); hull([(math.cos(math.tau * i / 12) * .42, y, 3.0 + math.sin(math.tau * i / 12) * .42) for i in range(12) for y in (-1.3 + .6, -.7 + .5)], CREAM, .06, None, WHITE) if 0 else bar((-1.5, -.2, 3.0), (1.5, -.2, 3.0), .72, .72, rgb(214, 70, 74), .2, (0, 1, 0))
    for x in (-.7, .7): bar((x - .1, -.2, 3.0), (x + .1, -.2, 3.0), .8, .8, WOOD_D, .1, (0, 1, 0))
def heap(rows):
    for x, y, n, r in rows:
        for i in range(n): coin(T((x + math.sin(i * 2.3 + x) * .07, y + math.cos(i * 1.7) * .07, .16 + i * .29)) @ R(90, 0, i * 25), r, .12, 12)
def CoinPile():
    on("Body"); heap(((0, -.5, 7, .66), (-1.05, -.1, 5, .62), (1.05, -.2, 4, .64), (-.44, .8, 3, .6), (.62, .84, 2, .6))); coin(T((.62, 1.1, .92)) @ R(-22, 0, -10), .6, .11)
def chest(open_, full=True):
    on("Body"); box((0, 0, .72), (2.9, 1.9, 1.36), WOOD, .06, (0, 0, 0), WOOD_L, (1.04, 1.04))
    for x in (-1.28, 0, 1.28): box((x, 0, .72), (.3, 2.06, 1.42), GOLD, .04, (0, 0, 0), GOLD_L, (1.04, 1.04))
    for z in (.12, 1.32): box((0, 0, z), (3.08, 2.06, .22), GOLD, .04, (0, 0, 0), GOLD_L)
    blob((0, 1.08, 1.12), (.34, .14, .36), GOLD_L, WHITE, None, 8, .04); oval(T((0, 1.2, 1.12)), .09, .12, -.02, .04, INK, 8, .005)
    m = T((0, -.95, 1.42)) @ R(-open_, 0, 0) @ T((0, .95, 0)); arc = [(math.cos(math.pi * i / 7) * 1.0, .1 + math.sin(math.pi * i / 7) * .82) for i in range(8)]
    hull([(x, y, z) for x in (-1.5, 1.5) for y, z in arc], WOOD, .05, m, WOOD_L)
    for x in (-1.28, 0, 1.28): hull([(x + a, y * 1.05, z * 1.06 - .01) for a in (-.16, .16) for y, z in arc], GOLD, .04, m, GOLD_L)
    if open_:
        hull([(x, y, 1.44) for x in (-1.34, 1.34) for y in (-.8, .84)] + [(x, y, 1.84) for x in (-.7, .7) for y in (-.4, .3)], GOLD, .1, None, GOLD_L)
        for x, y, z, a, b, r in ((-.9, .42, 1.66, 66, 20, .36), (-.2, .56, 1.72, 60, -14, .4), (.62, .46, 1.7, 70, 30, .38), (.2, -.1, 1.98, 40, 10, .42), (-.6, -.16, 1.9, 58, -30, .38), (1.0, -.1, 1.72, 60, 0, .34)): coin(T((x, y, z)) @ R(a, 0, b), r, .08, 10)
        for x, y, z, c in ((-.98, .1, 1.98, RED), (.9, .3, 1.98, CYAN), (.42, .5, 2.0, rgb(80, 230, 130))): hull([(x + a * .2, y + b * .2, z) for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1))] + [(x, y, z + .26), (x, y, z - .22)], c, .015, None, WHITE)
def CoinChest(): chest(62)
def Treasure():
    chest(62); heap(((-1.9, .6, 4, .5), (1.94, .5, 5, .5), (-1.3, 1.44, 2, .5), (1.24, 1.5, 2, .5), (-2.0, -.5, 6, .5), (2.0, -.6, 3, .5))); coin(T((0, 1.62, .5)) @ R(-24, 0, 6), .5, .1)


def Gift():
    on("Body"); box((0, 0, .92), (2.4, 2.4, 1.72), PURPLE, .08, (0, 0, 0), PURPLE_L); box((0, 0, .92), (.52, 2.5, 1.78), GOLD, .04, (0, 0, 0), GOLD_L); box((0, 0, .92), (2.5, .52, 1.78), GOLD, .04, (0, 0, 0), GOLD_L)
    on("Lid", (0, 0, 1.8)); box((0, 0, 1.96), (2.72, 2.72, .5), PURPLE, .08, (0, 0, 0), PURPLE_L); box((0, 0, 1.97), (.56, 2.82, .56), GOLD, .04, (0, 0, 0), GOLD_L); box((0, 0, 1.97), (2.82, .56, .56), GOLD, .04, (0, 0, 0), GOLD_L)
    for s in (-1, 1):
        hull([(s * x, y * k, z) for x, z, k in ((.06, 2.4, .6), (.5, 3.0, 1), (1.08, 3.1, 1), (1.2, 2.66, 1), (.8, 2.3, .8)) for y in (-.32, .32)], GOLD, .09, None, GOLD_L); hull([(s * x, y, z) for x, z in ((.5, 2.6), (.6, 2.86), (.94, 2.9), (.98, 2.66)) for y in (-.36, .36)], rgb(190, 120, 30), .03)
    blob((0, 0, 2.46), (.28, .36, .28), GOLD_L, WHITE, None, 8, .05)


def Crown():
    on("Body"); n = 10; hull(ring(.5, 1.24, 20) + ring(.98, 1.3, 20), GOLD, .05, None, GOLD_L); hull(ring(.92, 1.16, 20) + ring(1.0, 1.18, 20), RED, .02)
    hull(ring(.9, 1.0, 16) + ring(1.66, .8, 16) + ring(1.9, .3, 16), RED, .1, None, RED_L)
    for i in range(n):
        a = math.tau * (i + .5) / n; m = R(0, 0, math.degrees(a)) @ T((0, 1.24, 0)); tall = 1.0 if i % 2 else .66
        hull([(x, y, z) for x, z in ((-.4, .92), (.4, .92), (0, .98 + tall)) for y in (-.1, .1)], GOLD, .03, m, GOLD_L); blob((0, .02, 1.06 + tall), (.15, .15, .15), GOLD_L if i % 2 else WHITE, WHITE, m, 7, .02)
        c = (RED, CYAN, rgb(80, 230, 130))[i % 3]; hull([(x, y, z) for x, y, z in ((-.17, .06, .74), (.17, .06, .74), (0, .06, .94), (0, .06, .54), (0, .2, .74))], c, .012, m, WHITE)


def Starter():
    """The bundle: a chest, the egg and two of the potions round it."""
    chest(62); f = T((-2.0, .5, 0))
    for x, y, col, light, s in ((-1.95, .75, rgb(236, 142, 24), rgb(255, 206, 74), .56), (2.0, .7, rgb(30, 150, 72), rgb(120, 236, 112), .56)):
        m = T((x, y, 0)) @ p.Matrix.Scale(s, 4); hull(ring(.14, .82) + ring(.42, 1.2) + ring(1.1, 1.32) + ring(1.7, 1.02) + ring(2.1, .5), col, .07, m, light); hull(ring(2.0, .5) + ring(2.72, .46), light, .03, m, WHITE); hull(ring(2.64, .6) + ring(2.86, .62), GOLD, .04, m, GOLD_L); hull(ring(2.8, .4) + ring(3.26, .48), WOOD, .05, m, WOOD_L)


def QuestScroll():
    """A rolled out scroll with three things on it, two ticked off, and a seal."""
    P, PL, PD = rgb(236, 206, 146), rgb(255, 236, 190), rgb(196, 152, 92)
    on("Body"); hull([(x, y, z) for x in (-1.12, 1.12) for y, z in ((-.12, .5), (.14, .5), (.2, 1.7), (.14, 2.9), (-.12, 2.9))], P, .05, None, PL)
    for z in (.42, 3.0):
        bar((-1.24, .04, z), (1.24, .04, z), .52, .52, P, .14, (0, 1, 0)); bar((-1.5, .04, z), (1.5, .04, z), .24, .24, WOOD, .05, (0, 1, 0))
        for s in (-1, 1): bar((s * 1.2, .04, z), (s * 1.32, .04, z), .6, .6, GOLD, .08, (0, 1, 0)); blob((s * 1.62, .04, z), (.2, .24, .24), GOLD, GOLD_L, None, 8, .04)
    for i, z in enumerate((2.42, 1.84, 1.26)):
        box((.7, .24, z), (.36, .1, .36), WOOD_D, .02); box((.7, .28, z), (.24, .08, .24), PL, .02)
        box((-.2, .24, z), (1.1, .08, .15), PD, .03)
        if i < 2:
            G = rgb(70, 205, 100); bar((.86, .36, z + .04), (.7, .36, z - .14), .12, .1, G, .02); bar((.72, .36, z - .14), (.38, .36, z + .28), .12, .1, G, .02)
    oval(T((-.62, .1, .86)), .36, .36, 0, .2, RED, 12, .04); star(T((-.62, .3, .86)) @ p.Matrix.Scale(.24, 4), 1, GOLD_L, WHITE)


SLICES = (RED, rgb(255, 196, 60), PURPLE, rgb(40, 170, 110), rgb(40, 110, 220), rgb(255, 130, 40), rgb(210, 60, 150), rgb(30, 160, 180), rgb(64, 40, 96))
def Wheel():
    """Nine slices going round clockwise from the top, seen from the front. ShopConfig.Wheel has the same order."""
    n = len(SLICES); c = T((0, 0, 2.6)); on("Disc", (0, 0, 2.6))
    for i, col in enumerate(SLICES):
        a0 = math.tau * (i - .5) / n; k = 5; pts = [(0, 0)] + [(math.sin(a0 + math.tau / n * j / k) * 2.3, math.cos(a0 + math.tau / n * j / k) * 2.3) for j in range(k + 1)]
        # Front is +y, and from there +x is on the left.
        hull([(-x, y, z) for x, z in pts for y in (-.16, .12)], col, .015, c)
    m = 36
    for i in range(m):
        a, b = math.tau * i / m, math.tau * (i + 1.02) / m; hull([(math.cos(q) * r, y, math.sin(q) * r) for q in (a, b) for r in (2.24, 2.6) for y in (-.26, .26)], GOLD, .02, c, GOLD_L)
    for i in range(n):
        a = math.tau * (i + .5) / n; blob((math.sin(a) * 2.42, .28, math.cos(a) * 2.42), (.13, .12, .13), WHITE, None, c, 7, .02)
    oval(c, .62, .62, -.2, .34, GOLD, 16, .05); oval(c, .44, .44, 0, .42, GOLD_L, 14, .03)
    on("Stand"); 
    for s in (-1, 1): bar((s * 1.7, -.5, .1), (s * .2, -.5, 2.7), .34, .3, WOOD, .05)
    box((0, -.4, .14), (4.2, 1.1, .28), WOOD, .06, (0, 0, 0), WOOD_L); hull([(x, y, z) for x, z in ((-.36, 5.62), (.36, 5.62), (.3, 5.3), (-.3, 5.3), (0, 4.78)) for y in (.1, .46)], RED, .05, None, RED_L); blob((0, .46, 5.42), (.13, .08, .13), WHITE, None, None, 8, .02)


def PetRevive():
    """The Revive Biscuit: a dog biscuit with a heart on it, golden wings and a halo."""
    on("Body"); D, DL, DD = rgb(222, 146, 66), rgb(255, 204, 122), rgb(150, 84, 40); m = T((0, 0, 1.5)) @ R(0, -24, 0)
    hull([(x, y, z) for x in (-1.0, 1.0) for z in (-.42, .42) for y in (-.3, .3)], D, .12, m, DL)
    for x in (-1, 1):
        for z in (-1, 1): blob((x * 1.16, 0, z * .42), (.52, .36, .5), D, DL, m, 10, .09)
    for x, z in ((-1.2, .5), (1.24, -.46), (1.18, .56), (-1.14, -.52), (-.72, .06), (.74, -.02)): oval(m @ T((x, .32, z)), .07, .07, -.06, .05, DD, 7, .01)
    for q in (-1, 1): hull([(q * x * .62, y, z * .62) for x, z in ((-.02, .5), (.3, .82), (.72, .8), (.98, .42), (.86, .0), (0, -.92)) for y in (.2, .46)], RED, .06, T((0, 0, 1.5)), RED_L)
    blob((-.28, .47, 1.8), (.12, .05, .1), WHITE, None, None, 7, .02)
    for s in (-1, 1):
        for i, (l, a) in enumerate(((1.35, 52), (1.2, 26), (.92, 0))): w = T((s * .5, -.3 - i * .05, 1.86 - i * .2)) @ R(0, -s * a, 0); hull([(s * x * l, y, z) for x, z in ((0, -.18), (0, .2), (.7, .28), (1, .1), (.72, -.15)) for y in (-.08, .08)], GOLD_L, .04, w, WHITE)
    h = T((0, 0, 3.08)) @ R(14, 0, 0)
    for i in range(12): a, b = [math.tau * k / 12 for k in (i, i + 1)]; hull([(math.cos(q) * r, math.sin(q) * r, z) for q in (a, b) for r in (.5, .68) for z in (-.07, .07)], HOTTER, .015, h, WHITE)


def LoginCalendar():
    """The page of the seven days."""
    on("Body"); W, G = rgb(244, 238, 250), rgb(196, 188, 220)
    hull([(x, y, z) for x in (-1.36, 1.36) for y in (-.3, .16) for z in (.1, 2.7)], G, .1, None, WHITE); hull([(x, y, z) for x in (-1.36, 1.36) for y in (-.2, .26) for z in (.18, 2.66)], W, .08, None, WHITE)
    hull([(x, y, z) for x in (-1.4, 1.4) for y in (-.32, .32) for z in (2.1, 2.86)], rgb(66, 92, 232), .1, None, rgb(130, 176, 255))
    for x in (-.74, .74):
        blob((x, .34, 2.52), (.13, .06, .13), INK, None, None, 8, .01)
        for i in range(8): a, b = [math.radians(-40 + 235 * k / 8) for k in (i, i + 1)]; hull([(x + e, .05 + math.cos(q) * r, 2.74 + math.sin(q) * r) for q in (a, b) for r in (.27, .39) for e in (-.07, .07)], GOLD, .015, None, GOLD_L)
    for i in range(6):
        x, z = -.84 + (i % 3) * .84, 1.72 - i // 3 * .52; hull([(x + a, y, z + b) for a in (-.28, .28) for b in (-.18, .18) for y in (.2, .36)], rgb(74, 206, 122), .04, None, rgb(160, 250, 170))
    star(T((0, .42, .68)) @ R(0, 8, 0), .62, GOLD, GOLD_L, .14); star(T((0, .56, .68)) @ R(0, 8, 0), .4, HOTTER, WHITE, .08)


def wings(x, z, k, col, top, y=0):
    for s in (-1, 1):
        for i, (l, up) in enumerate(((3.0, 34), (2.7, 14), (2.2, -6), (1.6, -26))):
            m = T((s * x, y - .1 - i * .07, z - i * .42 * k)) @ R(0, -s * up, 0)
            hull([(s * a * l * k, y, b * k) for a, b in ((0, -.26), (0, .3), (.66, .42), (1, .16), (.76, -.2)) for y in (-.12, .12)], col, .05, m, top)
def laurel(r, z, col, top):
    for s in (-1, 1):
        for i in range(8):
            a = math.radians(-78 + i * 17); at = (s * math.cos(a) * r, .1, z + math.sin(a) * r)
            for turn in (-34, 34): m = T(at) @ R(0, -s * math.degrees(a) + s * turn, 0); hull([(x, y, h) for x, h in ((0, 0), (-.17, .34), (.17, .34), (0, .78)) for y in (-.06, .06)], col, .02, m, top)
def plate(m, pts, k, y0, y1, col, top, bev=.05): hull([(x * k, y, z * k) for x, z in pts for y in (y0, y1)], col, bev, m, top)
SHIELD = ((-1, .8), (-.5, .92), (0, 1.02), (.5, .92), (1, .8), (.96, .0), (.62, -.62), (0, -1.1), (-.62, -.62), (-.96, 0))

def BoardWave():
    """On the roof of the board for waves: a winged shield with the castle on it."""
    on("Body"); O = T((0, 0, 2.5)); VI, VL = rgb(86, 48, 196), rgb(140, 96, 255)
    wings(1.7, 3.1, 1.15, GOLD, GOLD_L); plate(O, SHIELD, 2.25, -.3, .2, GOLD, GOLD_L, .08); plate(O, SHIELD, 1.9, .1, .36, VI, VL, .05)
    for x, w, h in ((-.92, .5, 1.5), (.92, .5, 1.5), (0, .72, 2.1)):
        box((x, .46, 1.75 + h / 2), (w, .4, h), CREAM, .04, (0, 0, 0), WHITE)
        for k in (-1, 0, 1): box((x + k * w * .4, .46, 1.75 + h + .12), (w * .26, .44, .3), CREAM, .02, (0, 0, 0), WHITE)
    box((0, .44, 2.2), (2.1, .34, .9), CREAM, .04, (0, 0, 0), WHITE); hull([(x, y, z) for x, z in ((-.28, 1.76), (.28, 1.76), (.28, 2.3), (0, 2.6), (-.28, 2.3)) for y in (.5, .72)], VI, .02)
    hull([(x, y, z) for x, z in ((0, 4.55), (0, 5.15), (.75, 4.86)) for y in (.4, .5)], RED, .02, None, RED_L); bar((0, .45, 4.0), (0, .45, 5.25), .09, .09, GOLD, .01)
    box((0, -.1, .1), (3.4, .9, .4), GOLD, .08, (0, 0, 0), GOLD_L)

def BoardKills():
    """On the roof of the board for kills: a grinning skull before two crossed swords."""
    on("Body"); B, BL, D = rgb(236, 226, 202), WHITE, rgb(48, 14, 28)
    for s in (-1, 1):
        m = T((0, -.35 - .1 * s, 2.3)) @ R(0, s * 48, 0)
        hull([(x, y, z) for x, y, z in ((-.36, 0, -1.6), (.36, 0, -1.6), (0, .12, -1.6), (0, -.12, -1.6), (-.34, 0, 3.0), (.34, 0, 3.0), (0, .12, 3.0), (0, -.12, 3.0), (0, 0, 3.9))], IRON_L, .02, m, WHITE)
        box((0, 0, -1.7), (1.7, .4, .3), GOLD, .06, (0, 0, 0), GOLD_L, None) if False else hull([(x, y, z) for x in (-.85, .85) for y in (-.18, .18) for z in (-1.85, -1.55)], GOLD, .06, m, GOLD_L)
        hull([(x, y, z) for x in (-.14, .14) for y in (-.14, .14) for z in (-2.7, -1.8)], RED, .05, m, RED_L); blob((0, 0, -2.85), (.26, .26, .26), GOLD, GOLD_L, m, 8, .03)
    laurel(2.05, 2.5, GOLD, GOLD_L); blob((0, .2, 2.8), (1.5, 1.1, 1.36), B, BL, None, 14, .08); hull([(x, y, z) for x, z in ((-.82, 1.95), (.82, 1.95), (.68, 1.05), (-.68, 1.05)) for y in (-.2, 1.0)], B, .12, None, BL)
    for s in (-1, 1): blob((s * .58, 1.12, 2.6), (.4, .22, .44), D, None, R(0, 0, 0), 10, .03); blob((s * .58, 1.3, 2.58), (.17, .1, .19), rgb(255, 60, 50), rgb(255, 170, 90), None, 8, .02)
    hull([(x, y, z) for x, z in ((-.16, 2.0), (.16, 2.0), (0, 2.36)) for y in (1.0, 1.24)], D, .02)
    for x in (-.44, -.15, .15, .44): box((x, 1.02, 1.5), (.08, .12, .56), D, .01)
    box((0, -.1, .1), (3.4, .9, .4), GOLD, .08, (0, 0, 0), GOLD_L)

def BoardYou():
    """On the roof of your own board: a star in a laurel, with wings."""
    on("Body"); O = T((0, 0, 2.25)); E, EL = rgb(16, 140, 132), rgb(70, 220, 200)
    wings(1.6, 2.65, 1.1, GOLD, GOLD_L); oval(O, 2.0, 2.0, -.3, .16, GOLD, 24, .08); oval(O, 1.68, 1.68, .1, .34, E, 24, .04); oval(O, 1.5, 1.5, .3, .38, EL, 24, .02)
    p.star(T((0, .36, 2.27)), 1.5, HOTTER, WHITE, .5); box((0, -.1, .1), (3.4, .9, .4), GOLD, .08, (0, 0, 0), GOLD_L)

def Pedestal():
    """What the best player there is stands on. Its top is flat, 3 high and 5 across."""
    on("Body"); ST, SL, SD = rgb(126, 118, 150), rgb(178, 170, 204), rgb(84, 78, 108); n = 8
    for a, b, r, q, c, t in ((0, .5, 3.7, 3.6, SD, ST), (.5, .95, 3.15, 3.05, ST, SL), (.95, 2.3, 2.45, 2.3, ST, SL), (2.45, 3.0, 2.85, 2.8, ST, SL)): hull(ring(a, r, n) + ring(b, q, n), c, .1, None, t)
    for z, r in ((.98, 2.72), (2.34, 2.66)): hull(ring(z, r, n) + ring(z + .2, r, n), GOLD, .04, None, GOLD_L)
    for i in range(n): a = 360 / n * i; m = R(0, 0, a); blob((0, 2.62, 2.74), (.17, .12, .17), RED if i % 2 else CYAN, WHITE, m, 7, .02)
    box((0, 2.3, 1.66), (1.7, .24, .84), GOLD, .05, (0, 0, 0), GOLD_L); star(T((0, 2.46, 1.66)), .4, WHITE, WHITE, .06)


def DonorStand():
    """Three steps for the three who have given the most, before a hanging in a gold frame.
    Second stands at x 6.5 and third at x -6.5; LobbyConfig.Donors has the heights."""
    on("Body"); ST, SL, SD = rgb(74, 68, 100), rgb(112, 104, 142), rgb(48, 44, 68); E, EL, ED = rgb(6, 56, 44), rgb(12, 84, 62), rgb(4, 34, 30)
    slab = lambda x, w, d, z0, z1, c, t, b=.1, y=0: hull([(x + a * (w / 2 - q), y + e * (d / 2 - q), z) for a in (-1, 1) for e in (-1, 1) for z, q in ((z0, 0), (z1, .12))], c, b, None, t)
    slab(0, 23.4, 9.6, -.4, .5, SD, ST, .14, -.5); slab(0, 21.4, 8.2, .5, 1.0, ST, SL, .12, -.5)
    for x, top, col, lit in ((0, 4.6, GOLD, GOLD_L), (6.5, 3.4, rgb(128, 138, 164), rgb(176, 188, 214)), (-6.5, 2.6, rgb(190, 104, 54), rgb(240, 160, 104))):
        slab(x, 6.1, 5.8, .9, top - .5, ST, SL); slab(x, 6.5, 6.3, top - .5, top, ST, SL, .1); slab(x, 6.36, 6.1, top - .72, top - .46, col, lit, .05); slab(x, 6.36, 6.1, .98, 1.22, col, lit, .05)
        h = top - 1.75; z = 1.22 + (top - 1.94) / 2; box((x, 2.98, z), (h * 1.2 + .3, .2, h), col, .06, (0, 0, 0), lit); k = h * .36
        seg = {"t": ((-1, 1), (1, 1)), "m": ((-1, 0), (1, 0)), "b": ((-1, -1), (1, -1)), "r": ((-1, 1), (-1, 0)), "R": ((-1, 0), (-1, -1)), "L": ((1, 0), (1, -1)), "c": ((0, 1), (0, -1)), "f": ((0, 1), (.6, .55)), "u": ((-.6, -1), (.6, -1))}
        for s in {0: "cfu", 6.5: "trmLb", -6.5: "trmRb"}[x]:
            (a, b), (c, d) = seg[s]; dx, dz = (c - a), (d - b); n = math.hypot(dx, dz) * k / 2 + k * .16; m = T((x + (a + c) / 2 * k * .62, 3.14, z + (b + d) / 2 * k)); w = k * .16
            if s in "tmbu": hull([(p1 * (abs(dx) * k * .31 + w), q, r * w) for p1 in (-1, 1) for q in (-.1, .1) for r in (-1, 1)], INK, .015, m)
            else: hull([(e + f * w, q, g) for e, g in ((-dx * k * .31, -dz * k / 2 - w * (1 if dz > 0 else -1)), (dx * k * .31, dz * k / 2 + w * (1 if dz > 0 else -1))) for f in (-1, 1) for q in (-.1, .1)], INK, .015, m)
    n = 18
    for i in range(n):
        a, b = -9.6 + 19.2 * i / n, -9.6 + 19.2 * (i + 1) / n; ya, yb = (-3.3, -3.75) if i % 2 else (-3.75, -3.3)
        hull([(x, y + o, z) for x, y in ((a, ya), (b, yb)) for o in (0, -.2) for z in (1.6, 19.4)], E, .02, None, EL); hull([(x, y + o, z) for x, y in ((a, ya), (b, yb)) for o in (.05, -.25) for z in (1.3, 1.9)], GOLD, .02, None, GOLD_L)
    for s in (-1, 1):
        box((s * 10.2, -3.5, 10.4), (1.1, 1.2, 20.0), WOOD, .1, (0, 0, 0), WOOD_L)
        for z in (1.4, 7.1, 12.9, 18.6): box((s * 10.2, -3.5, z), (1.36, 1.46, .5), GOLD, .07, (0, 0, 0), GOLD_L)
        blob((s * 10.2, -3.5, 21.2), (.72, .72, .72), GOLD, GOLD_L, None, 10, .05); blob((s * 10.2, -2.6, 12.9), (.3, .24, .3), CYAN, WHITE, None, 8, .02)
    box((0, -3.5, 19.8), (22.4, 1.3, 1.0), WOOD, .12, (0, 0, 0), WOOD_L)
    box((0, -2.7, 19.2), (15.6, .5, 3.7), GOLD, .12, (0, 0, 0), GOLD_L); box((0, -2.5, 19.2), (14.8, .4, 3.0), ED, .06, (0, 0, 0), E)
    q = T((0, -3.2, 23.4)); wings(1.2, 23.9, 1.25, GOLD, GOLD_L, -3.3) # in the rim behind the gem
    for r0, y0, c, t in ((2.15, .1, GOLD, GOLD_L), (1.8, .42, rgb(20, 176, 110), rgb(120, 255, 180))): hull([(math.cos(math.tau * i / 8 + math.pi / 8) * r0 * j, y, math.sin(math.tau * i / 8 + math.pi / 8) * r0 * j) for i in range(8) for y, j in ((-.4, 1), (y0, 1), (y0 + .5, .62))], c, .04, q, t)

p.ALL = (PetRevive, LoginCalendar, DonorStand, BoardWave, BoardKills, BoardYou, Pedestal, CoinPotion, LuckyEgg, LuckPotion, PetPotion, StarPotion, WingHeart, WingBoot, Dice, Backpack, CoinBag, CoinPile, CoinChest, Treasure, Gift, Crown, Starter, Wheel, QuestScroll)
if __name__ == "__main__": p.main()
