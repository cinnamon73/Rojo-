"""
The people of the town, built in Blender with the goblin's toolkit.

    blender -b --python tools/blender_villagers.py -- [--render DIR] [--out DIR]

Same axes and pipeline as blender_goblin.py. Four people stand in a row (SPOT): Farmer,
Mum, Dad and Kid. --only Merchant makes the shopkeeper of the lobby island instead. Each is a Body, a Head, two arms and two legs in one piece each,
every bone starting with their name. The farmer's Fork turns in his right hand.
"""
import bpy, math, sys, os, traceback
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blender_goblin as g
from blender_goblin import R, hull, box, bar, stack, disc, V, rgb
from mathutils import Matrix

SKIN, SKIN_L, BLUSH = rgb(232, 168, 124), rgb(250, 198, 156), rgb(224, 130, 104)
WHITE, DARK, TOOTH = rgb(250, 246, 236), rgb(36, 28, 32), rgb(244, 234, 208)
STRAW, STRAW_L, STRAW_D = rgb(222, 176, 88), rgb(246, 210, 124), rgb(170, 122, 54)
DENIM, DENIM_L, DENIM_D = rgb(62, 92, 146), rgb(88, 122, 178), rgb(42, 62, 104)
RED, RED_L, CREAM, CREAM_D = rgb(188, 52, 40), rgb(222, 86, 60), rgb(240, 226, 196), rgb(206, 186, 148)
GREY, GREY_L = rgb(206, 200, 192), rgb(240, 236, 228)
AUBURN, AUBURN_L, BROWN, BROWN_L, GINGER, GINGER_L = rgb(150, 66, 34), rgb(190, 92, 46), rgb(82, 52, 36), rgb(116, 76, 50), rgb(218, 112, 40), rgb(246, 152, 66)
GREEN, GREEN_L, TEAL, TEAL_L, GOLD, GOLD_L = rgb(70, 124, 84), rgb(98, 158, 106), rgb(46, 112, 124), rgb(72, 146, 154), rgb(230, 172, 62), rgb(250, 204, 98)
LEATHER, LEATHER_D, BOOT, SOLE, BRASS = rgb(136, 82, 48), rgb(90, 54, 38), rgb(98, 60, 42), rgb(54, 36, 32), rgb(236, 172, 60)
WOOD, WOOD_L, IRON, IRON_L = rgb(150, 96, 54), rgb(184, 126, 74), rgb(92, 96, 116), rgb(140, 146, 170)
PURPLE, PURPLE_L = rgb(98, 50, 150), rgb(140, 84, 196)
CARROT, LEAF, PATCH = rgb(240, 124, 40), rgb(94, 158, 62), rgb(196, 148, 72)

SPOT = {"Farmer": (-4.6, 1.0), "Mum": (-1.3, .96), "Dad": (1.9, 1.02), "Kid": (4.7, .7)}       # where they stand, and how big
JOINTS = {"Body": ("Root", (0, 0, 1.7)), "Head": ("Body", (0, 0, 3.42)), "ArmL": ("Body", (-.98, 0, 3.08)), "ArmR": ("Body", (.98, 0, 3.08)), "LegL": ("Body", (-.44, 0, 1.7)), "LegR": ("Body", (.44, 0, 1.7))}
J = {}
who = ""
FORK = (1.24, .1, 1.72)


def on(part): g.on(who + part, Matrix.Translation((SPOT[who][0], 0, 0)) @ Matrix.Scale(SPOT[who][1], 4))


def legs(cloth, cloth_l, boot=BOOT, bare=False):
    for s, n in ((-1, "LegL"), (1, "LegR")):
        on(n); x = s * .44
        bar((x, 0, 1.78), (x, 0, .62), .68, .72, cloth, .06, (0, 1, 0), .58, .6)
        stack([(.34, .33, .34, -.34, .08), (.84, .36, .37, -.37, .1)], boot, .04, Matrix.Translation((x, 0, 0)), None); stack([(.74, .41, .42, -.42, .1), (.94, .42, .43, -.43, .1)], cloth_l, .035, Matrix.Translation((x, 0, 0)))
        hull([(x + a * .33, y, z) for a in (-1, 1) for y, z in ((-.38, .1), (-.38, .46), (.72, .1), (.68, .3), (.3, .48))], boot, .06, None, LEATHER); box((x, .17, .06), (.72, 1.16, .12), SOLE, .025)


def arms(sleeve, sleeve_l, cuff, rolled=.55):
    for s, n in ((-1, "ArmL"), (1, "ArmR")):
        on(n); a, h = V((s * .98, 0, 3.08)), V((s * 1.24, .06, 1.92)); m = a.lerp(h, rolled)
        bar(a + V((-s * .02, 0, .14)), m, .56, .62, sleeve, .07, (0, 1, 0), .6, .64); bar(a.lerp(h, rolled - .08), a.lerp(h, rolled + .08), .7, .74, cuff, .04, (0, 1, 0))
        bar(m, h, .42, .44, SKIN, .06, (0, 1, 0)); box(h + V((s * .02, .04, -.16)), (.46, .52, .48), SKIN, .08, (0, s * -8, 0), SKIN_L)
        for i in range(3): box(h + V((s * .1, .22 - i * .17, -.34)), (.34, .15, .26), SKIN, .045, (0, s * 10, 0), SKIN_L)
        box(h + V((-s * .18, .22, -.12)), (.18, .22, .32), SKIN, .05, (20, 0, 0))


def face(brow, wide=(1, 1), look=(0, 0), brow_tilt=8, lift=0, blush=True):
    """A head with a face. `wide` is how big each eye is, `look` where the pupils sit."""
    on("Head")
    stack([(3.36, .62, .5, -.5, .2), (3.62, .92, .8, -.72, .32), (4.2, 1.0, .86, -.84, .36), (4.78, .94, .74, -.82, .34), (5.06, .62, .44, -.54, .24)], SKIN, .06, top=SKIN_L)
    for i, s in enumerate((-1, 1)):
        k = wide[i]; e = Matrix.Translation((s * .4, .83, 4.3)) @ R(3, 0, s * -9)
        hull([(math.cos(math.tau * (n + .5) / 8) * r * k, y, math.sin(math.tau * (n + .5) / 8) * r * k * 1.12) for n in range(8) for y, r in ((-.1, .272), (.03, .256))], DARK, .01, e)
        hull([(math.cos(math.tau * (n + .5) / 8) * r * k, y, math.sin(math.tau * (n + .5) / 8) * r * k * 1.12) for n in range(8) for y, r in ((-.08, .25), (.06, .225))], WHITE, .012, e)
        p = e @ Matrix.Translation((look[0] * .1, .07, look[1] * .1)); hull([(math.cos(math.tau * (n + .5) / 6) * .115, y, math.sin(math.tau * (n + .5) / 6) * .13) for n in range(6) for y in (-.03, .025)], DARK, .01, p); box((.045, .03, .05), (.06, .03, .06), WHITE, 0) if False else hull([(x, y, z) for x in (.02, .08) for y in (0, .04) for z in (.02, .08)], WHITE, 0, p)
        box((s * .42, .92, 4.72 + lift + (k - 1) * .3), (.56, .2, .17), brow, .04, (0, s * brow_tilt, s * -10))
        if blush: hull([(s * x, y, z) for x, z in ((.52, 3.92), (.76, 3.92), (.5, 4.0), (.78, 4.0), (.6, 4.05)) for y in (.7, .84)], BLUSH, .02)
        box((s * 1.02, -.02, 4.2), (.2, .34, .44), SKIN, .06, (0, 0, s * -14), SKIN_L)
    hull([(x, y, z) for x, y, z in ((-.12, .8, 4.36), (.12, .8, 4.36), (-.2, .8, 3.98), (.2, .8, 3.98), (-.17, 1.1, 4.02), (.17, 1.1, 4.02), (0, 1.14, 4.12))], SKIN, .045, top=SKIN_L)


def mouth(w, h, z=3.74, teeth=True):
    hull([(a * x, y, z + b) for a in (-1, 1) for x, b in ((w, h * .5), (w * .7, -h * .5)) for y in (.6, .9)], DARK, .02)
    if teeth: hull([(a * w * .7, y, z + b) for a in (-1, 1) for b in (h * .1, h * .44) for y in (.7, .925)], TOOTH, .012)


def tuft(x, y, z, r, tx, ty, tz, col, top=None): hull([(x + a * r, y + b * r, z + c * r * .5) for a, b, c in ((-1, 0, 0), (0, 1, 0), (1, 0, 0), (0, -1, 0), (0, 0, 1))] + [(x + tx, y + ty, z + tz)], col, .02, None, top)


def farmer():
    global who; who = "Farmer"
    legs(DENIM, DENIM_L); on("LegL"); box((-.44, .37, 1.3), (.42, .1, .4), PATCH, .02, (0, 8, 0)); on("LegR"); box((.44, -.38, 1.2), (.4, .1, .36), RED, .02, (0, -10, 0))
    on("Body")
    stack([(1.52, .84, .62, -.6, .24), (2.0, 1.02, .8, -.68, .3), (2.5, 1.0, .8, -.64, .3), (3.1, .92, .56, -.58, .28), (3.4, .54, .4, -.42, .18)], RED, .055, top=RED_L)
    for z in (2.72, 3.04): stack([(z, .985 - (z - 2.72) * .12, .75 - (z - 2.72) * .3, -.645, .3), (z + .09, .97 - (z - 2.72) * .12, .72 - (z - 2.72) * .3, -.64, .3)], CREAM, .01)
    stack([(1.46, .9, .68, -.66, .26), (2.02, 1.08, .86, -.74, .32), (2.34, 1.07, .87, -.71, .32)], DENIM, .05, top=DENIM_L)
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.66, .8, 2.24), (.56, .72, 3.0), (.66, .94, 2.24), (.56, .84, 3.0))], DENIM, .04, None, DENIM_L); box((0, .95, 2.56), (.62, .12, .42), DENIM_L, .03, (8, 0, 0)); box((0, .97, 2.75), (.66, .13, .08), DENIM_D, .015, (8, 0, 0))
    hull([(x, y, z) for x in (.06, .24) for y in (.92, 1.06) for z in (2.6, 2.86)] + [(.16, 1.0, 2.3)], CARROT, .03)                         # a carrot in his pocket
    for a, b in ((-.1, .1), (.02, .24), (.12, .12)): tuft(.15 + a * .3, 1.0, 2.86, .06, a, .04, .24 + b * .4, LEAF)
    for s in (-1, 1): bar((s * .46, .74, 2.94), (s * .56, .1, 3.42), .26, .12, DENIM, .03, (0, 1, 1)); bar((s * .56, .12, 3.4), (s * .3, -.72, 2.3), .26, .12, DENIM, .03, (0, 1, 0)); disc(.8, .94, .12, .1, BRASS, 8, .02, (s * .46, 2.88))
    arms(RED, RED_L, CREAM)
    face(GREY_L, (1.28, .9), (-.35, .2), -20, .05); mouth(.5, .34, 3.66)
    # a beard like a hedge
    stack([(3.94, .98, .84, -.2, .3), (3.62, 1.06, .98, -.2, .34), (3.2, .86, .98, .1, .34), (2.86, .46, .86, .3, .2)], GREY, .06, None, GREY_L); hull([(a * x, y, z) for a in (-1, 1) for x, z in ((.44, 3.84), (.3, 3.46)) for y in (.9, 1.0)], DARK, .03); hull([(x, y, z) for x in (-.34, .02) for y in (.94, 1.03) for z in (3.66, 3.8)], TOOTH, .012); hull([(x, y, z) for x in (.18, .34) for y in (.94, 1.03) for z in (3.68, 3.8)], TOOTH, .012)
    stack([(3.6, .8, -.5, -1.0, .2), (4.7, .98, -.3, -1.0, .3)], GREY, .06, None, GREY_L)
    for x, y, z, r, tx, ty, tz in ((-.78, .42, 3.84, .3, -.3, .14, -.6), (.78, .42, 3.84, .3, .36, .1, -.52), (-.5, .66, 3.52, .32, -.34, .3, -.66), (.5, .66, 3.52, .32, .28, .34, -.74), (-.16, .74, 3.44, .32, -.12, .34, -.94), (.2, .74, 3.44, .3, .2, .3, -.7)): tuft(x, y, z, r * 1.25, tx * .8, ty * .5, tz * .72, GREY, GREY_L)
    for s in (-1, 1): hull([(s * x, y, z) for x, y, z in ((.02, .94, 4.0), (.02, 1.16, 3.96), (.5, .86, 4.02), (.5, 1.1, 3.98), (.04, 1.12, 3.82), (.88, .86, 3.74 + s * .12))], GREY_L, .03)
    for s in (-1, 1): tuft(s * .9, -.1, 4.5, .34, s * .62, -.2, .1, GREY, GREY_L); tuft(s * .86, -.45, 4.2, .34, s * .5, -.3, -.34, GREY, GREY_L); tuft(s * .84, .2, 4.72, .24, s * .5, .1, .24, GREY, GREY_L)
    tuft(0, -.76, 4.1, .4, .1, -.4, -.5, GREY, GREY_L)
    # straw hat, chewed along the brim
    m = Matrix.Translation((.04, -.04, 4.94)) @ R(-7, 7, 0); n = 12
    for i in range(n):
        a0, a1 = math.tau * i / n, math.tau * (i + 1) / n; r = (1.86, 1.72, 1.9, 1.8, 1.5, 1.86)[i % 6]
        hull([(math.cos(a) * q, math.sin(a) * q, z) for a in (a0, a1) for q, z in ((.6, .02), (.6, .16), (r, -.12), (r, -.02))], (STRAW, STRAW_L)[i % 2], .02, m)
    stack([(.02, .98, .92, -.92, .36), (.5, .9, .84, -.84, .34), (.86, .62, .56, -.56, .26)], STRAW, .06, m, STRAW_L); stack([(.1, 1.03, .97, -.97, .38), (.32, 1.0, .94, -.94, .37)], RED, .03, m)
    for a, b, c in ((.4, .1, .4), (-.2, .3, .5), (.1, -.4, .36)): tuft(.1 + a * .4, b * .4, 5.78, .1, a, b, c, STRAW_L)
    # pitchfork
    on("Fork"); x, y, z = FORK
    bar((x, y - 1.5, z), (x, y + 2.3, z), .16, .16, WOOD, .035, (0, 0, 1)); bar((x - .5, y + 2.3, z), (x + .5, y + 2.3, z), .2, .2, IRON, .04, (0, 0, 1)); bar((x, y + 2.0, z), (x, y + 2.36, z), .26, .26, IRON, .04, (0, 0, 1))
    for k in (-1, 0, 1): bar((x + k * .44, y + 2.32, z), (x + k * .46, y + 3.1, z + .04), .15, .15, IRON, .03, (0, 0, 1)); hull([(x + k * .46 + a * .075, y + 3.08, z + .04 + b * .075) for a in (-1, 1) for b in (-1, 1)] + [(x + k * .46, y + 3.6, z + .12)], IRON_L, .01)


def mum():
    global who; who = "Mum"
    legs(CREAM_D, CREAM, LEATHER)
    on("Body")
    stack([(.62, 1.24, 1.04, -1.04, .44), (.86, 1.2, 1.0, -1.0, .42), (1.7, .92, .74, -.7, .32), (2.3, .72, .54, -.5, .24)], GREEN, .06, top=GREEN_L); stack([(.56, 1.3, 1.1, -1.1, .46), (.76, 1.27, 1.07, -1.07, .45)], GREEN_L, .035)
    stack([(2.2, .74, .56, -.52, .24), (2.7, .88, .68, -.54, .26), (3.1, .84, .52, -.52, .26), (3.4, .48, .36, -.4, .16)], GREEN, .05, top=GREEN_L); stack([(2.16, .8, .62, -.58, .26), (2.42, .8, .62, -.58, .26)], LEATHER, .035)
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.8, .86, .84), (.5, .58, 2.3), (.8, 1.12, .84), (.5, .7, 2.3))], CREAM, .04); hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.44, .6, 2.36), (.36, .56, 3.02), (.44, .78, 2.6), (.36, .7, 3.0))], CREAM, .035)
    box((.28, 1.0, 1.5), (.44, .1, .4), CREAM_D, .03, (13, 0, 0)); stack([(3.2, .66, .52, -.5, .24), (3.44, .56, .46, -.44, .2)], CREAM, .04)
    for s in (-1, 1): hull([(s * x, y, z) for x, z in ((.06, 2.3), (.5, 2.52), (.56, 2.12)) for y in (-.6, -.72)], CREAM, .03)                            # apron bow
    arms(GREEN, GREEN_L, CREAM, .4)
    face(AUBURN, (1.04, 1.04), (0, 0), 14, .02); mouth(.2, .2, 3.72, False)
    stack([(4.62, 1.06, .7, -.94, .4), (4.98, .98, .7, -.9, .38), (5.26, .62, .42, -.6, .28)], AUBURN, .06, top=AUBURN_L)
    for s in (-1, 1): hull([(s * x, y, z) for x, y, z in ((.1, .74, 5.0), (.98, .5, 4.9), (1.06, .36, 4.3), (.86, .66, 4.42), (.16, .94, 4.86), (.9, .7, 4.8))], AUBURN, .04, None, AUBURN_L); hull([(s * x, y, z) for x in (.82, 1.08) for y, z in ((.24, 4.6), (-.66, 4.6), (.2, 3.9), (-.6, 3.7))], AUBURN, .05)
    stack([(3.66, .82, -.4, -.96, .2), (4.7, .96, -.4, -.98, .26)], AUBURN, .05); stack([(5.12, .5, .36, -.4, .2), (5.5, .44, .3, -.34, .2), (5.7, .26, .16, -.2, .1)], AUBURN, .06, Matrix.Translation((0, -.34, 0)), AUBURN_L); stack([(5.1, .56, .42, -.46, .22), (5.24, .55, .41, -.45, .22)], GOLD, .03, Matrix.Translation((0, -.34, 0)))


def dad():
    global who; who = "Dad"
    legs(BROWN, LEATHER)
    on("Body")
    stack([(1.3, 1.02, .78, -.74, .3), (1.9, .98, .74, -.7, .3), (2.6, 1.02, .74, -.66, .3), (3.12, .96, .58, -.6, .28), (3.42, .52, .4, -.42, .18)], TEAL, .055, top=TEAL_L); stack([(1.24, 1.08, .84, -.8, .32), (1.42, 1.07, .83, -.79, .32)], TEAL_L, .03)
    stack([(1.94, 1.05, .81, -.77, .32), (2.2, 1.05, .81, -.76, .32)], LEATHER_D, .035); g.frame((0, .86, 2.07), .44, .36, .1, .12, BRASS); box((-.66, .8, 1.86), (.44, .28, .46), LEATHER, .05, (0, 0, 14))
    for s in (-1, 1): hull([(s * x, y, z) for x, y, z in ((.44, .74, 2.24), (1.06, .5, 2.24), (.3, .5, 3.3), (.98, .3, 3.16), (.42, .84, 2.26), (1.1, .5, 2.4), (.3, .66, 3.24), (.5, .82, 2.8))], LEATHER, .04, None, WOOD)
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.2, .62, 3.3), (.03, .8, 2.8), (.2, .5, 3.4))], CREAM, .02)
    arms(CREAM, WHITE, CREAM_D, .5)
    face(BROWN, (1, 1), (.1, 0), 12, .03); mouth(.26, .18, 3.66, False)
    for s in (-1, 1): hull([(s * x, y, z) for x, y, z in ((.0, .9, 3.98), (.0, 1.1, 3.94), (.36, .92, 3.98), (.0, 1.08, 3.78), (.4, 1.0, 3.8), (.66, .82, 3.9))], BROWN, .035, None, BROWN_L)
    stack([(4.56, 1.05, .56, -.94, .38), (4.98, 1.02, .8, -.92, .38), (5.26, .7, .56, -.62, .28)], BROWN, .06, top=BROWN_L); stack([(3.8, .86, -.3, -.92, .2), (4.7, 1.0, -.2, -.95, .26)], BROWN, .05)
    for s in (-1, 1): box((s * .98, .3, 4.24), (.16, .3, .66), BROWN, .04)
    for x, tx, tz in ((-.5, -.3, .1), (.0, .3, .26), (.5, .4, .06)): tuft(x, .56, 5.02, .3, tx, .4, tz, BROWN, BROWN_L)


def kid():
    global who; who = "Kid"
    legs(LEATHER_D, LEATHER)
    on("Body")
    stack([(1.3, .94, .7, -.68, .28), (2.2, .86, .64, -.6, .28), (3.06, .84, .54, -.54, .26), (3.4, .5, .38, -.4, .18)], GOLD, .055, top=GOLD_L); stack([(1.24, 1.0, .76, -.74, .3), (1.44, .99, .75, -.73, .3)], RED, .03); stack([(1.96, .92, .7, -.66, .3), (2.18, .92, .7, -.66, .3)], LEATHER_D, .03); g.frame((0, .75, 2.07), .36, .32, .09, .1, BRASS)
    stack([(3.16, .72, .58, -.56, .26), (3.46, .6, .5, -.48, .22)], RED, .05, top=RED_L); hull([(-.3, -.5, 3.3), (.3, -.5, 3.3), (-.76, -1.0, 1.5), (.76, -1.0, 1.5), (-.3, -.62, 3.3), (.3, -.62, 3.3), (-.8, -1.12, 1.5), (.8, -1.12, 1.5), (0, -1.2, 2.2)], RED, .03, None, RED_L)   # a blanket for a cape
    arms(GOLD, GOLD_L, CREAM, .42)
    on("Head"); start = len(g.pieces); face(GINGER, (1.16, 1.16), (0, .1), 16, .06); mouth(.22, .24, 3.7)
    for x, z in ((-.62, 4.0), (-.46, 3.93), (.62, 4.0), (.46, 3.93)): box((x, .86, z + .06), (.07, .05, .07), GINGER, 0)
    stack([(4.62, 1.06, .5, -.94, .4), (4.98, 1.0, .7, -.9, .38), (5.24, .64, .5, -.6, .28)], GINGER, .06, top=GINGER_L); stack([(3.9, .84, -.4, -.93, .2), (4.7, 1.0, -.3, -.95, .26)], GINGER, .05)
    for x, y, tx, ty, tz in ((-.6, .5, -.4, .3, .1), (-.1, .6, -.16, .44, .14), (.45, .5, .4, .34, .24), (0, 0, .3, -.1, .7), (-.4, -.2, -.44, -.2, .5), (.5, -.2, .5, -.3, .36)): tuft(x, y, 5.04, .32, tx, ty, tz, GINGER, GINGER_L)
    m = Matrix.Translation((SPOT[who][0], 0, 3.42 * SPOT[who][1])) @ Matrix.Scale(1.22, 4) @ Matrix.Translation((-SPOT[who][0], 0, -3.42 * SPOT[who][1]))     # children are mostly head
    for p in g.pieces[start:]: p[3].transform(m)
    on("ArmR"); x, y, z = FORK; bar((x, y - .3, z), (x, y + .3, z), .2, .2, LEATHER_D, .03, (0, 0, 1)); box((x, y + .36, z), (.66, .16, .24), WOOD, .035); hull([(x + a * .13, y + .4, z + b * .06) for a in (-1, 1) for b in (-1, 1)] + [(x + a * .13, y + 1.7, z + b * .05) for a in (-1, 1) for b in (-1, 1)] + [(x, y + 2.0, z)], WOOD_L, .025)


def merchant():
    """Fergus Pennywhistle. More belly than legs, and far too pleased with himself."""
    global who; who = "Merchant"
    legs(LEATHER_D, LEATHER)
    on("Body")
    stack([(1.36, .98, .84, -.68, .32), (1.86, 1.2, 1.2, -.78, .42), (2.36, 1.22, 1.24, -.76, .44), (2.86, 1.06, .92, -.66, .36), (3.2, .9, .58, -.58, .28), (3.44, .52, .4, -.42, .18)], PURPLE, .06, top=PURPLE_L)
    # the shirt, where the waistcoat is open, and gold along its edges
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.4, 1.0, 1.4), (.2, 1.3, 1.92), (.18, 1.33, 2.38), (.36, .96, 2.92), (.44, .5, 3.3), (.4, .6, 1.4), (.18, .8, 2.38), (.5, .3, 3.36))], CREAM, .02, None, WHITE)
    for s in (-1, 1):
        for a, b in (((.4, 1.17, 1.38), (.2, 1.36, 1.92)), ((.2, 1.36, 1.92), (.18, 1.38, 2.38)), ((.18, 1.38, 2.38), (.36, 1.02, 2.92)), ((.36, 1.02, 2.92), (.5, .68, 3.36))): bar((s * a[0], a[1], a[2]), (s * b[0], b[1], b[2]), .13, .1, GOLD, .025, (0, 1, .2))
        box((s * .78, 1.12, 2.0), (.46, .3, .1), GOLD, .02, (0, 0, s * -24))
    for z, y in ((1.62, 1.12), (2.08, 1.27), (2.5, 1.2)): disc(y - .1, y + .05, .1, .08, GOLD_L, 8, .015, (0, z))
    # watch chain, belt with a fat purse and a ring of keys
    for i in range(6):
        t = i / 5; box((.24 + t * .56, 1.35 - t * .2, 1.98 - math.sin(t * math.pi) * .2), (.13, .08, .09), GOLD_L, .02, (0, (t - .5) * -90, t * -24))
    stack([(1.3, 1.06, .92, -.76, .34), (1.5, 1.1, .96, -.8, .36)], LEATHER, .035); g.frame((0, .97, 1.4), .48, .36, .1, .12, BRASS)
    m = Matrix.Translation((-.92, .82, 1.04)); stack([(-.34, .2, .2, -.2, .08), (-.06, .4, .36, -.36, .14), (.2, .3, .26, -.26, .1), (.34, .14, .12, -.12, .05)], LEATHER, .05, m, WOOD_L); stack([(.32, .2, .18, -.18, .07), (.42, .19, .17, -.17, .07)], GOLD, .02, m); stack([(.4, .13, .12, -.12, .05), (.6, .26, .22, -.22, .09)], LEATHER, .03, m, WOOD_L)
    # a cravat with a stone in it
    stack([(3.24, .66, .56, -.5, .24), (3.5, .56, .48, -.44, .2)], TEAL, .05, top=TEAL_L)
    for s in (-1, 1): hull([(s * x, y, z) for x, y, z in ((.02, .6, 3.24), (.02, .84, 3.2), (.4, .7, 2.76), (.12, .96, 2.72), (.36, .86, 2.72), (.26, .6, 3.24))], TEAL, .035, None, TEAL_L)
    disc(.8, .92, .13, .08, GOLD_L, 8, .015, (0, 3.18))
    arms(CREAM, WHITE, PURPLE, .56)
    on("ArmR"); box((1.36, .34, 1.68), (.4, .1, .12), GOLD_L, .02)
    face(BROWN, (.98, 1.12), (0, .05), 12, .0); mouth(.44, .24, 3.62)
    on("Head"); hull([(x, y, z) for x in (.08, .22) for y in (.86, .945) for z in (3.64, 3.74)], GOLD_L, .012)              # one gold tooth
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.7, .5, 3.7), (.5, .72, 3.7), (.56, .4, 3.36), (.36, .62, 3.36), (.2, .7, 3.3))], SKIN, .06, None, SKIN_L)     # second chin
    # moustache: out, down, and up into a curl
    for s in (-1, 1):
        for a, b, w0, w1 in (((.02, 1.08, 3.92), (.42, 1.06, 3.8), .3, .34), ((.38, 1.06, 3.8), (.82, .94, 3.84), .34, .24), ((.78, .95, 3.83), (1.1, .84, 4.06), .24, .17), ((1.08, .85, 4.04), (1.04, .88, 4.28), .17, .13), ((1.05, .88, 4.26), (.86, .94, 4.28), .13, .08)): bar((s * a[0], a[1], a[2]), (s * b[0], b[1], b[2]), w0, w0 * .8, BROWN, .035, (0, 1, 0), w1, w1 * .8)
        box((s * .97, .1, 4.3), (.2, .5, .84), BROWN, .05, (0, 0, 0), BROWN_L)
    hull([(x, y, z) for x, y, z in ((-.16, .66, 3.4), (.16, .66, 3.4), (-.13, .84, 3.36), (.13, .84, 3.36), (0, .9, 2.98))], BROWN, .03, None, BROWN_L)
    stack([(3.8, .86, -.3, -.94, .2), (4.8, 1.0, -.2, -.96, .26)], BROWN, .05, top=BROWN_L)
    # monocle, on his left eye, with its chain
    e = Matrix.Translation((-.4, .95, 4.3)) @ R(3, 0, 9)
    for i in range(12):
        a0, a1 = math.tau * i / 12, math.tau * (i + 1) / 12; hull([(math.cos(a) * r, y, math.sin(a) * r) for a in (a0, a1) for r in (.3, .38) for y in (-.05, .06)], GOLD_L, .01, e)
    for i in range(5): box((-.72 - i * .055, .9 - i * .06, 4.08 - i * .17), (.06, .06, .15), GOLD_L, .012, (0, 14, 0))
    # a hat with more cloth than it needs
    m = Matrix.Translation((0, -.06, 5.02)) @ R(-9, 6, 0)
    stack([(-.06, 1.16, 1.04, -1.08, .46), (.2, 1.14, 1.02, -1.06, .45)], GOLD, .05, m, GOLD_L)
    stack([(.16, 1.06, .96, -1.0, .42), (.42, 1.42, 1.22, -1.3, .56), (.72, 1.36, 1.14, -1.26, .54), (.98, .84, .66, -.8, .34)], PURPLE, .08, m, PURPLE_L)
    stack([(.3, .5, .5, -.5, .2), (.66, .56, .56, -.54, .22), (.9, .3, .3, -.3, .12)], PURPLE, .08, m @ Matrix.Translation((1.16, -.2, -.14)) @ R(0, 38, 0), PURPLE_L)
    disc(.9, 1.24, .32, .29, GOLD_L, 10, .02, (0, 5.16)); box((0, 1.25, 5.16), (.2, .06, .2), GOLD, .015, (0, 45, 0))
    for a, b, w in (((-.7, .72, 5.1), (-1.06, .5, 5.84), .3), ((-1.05, .5, 5.8), (-1.34, .1, 6.3), .36), ((-1.33, .12, 6.27), (-1.5, -.42, 6.46), .3)): bar(a, b, w, .09, TEAL_L, .03, (.8, .5, 0), w * 1.05)
    hull([(-1.48, -.4, 6.6), (-1.5, -.4, 6.32), (-1.42, -.42, 6.46), (-1.5, -1.0, 6.36)], TEAL_L, .02)


def main():
    a = sys.argv[sys.argv.index("--") + 1:]; bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.preferences.addon_enable(module="cycles")
    opt = dict(zip(a[::2], a[1::2])); log = opt.get("--log")
    try:
        if opt.get("--only") == "Merchant": SPOT.clear(); SPOT["Merchant"] = (0, 1.0); merchant()
        else:
            for f in (farmer, mum, dad, kid): f()
        for w, (x, k) in SPOT.items():
            for n, (p, at) in JOINTS.items(): J[w + n] = ("Root" if p == "Root" else w + p, w + n, (x + at[0] * k, at[1] * k, at[2] * k))
        if "Farmer" in SPOT: J["FarmerGrip"] = ("FarmerArmR", "FarmerFork", (SPOT["Farmer"][0] + FORK[0], FORK[1], FORK[2]))
        g.BRIGHT |= {WHITE, TOOTH}; g.PLAIN = {"FarmerFork"}; g.pieces[:] = [p for p in g.pieces if p[3].verts]
        g.J = J; data = g.finish(); g.CENTRE, g.LENS = 3.1 if "Merchant" in SPOT else 2.7, 48 if "Merchant" in SPOT else 30
        msg = "tris %d %s" % (sum(map(len, data.values())), {k: len(v) for k, v in data.items()})
        if "--out" in opt: g.export(data, opt["--out"])
        if "--render" in opt: g.render(data, opt["--render"])
    except Exception: msg = traceback.format_exc()
    if log: open(log, "w").write(msg)
    print(msg)


if __name__ == "__main__": main()
