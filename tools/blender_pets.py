"""
The pets and the eggs they hatch from, built with the goblin's toolkit.

    blender -b --python tools/blender_pets.py -- [--only Fox,Bat] [--render DIR] [--out DIR]

Same axes as blender_goblin.py: feet on z = 0, looking along +y. Each pet is a Body and
whatever moves by itself (Head, WingL, LegFR, Tail...), named <Pet>_<Piece>, and TURN says
what each one turns about. PetController does all the moving. They stand in a grid only
so that one picture shows them all.
--out writes Index.luau and BlobNN.luau; see "Pets" in CLAUDE.md for how they go up.
"""
import bpy, math, sys, os, struct, base64, traceback
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blender_goblin as g
from blender_goblin import R, box, bar, stack, disc, poly, V, rgb
from mathutils import Matrix
import numpy as np

T = Matrix.Translation
WHITE, INK, CREAM, PINK, TOOTH = rgb(255, 255, 255), rgb(28, 22, 36), rgb(255, 238, 212), rgb(255, 150, 160), rgb(250, 240, 216)
GOLD, GOLD_L, STONE, STONE_L, STONE_D, MOSS = rgb(240, 178, 60), rgb(255, 220, 110), rgb(128, 132, 152), rgb(172, 178, 196), rgb(84, 88, 108), rgb(104, 168, 74)
HOT, HOTTER, LAVA = rgb(255, 140, 30), rgb(255, 214, 80), rgb(255, 84, 24)
CYAN, ICE, ICE_L = rgb(90, 220, 255), rgb(150, 224, 250), rgb(222, 248, 255)

TURN, SPOT = {}, {}
who = ""


def on(piece, turn=(0, 0, 0)):
    TURN[who + "_" + piece] = turn; g.on(who + "_" + piece, T(SPOT[who]))


def hull(p, c, b=.035, m=None, top=None): g.hull(p, c, b, m, top)
def blob(c, r, col, top=None, m=None, n=10, bev=.06, shape=((-1, .42), (-.74, .8), (-.2, 1), (.35, .95), (.76, .66), (1, .28))):
    m = (m or Matrix.Identity(4)) @ T(c)
    hull([(math.cos(math.tau * (i + .5) / n) * k * r[0], math.sin(math.tau * (i + .5) / n) * k * r[1], z * r[2]) for z, k in shape for i in range(n)], col, bev, m, top)
def cone(a, b, w, col, top=None, n=6, tip=.12, bev=.03):
    a, b = V(a), V(b); m = T(a) @ (b - a).to_track_quat("Z", "Y").to_matrix().to_4x4(); h = (b - a).length
    hull([(math.cos(math.tau * i / n) * w * k, math.sin(math.tau * i / n) * w * k, z) for z, k in ((0, 1), (h, tip)) for i in range(n)], col, bev, m, top)
def flame(at, h, w, lean=(0, 0), a=HOT, b=HOTTER):
    x, y, z = at; cone((x, y, z), (x + lean[0], y + lean[1], z + h), w, a, None, 6, .06, .02); cone((x, y + .02, z - .03), (x + lean[0] * .55, y + lean[1] * .55, z + h * .62), w * .66, b, None, 6, .1, .02)
def oval(m, rx, rz, y0, y1, col, n=10, bev=.012): hull([(math.cos(math.tau * i / n) * rx * k, y, math.sin(math.tau * i / n) * rz * k) for y, k in ((y0, 1), (y1, .88)) for i in range(n)], col, bev, m)
def eyes(x, y, z, r, yaw=14, iris=None, slit=False, tall=1.15, pitch=0):
    for s in (-1, 1):
        m = T((s * x, y, z)) @ R(pitch, 0, -s * yaw); oval(m, r, r * tall, -.14, .04, INK)
        if iris:
            oval(m, r * .84, r * .84 * tall, -.05, .065, iris); oval(m, r * (.24 if slit else .5), r * (.7 if slit else .56) * tall, -.03, .09, INK, 8, .006)
        oval(m @ T((-.3 * r, 0, .38 * r)), r * .27, r * .29, 0, .115, WHITE, 6, 0); oval(m @ T((.3 * r, 0, -.36 * r)), r * .13, r * .13, 0, .1, WHITE, 6, 0)
def brows(x, y, z, w, col, tilt=16, yaw=14, h=.16):
    for s in (-1, 1): box((s * x, y, z), (w, .22, h), col, .04, (0, -s * tilt, -s * yaw))
def paws(xs, ys, z, w, col, foot, names=("F", "B")):
    for y, n in zip(ys, names):
        for s, k in ((-1, "L"), (1, "R")):
            on("Leg" + n + k, (s * xs, y, z)); bar((s * xs, y, z + .1), (s * xs, y, .22), w, w, col, .06); blob((s * xs, y + .07, .19), (w * .66, w * .78, .2), foot, None, None, 8, .04)


def Fox():
    F, FL, FD = rgb(244, 112, 32), rgb(255, 164, 70), rgb(92, 40, 36)
    on("Body"); blob((0, -.25, 1.15), (.72, 1.0, .66), F, FL); blob((0, .42, 1.0), (.52, .5, .56), CREAM)
    for a, b in ((-.5, .5), (.0, .62), (-.95, .4)): flame((0, a, 1.68), b, .2, (0, -.24))
    on("Head", (0, .5, 1.6)); blob((0, .72, 2.32), (.98, .82, .82), F, FL)
    for s in (-1, 1):
        blob((s * .42, 1.0, 1.96), (.42, .44, .33), CREAM); cone((s * .62, .55, 2.86), (s * .92, .4, 3.86), .36, F, FL, 5, .14); cone((s * .63, .7, 2.92), (s * .87, .56, 3.56), .22, FD, None, 5, .1); flame((s * .9, .4, 3.62), .52, .15, (s * .08, -.06))
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.34, 1.25, 1.84), (.34, 1.25, 2.22), (.13, 1.86, 1.98), (.13, 1.82, 2.12))], CREAM, .05); blob((0, 1.86, 2.13), (.15, .12, .12), INK, None, None, 7, .02)
    eyes(.46, 1.43, 2.42, .235, 18, rgb(255, 190, 50)); brows(.46, 1.46, 2.76, .4, FD, 14, 18, .11); flame((0, .9, 2.98), .62, .22, (0, -.2))
    paws(.44, (.42, -.82), .85, .34, F, FD)
    on("Tail", (0, -1.1, 1.3)); blob((0, -1.72, 1.86), (.44, .5, .78), F, FL, None, 8); flame((0, -1.86, 2.32), 1.15, .42, (0, -.3)); flame((.2, -1.7, 2.2), .8, .26, (.2, -.1)); flame((-.2, -1.75, 2.2), .72, .26, (-.22, -.1)); bar((0, -1.0, 1.25), (0, -1.55, 1.6), .32, .32, F, .06)


def Penguin():
    N, NL, SC, SCL = rgb(46, 66, 120), rgb(78, 108, 170), rgb(214, 54, 62), rgb(244, 96, 88)
    on("Body"); blob((0, 0, 1.28), (.98, .86, 1.12), N, NL); blob((0, .24, 1.16), (.76, .7, .92), ICE_L, WHITE)
    stack([(1.92, .92, .86, -.78, .36), (2.2, .86, .82, -.74, .34)], SC, .06, None, SCL); bar((.42, .82, 2.02), (.56, 1.02, 1.3), .36, .14, SC, .03, (0, 1, 0), .4); box((.56, 1.02, 1.24), (.42, .12, .1), CREAM, .02, (0, -10, 0))
    cone((0, -.8, .5), (0, -1.3, .42), .26, N, None, 5, .3)
    on("Head", (0, 0, 2.2)); blob((0, .06, 2.72), (.92, .84, .78), N, NL)
    for s in (-1, 1): blob((s * .34, .38, 2.66), (.46, .54, .5), ICE_L, WHITE)
    eyes(.37, .86, 2.78, .2, 14); hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.24, .82, 2.44), (.24, .82, 2.62), (.06, 1.3, 2.46), (.1, .84, 2.36))], HOT, .035, None, HOTTER)
    for s in (-1, 1): oval(T((s * .64, .78, 2.5)) @ R(0, 0, -s * 34), .13, .08, -.05, .05, PINK, 7)
    for x, h, l in ((-.18, .5, -.16), (0, .78, .04), (.2, .52, .2)): cone((x, 0, 3.36), (x + l, -.12, 3.42 + h), .16, CYAN, ICE_L, 5, .08, .015)
    for s, k in ((-1, "WingL"), (1, "WingR")): on(k, (s * .86, 0, 1.86)); hull([(s * x, y, z) for x, z in ((.82, 1.98), (1.0, 1.9), (1.46, .98), (1.3, .86), (.92, 1.2)) for y in (-.3, .3)], N, .06, None, NL)
    for s, k in ((-1, "LegL"), (1, "LegR")):
        on(k, (s * .42, 0, .4)); hull([(s * .42 + a, y, z) for a, y, z in ((-.3, -.3, .02), (.3, -.3, .02), (-.36, .62, .02), (.36, .62, .02), (0, .78, .02), (-.18, -.2, .34), (.18, -.2, .34))], HOT, .045, None, HOTTER)


def Bat():
    P, PL, PD, M = rgb(98, 58, 150), rgb(146, 96, 200), rgb(58, 34, 96), rgb(222, 74, 130)
    on("Body"); blob((0, 0, 1.6), (1.06, .96, 1.0), P, PL); blob((0, .34, 1.28), (.68, .66, .58), PL, rgb(176, 130, 222))
    for s in (-1, 1):
        cone((s * .56, -.05, 2.36), (s * .96, -.18, 3.56), .42, P, PL, 5, .1); cone((s * .58, .12, 2.42), (s * .92, -.02, 3.22), .26, M, None, 5, .1); cone((s * .3, -.02, .72), (s * .34, .12, .32), .15, PD, None, 5, .5)
    eyes(.42, .92, 1.84, .27, 14, rgb(255, 224, 70), True); brows(.44, .97, 2.22, .54, PD, 18, 14, .15); blob((0, 1.0, 1.6), (.13, .1, .09), PD, None, None, 7, .02)
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.46, .86, 1.44), (.46, .98, 1.42), (.3, .9, 1.12), (.3, 1.0, 1.14))], INK, .03)
    for s in (-1, 1): hull([(s * .27 + a, 1.0 + b, 1.44) for a in (-.1, .1) for b in (-.05, .05)] + [(s * .27, 1.03, 1.1)], TOOTH, .012)
    for s, k in ((-1, "WingL"), (1, "WingR")):
        on(k, (s * .9, 0, 1.8)); tips = ((2.1, 2.98), (3.16, 1.9), (2.5, 1.0), (1.66, .92))
        for a, b in zip(tips, tips[1:]): hull([(s * x, y, z) for x, z in ((.84, 1.9), a, ((a[0] + b[0]) / 2 * .93, (a[1] + b[1]) / 2 * .95 + .1), b) for y in (-.06, .03)], M, .015)
        for t in tips: bar((s * .86, 0, 1.86), (s * t[0], -.01, t[1]), .2, .2, P, .035, (0, 1, 0), .08, .08)
        cone((s * 2.08, 0, 2.94), (s * 2.2, .06, 3.3), .09, TOOTH, None, 5, .1, .01)


def Toadstool():
    C, CL, S = rgb(226, 52, 60), rgb(255, 104, 84), rgb(255, 240, 220)
    on("Body"); blob((0, 0, 1.0), (.82, .76, .92), S, WHITE); stack([(1.62, .8, .74, -.72, .3), (1.8, .98, .92, -.88, .36)], CREAM, .04)
    eyes(.33, .74, 1.12, .2, 12); hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.13, .74, .84), (.13, .8, .84), (.07, .78, .72))], INK, .015)
    for s in (-1, 1): oval(T((s * .56, .62, .86)) @ R(0, 0, -s * 36), .14, .09, -.05, .05, PINK, 7)
    on("Head", (0, 0, 1.8)); blob((0, 0, 2.34), (1.56, 1.46, .98), C, CL, None, 12, .08, ((-.62, .8), (-.42, 1), (0, .98), (.5, .74), (.86, .42), (1, .18)))
    for a, h, r in ((20, .12, .34), (95, .2, .4), (150, -.02, .27), (215, .16, .38), (285, .1, .33), (335, .5, .24), (60, .58, .26), (180, .62, .3)):
        q = math.radians(a); k = math.sqrt(max(1 - max(h, 0) ** 2, .05)); m = T((0, 0, 2.34)) @ Matrix.Rotation(q, 4, "Z") @ T((0, 1.46 * k * .985, h * .98)) @ R(math.degrees(math.atan2(max(h, 0) * 1.5, k)), 0, 0); oval(m, r, r * .9, -.16, .07, WHITE, 8, .03)
    for s, x in ((-1, "ArmL"), (1, "ArmR")): on(x, (s * .74, .05, 1.2)); blob((s * .92, .16, 1.04), (.24, .26, .32), S, WHITE, None, 7, .04)
    for s, x in ((-1, "LegL"), (1, "LegR")): on(x, (s * .38, 0, .4)); blob((s * .38, .1, .26), (.32, .42, .27), CREAM, None, None, 8, .05)
    on("Tail", (0, 0, 3.2)); bar((0, 0, 3.22), (.06, 0, 3.62), .1, .1, MOSS, .02); hull([(x, y, z) for x, z in ((.04, 3.56), (.4, 3.98), (.78, 3.98), (.56, 3.6)) for y in (-.05, .05)], MOSS, .02, None, rgb(160, 220, 100)); hull([(x, y, z) for x, z in ((.06, 3.56), (-.26, 3.92), (-.6, 3.86), (-.38, 3.54)) for y in (-.05, .05)], MOSS, .02, None, rgb(160, 220, 100))


def Owl():
    B, BL, BD, Y = rgb(54, 78, 136), rgb(92, 128, 196), rgb(34, 44, 84), rgb(255, 226, 70)
    on("Body"); blob((0, 0, 1.36), (1.04, .92, 1.16), B, BL); blob((0, .3, 1.12), (.74, .7, .82), rgb(196, 212, 240), WHITE)
    for z, xs in ((1.46, (-.3, .3)), (1.16, (0,)), (.88, (-.28, .28))):
        for x in xs: hull([(x + a, .92 + (.05 if abs(x) < .1 else 0), z + b) for a, b in ((-.13, .08), (.13, .08), (0, -.12))] + [(x, .7, z)], B, .012)
    hull([(x, y, z) for x, z in ((-.4, .62), (.4, .62), (-.54, .2), (.54, .2), (0, .06)) for y in (-.86, -1.12)], BD, .04)
    on("Head", (0, 0, 2.2)); blob((0, .04, 2.72), (1.12, .92, .84), B, BL)
    for s in (-1, 1):
        oval(T((s * .47, .84, 2.72)) @ R(0, 0, -s * 14), .5, .52, -.2, .05, rgb(210, 224, 248), 10, .03); cone((s * .7, .1, 3.2), (s * 1.24, -.02, 4.0), .34, B, BL, 5, .08); cone((s * .74, .24, 3.26), (s * 1.14, .1, 3.78), .18, Y, None, 5, .1)
    eyes(.45, .92, 2.74, .34, 14, Y, False, 1.0); hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.15, .86, 2.6), (.15, .86, 2.4), (.03, 1.22, 2.3), (.08, 1.1, 2.54))], HOT, .025)
    bolt = lambda m, k=1: hull([(x * k, y, z * k) for x, z in ((.14, .42), (-.2, -.02), (.02, .02)) for y in (-.06, .06)], Y, .01, m) or hull([(x * k, y, z * k) for x, z in ((.2, .04), (-.02, .0), (-.14, -.44)) for y in (-.06, .06)], Y, .01, m)
    bolt(T((0, .72, 3.22)) @ R(20, 0, 0), .8)
    for s, k in ((-1, "WingL"), (1, "WingR")):
        on(k, (s * .94, 0, 1.96)); hull([(s * x, y, z) for x, z in ((.9, 2.14), (1.2, 2.06), (1.42, 1.3), (1.2, .62), (1.0, .8)) for y in (-.52, .34)], B, .07, None, BL); bolt(T((s * 1.42, -.04, 1.42)) @ R(0, 0, -s * 84), .9)
        for i in range(3): hull([(s * x, -.5 + i * .3 + y, z) for x, z in ((1.0, .92), (1.28, .86), (1.14, .36 + i * .08)) for y in (-.13, .13)], BD, .025)
    for s, k in ((-1, "LegL"), (1, "LegR")):
        on(k, (s * .4, .1, .4)); [cone((s * .4 + a * .1, .1, .2), (s * .4 + a * .24, .56, .07), .1, Y, None, 5, .4, .015) for a in (-1, 0, 1)]


def Gloop():
    G, GL, GD = rgb(72, 206, 96), rgb(160, 248, 140), rgb(34, 128, 84)
    on("Body", (0, 0, 0)); blob((0, 0, .98), (1.42, 1.28, 1.02), G, GL, None, 12, .09, ((-.96, .98), (-.78, 1.08), (-.3, 1), (.3, .86), (.76, .56), (1, .2)))
    for x, y, r in ((-1.22, .5, .34), (1.3, .2, .38), (.6, -1.1, .36), (-.7, -1.0, .3), (.86, .96, .3)): blob((x, y, .16), (r, r, .17), G, GL, None, 8, .03)
    for x, y, z, r in ((-.72, .72, 1.42, .13), (.86, .5, 1.3, .17), (.2, .5, 1.86, .11), (-.98, .1, 1.1, .1)): blob((x, y, z), (r, r, r), ICE_L, None, None, 7, .02)
    eyes(.46, 1.06, 1.16, .25, 14, None, False, 1.25, 12)
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.3, 1.08, .82), (.3, 1.22, .8), (.18, 1.1, .5), (.18, 1.27, .54))], GD, .035); hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.13, 1.16, .62), (.13, 1.32, .58), (.1, 1.2, .36), (.1, 1.34, .38))], PINK, .03)
    on("Head", (0, 0, 1.9)); stack([(1.86, .5, .5, -.5, .2), (2.02, .56, .56, -.56, .23)], GOLD, .03, None, GOLD_L)
    for i in range(6):
        a = math.tau * i / 6; cone((math.cos(a) * .47, math.sin(a) * .47, 2.0), (math.cos(a) * .55, math.sin(a) * .55, 2.42), .15, GOLD, GOLD_L, 4, .12, .015); blob((math.cos(a) * .55, math.sin(a) * .55, 2.45), (.08, .08, .08), rgb(230, 60, 90), None, None, 6, .01)


def Piglet():
    P, PL, PD = rgb(248, 158, 170), rgb(255, 200, 204), rgb(214, 104, 128)
    on("Body"); blob((0, -.2, 1.16), (.92, 1.12, .8), P, PL)
    for s in (-1, 1):
        blob((s * .86, -.2, .96), (.36, .56, .46), GOLD, GOLD_L, None, 8)
        for y, z in ((-.4, 1.36), (-.1, 1.42), (.08, 1.3)): disc(-.05, .05, .15, .15, GOLD_L, 8, .015) if False else oval(T((s * .92, y, z)) @ R(20, s * 30, 80), .16, .16, -.04, .04, GOLD_L, 8, .01)
    bar((-.96, -.2, 1.34), (.96, -.2, 1.34), .42, .1, rgb(120, 74, 46), .02, (0, 0, 1)) if False else stack([(1.78, .62, .02, -.42, .06), (1.99, .5, 0, -.4, .06)], rgb(130, 78, 48), .03)
    on("Head", (0, .6, 1.5)); blob((0, .82, 1.86), (.94, .8, .8), P, PL)
    oval(T((0, 1.56, 1.7)), .4, .31, -.3, .14, PD, 10, .05)
    for s in (-1, 1): oval(T((s * .15, 1.7, 1.71)), .075, .12, -.05, .02, rgb(120, 44, 66), 7, 0); hull([(s * x, y, z) for x, y, z in ((.3, .7, 2.52), (.82, .62, 2.32), (.36, .92, 2.48), (.84, .84, 2.26), (.86, 1.16, 2.54), (.94, 1.0, 2.72))], P, .04, None, PD); oval(T((s * .72, 1.34, 1.6)) @ R(0, 0, -s * 36), .15, .1, -.05, .05, rgb(255, 120, 140), 7)
    eyes(.43, 1.42, 2.08, .17, 20)
    stack([(2.56, .5, .5, -.5, .2), (2.66, .5, .5, -.5, .2)], INK, .02, T((.06, .64, 0)) @ R(0, 5, 0)); stack([(2.62, .32, .32, -.32, .13), (3.14, .36, .36, -.36, .15)], INK, .03, T((.06, .64, 0)) @ R(0, 5, 0)); stack([(2.68, .35, .35, -.35, .14), (2.8, .355, .355, -.355, .14)], GOLD, .01, T((.06, .64, 0)) @ R(0, 5, 0))
    paws(.5, (.5, -.86), .8, .38, P, PD)
    on("Tail", (0, -1.24, 1.4))
    for i in range(7):
        a, b = i / 7, (i + 1) / 7; f = lambda t: (math.sin(t * 11) * .17, -1.24 - t * .55, 1.42 + math.cos(t * 11) * .17); bar(f(a), f(b), .12, .12, PD, .02, (1, 0, 0))


def Yeti():
    W, WL, B, BL, H = rgb(196, 226, 246), WHITE, rgb(78, 140, 208), rgb(116, 178, 236), rgb(96, 84, 120)
    on("Body"); blob((0, 0, 1.36), (1.2, 1.0, 1.16), W, WL); blob((0, .38, 1.24), (.74, .72, .74), B, BL)
    for i in range(9):
        a = math.tau * i / 9; cone((math.cos(a) * 1.0, math.sin(a) * .82, .74), (math.cos(a) * 1.18, math.sin(a) * .98, .3), .3, W, None, 5, .12)
    on("Head", (0, .1, 2.2)); blob((0, .16, 2.66), (1.12, .94, .86), W, WL); hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.72, .7, 2.94), (.4, .84, 3.12), (.78, .74, 2.44), (.5, .86, 2.2), (.7, 1.0, 2.7), (.42, 1.06, 2.36))], B, .06, None, BL)
    eyes(.4, 1.02, 2.72, .2, 12, CYAN); brows(.42, 1.04, 3.04, .5, W, 15, 12, .2); blob((0, 1.12, 2.52), (.16, .1, .1), rgb(44, 70, 120), None, None, 7, .02)
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.32, .96, 2.38), (.32, 1.07, 2.36), (.22, .96, 2.2), (.22, 1.05, 2.2))], INK, .02)
    for s in (-1, 1): hull([(s * .22 + a, 1.05 + b, 2.2) for a in (-.075, .075) for b in (-.05, .05)] + [(s * .24, 1.09, 2.52)], TOOTH, .01); bar((s * .84, .1, 3.1), (s * 1.28, .1, 3.3), .34, .34, H, .05, (0, 1, 0), .28, .28); cone((s * 1.22, .1, 3.2), (s * 1.42, .14, 3.9), .2, H, STONE_L, 6, .1)
    for x, l in ((-.3, -.2), (0, .02), (.32, .24)): cone((x, .1, 3.4), (x + l, .3, 3.92), .24, W, WL, 5, .1)
    for s, k in ((-1, "ArmL"), (1, "ArmR")):
        on(k, (s * 1.04, 0, 1.94)); bar((s * .98, 0, 2.02), (s * 1.44, .1, .96), .62, .62, W, .1, (0, 1, 0), .66, .66); blob((s * 1.5, .16, .72), (.4, .42, .38), B, BL, None, 8)
        for a in (-1, 0, 1): cone((s * 1.5 + a * .2, .48, .62), (s * 1.5 + a * .23, .7, .42), .08, ICE_L, None, 5, .1, .01)
        for a, y in ((0, -.2), (.1, .25), (-.1, 0)): cone((s * (1.2 + a), y, 1.4), (s * (1.44 + a), y, .98), .22, W, None, 5, .1)
    for s, k in ((-1, "LegL"), (1, "LegR")): on(k, (s * .5, 0, .6)); bar((s * .5, 0, .8), (s * .5, 0, .3), .62, .62, W, .08); blob((s * .5, .2, .22), (.42, .56, .24), B, BL, None, 8)


def Golem():
    on("Body"); stack([(.66, .86, .6, -.6, .26), (1.3, 1.24, .84, -.8, .36), (1.96, 1.3, .8, -.82, .38), (2.24, .9, .56, -.62, .28)], STONE, .08, None, STONE_L)
    oval(T((0, .8, 1.5)), .36, .36, -.2, .08, STONE_D, 8, .03); oval(T((0, .82, 1.5)), .25, .25, -.1, .1, CYAN, 6, .02)
    for a, b in (((.36, .84, 1.62), (.76, .82, 1.96)), ((-.34, .84, 1.42), (-.78, .78, 1.12)), ((-.3, .84, 1.7), (-.5, .82, 2.02))): bar(a, b, .09, .06, CYAN, .01, (0, 1, 0), .05)
    for x, y, z, r in ((-.7, -.2, 2.2, .5), (.3, -.5, 2.14, .46), (.9, .1, 2.0, .34)): blob((x, y, z), (r, r * .9, .22), MOSS, rgb(150, 210, 96), None, 8, .05)
    on("Head", (0, .1, 2.2)); stack([(2.16, .6, .66, -.46, .2), (2.5, .8, .84, -.6, .26), (3.0, .76, .76, -.6, .26), (3.2, .5, .5, -.44, .2)], STONE, .07, None, STONE_L)
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.74, .66, 2.86), (.74, .8, 2.9), (.08, .82, 2.76), (.08, .98, 2.78), (.7, .66, 3.1), (.06, .88, 3.02))], STONE_D, .04)
    for s in (-1, 1): box((s * .34, .82, 2.66), (.32, .1, .2), CYAN, .02, (0, s * 6, 0)); box((s * .34, .84, 2.72), (.1, .1, .1), WHITE, .01)
    box((0, .8, 2.36), (.44, .12, .07), INK, .01); blob((.18, -.06, 3.24), (.46, .42, .16), MOSS, rgb(150, 210, 96), None, 8, .04)
    bar((.2, -.04, 3.3), (.24, -.04, 3.66), .07, .07, MOSS, .01)
    for i in range(5): a = math.tau * i / 5; blob((.24 + math.cos(a) * .15, -.04 + math.sin(a) * .15, 3.7), (.12, .12, .06), PINK, WHITE, None, 6, .01)
    blob((.24, -.04, 3.74), (.09, .09, .07), HOTTER, None, None, 6, .01)
    for s, k in ((-1, "ArmL"), (1, "ArmR")):
        on(k, (s * 1.3, 0, 1.9)); blob((s * 1.5, 0, 1.94), (.44, .46, .42), STONE, STONE_L, None, 7, .07); bar((s * 1.54, 0, 1.7), (s * 1.64, .06, 1.1), .4, .42, STONE_D, .05); stack([(.24, .4, .42, -.36, .16), (.6, .52, .54, -.46, .2), (1.1, .46, .46, -.42, .18)], STONE, .08, T((s * 1.68, .08, 0)), STONE_L); bar((s * 1.68, .6, .56), (s * 1.6, .56, .92), .08, .06, CYAN, .01)
    for s, k in ((-1, "LegL"), (1, "LegR")): on(k, (s * .5, 0, .76)); stack([(.02, .42, .5, -.42, .16), (.34, .4, .44, -.38, .16), (.8, .32, .32, -.32, .13)], STONE, .06, T((s * .5, 0, 0)), STONE_L)


def Dragon():
    D, DL, DD, BE = rgb(196, 40, 62), rgb(240, 88, 78), rgb(110, 22, 58), rgb(255, 206, 120)
    on("Body"); blob((0, -.1, 1.28), (.96, .98, 1.02), D, DL); blob((0, .28, 1.14), (.66, .72, .82), BE, CREAM)
    for z in (.72, 1.0, 1.3): box((0, .99 - abs(z - 1.05) * .22, z), (.8 - abs(z - 1.05) * .4, .06, .05), rgb(214, 146, 78), .01)
    for y, z, h in ((-.62, 2.0, .42), (-.98, 1.56, .42)): cone((0, y, z), (0, y - .3, z + h), .24, GOLD, GOLD_L, 4, .08, .02)
    on("Head", (0, .3, 2.1)); blob((0, .42, 2.76), (1.02, .86, .84), D, DL)
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.6, 1.0, 2.7), (.6, 1.0, 2.32), (.46, 1.72, 2.6), (.5, 1.7, 2.34), (.36, 1.5, 2.8))], D, .07, None, DL); hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.54, 1.0, 2.36), (.5, 1.0, 2.16), (.42, 1.62, 2.34), (.38, 1.56, 2.2))], BE, .04)
    for s in (-1, 1):
        oval(T((s * .22, 1.7, 2.62)) @ R(20, 0, 0), .07, .06, -.05, .04, INK, 6, 0); hull([(s * .36 + a, 1.6 + b, 2.36) for a in (-.07, .07) for b in (-.05, .05)] + [(s * .36, 1.64, 2.1)], TOOTH, .01)
        bar((s * .58, .1, 3.34), (s * .84, -.26, 3.72), .32, .32, GOLD, .04, (0, 1, 0), .24, .24); cone((s * .82, -.22, 3.68), (s * .8, -.4, 4.28), .15, GOLD, GOLD_L, 6, .08)
        hull([(s * x, y, z) for x, y, z in ((.92, .4, 2.98), (.94, .4, 2.5), (1.56, 0, 3.0), (1.48, 0, 2.66), (1.5, -.06, 2.4), (.9, .24, 2.7))], DD, .03, None, D)
    eyes(.52, 1.13, 2.96, .26, 22, rgb(255, 210, 60), True); brows(.54, 1.12, 3.32, .56, DD, 16, 20, .18); cone((0, .7, 3.5), (0, .5, 3.96), .2, GOLD, GOLD_L, 4, .08, .02)
    for s, k in ((-1, "WingL"), (1, "WingR")):
        on(k, (s * .6, -.6, 1.9)); tips = ((1.7, 3.3), (2.7, 2.62), (2.34, 1.76), (1.5, 1.5))
        for a, b in zip(tips, tips[1:]): hull([(s * x, y - .62, z) for x, z in ((.6, 1.94), a, ((a[0] + b[0]) / 2 * .94, (a[1] + b[1]) / 2 * .96), b) for y in (-.05, .04)], HOT, .015, None, HOTTER)
        for t in tips: bar((s * .56, -.6, 1.86), (s * t[0], -.6, t[1]), .22, .2, D, .035, (0, 1, 0), .09, .09)
    for s, k in ((-1, "ArmL"), (1, "ArmR")): on(k, (s * .74, .5, 1.5)); bar((s * .74, .46, 1.56), (s * .72, .92, 1.24), .28, .28, D, .05); [cone((s * .72 + a * .08, .92, 1.24), (s * .72 + a * .1, 1.12, 1.14), .06, TOOTH, None, 5, .1, .01) for a in (-1, 0, 1)]
    for s, k in ((-1, "LegL"), (1, "LegR")): on(k, (s * .54, 0, .6)); blob((s * .6, -.04, .66), (.42, .5, .5), D, DL, None, 8); blob((s * .6, .24, .2), (.34, .5, .21), D, DL, None, 8); [cone((s * .6 + a * .18, .62, .16), (s * .6 + a * .2, .88, .07), .09, TOOTH, None, 5, .15, .01) for a in (-1, 0, 1)]
    on("Tail", (0, -.9, .8)); bar((0, -.8, .8), (.1, -1.6, .5), .6, .56, D, .07, (0, 0, 1), .4, .38); bar((.1, -1.5, .52), (.5, -2.16, .72), .4, .38, D, .05, (0, 0, 1), .22, .22); flame((.5, -2.16, .7), .95, .3, (.1, -.2))


def Phoenix():
    P, PL, M = rgb(255, 92, 40), rgb(255, 170, 60), rgb(226, 44, 74)
    on("Body"); blob((0, 0, 1.42), (.84, .84, 1.0), P, PL); blob((0, .3, 1.26), (.56, .6, .7), HOTTER, WHITE)
    on("Head", (0, .2, 2.1)); blob((0, .28, 2.64), (.8, .76, .72), P, PL)
    for s in (-1, 1): blob((s * .3, .66, 2.58), (.34, .38, .36), HOTTER, WHITE)
    eyes(.36, .98, 2.72, .2, 16, CYAN); hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.17, .92, 2.6), (.17, .92, 2.4), (.02, 1.46, 2.32), (.09, 1.26, 2.56))], GOLD, .03, None, GOLD_L); brows(.38, 1.0, 3.0, .36, M, 14, 16, .1)
    for x, y, h, l, c in ((0, .2, 1.2, -.5, M), (.18, .12, .92, -.5, P), (-.18, .12, .92, -.5, P), (0, .0, .8, -.62, PL)): flame((x, y, 3.2), h, .2, (x * 1.4, l), c, HOTTER)
    for s, k in ((-1, "WingL"), (1, "WingR")):
        on(k, (s * .7, 0, 1.9))
        for i, (tx, tz) in enumerate(((2.0, 3.16), (2.6, 2.66), (2.74, 2.06), (2.36, 1.5), (1.7, 1.14))):
            hull([(s * x, y - i * .03, z) for x, z in ((.62, 2.1 - i * .13), (.62, 1.74 - i * .08), (tx * .74, tz * .84 + .54), (tx * .8, tz * .84 + .04), (tx, tz)) for y in (-.08, .06)], (M, P, P, HOT, PL)[i], .025, None, (P, PL, PL, HOTTER, HOTTER)[i])
        bar((s * .62, .02, 1.98), (s * 1.5, .02, 2.66), .36, .3, M, .06, (0, 1, 0), .2, .2)
    for s, k in ((-1, "LegL"), (1, "LegR")): on(k, (s * .3, 0, .6)); bar((s * .3, .02, .6), (s * .3, .06, .16), .14, .14, GOLD, .02); [cone((s * .3, .08, .12), (s * .3 + a * .18, .44, .05), .08, GOLD, None, 5, .2, .01) for a in (-1, 0, 1)]
    on("Tail", (0, -.7, 1.0))
    for x, l, z, c in ((0, 2.0, .3, M), (.34, 1.7, .5, P), (-.34, 1.7, .5, P), (.62, 1.3, .8, PL), (-.62, 1.3, .8, PL)):
        hull([(x * a + b, y, q) for a, b, y, q in ((.4, -.12, -.6, 1.1), (.4, .12, -.6, 1.1), (1.2, -.2, -.6 - l * .7, z), (1.2, .2, -.6 - l * .7, z), (1.5, 0, -.6 - l, z + .2), (1, 0, -.6 - l * .5, z + .34))], c, .025, None, HOTTER); m = T((x * 1.25, -.6 - l * .74, z + .17)); blob((0, 0, 0), (.13, .16, .12), CYAN, WHITE, m, 7, .02)


def Moon():
    RD, RL, RK = rgb(206, 26, 30), rgb(255, 70, 50), rgb(116, 14, 34)
    c = V((0, 0, 1.7)); on("Body", tuple(c)); blob(c, (1.42, 1.36, 1.4), RD, RL, None, 12, .08, ((-1, .3), (-.82, .6), (-.42, .92), (.05, 1), (.5, .86), (.84, .52), (1, .22)))
    for a, h, r in ((-70, .3, .3), (74, -.25, .34), (130, .4, .3), (200, .0, .42), (250, -.4, .28), (-42, -.55, .2), (30, .82, .24)):
        k = math.sqrt(1 - h * h); m = T(c) @ Matrix.Rotation(math.radians(-a), 4, "Z") @ T((0, 1.38 * k, 1.4 * h)) @ R(math.degrees(math.asin(h)), 0, 0); oval(m, r, r, -.2, .05, RL, 9, .03); oval(m, r * .68, r * .68, -.1, .062, RK, 8, .01)
    eyes(.46, 1.22, 1.96, .3, 18, HOTTER, True, 1.05, 4)
    for s in (-1, 1): hull([(s * x, y, z) for x, y, z in ((.06, 1.14, 2.1), (.06, 1.5, 2.12), (.1, 1.1, 2.36), (.1, 1.4, 2.4), (.98, .8, 2.44), (.92, 1.14, 2.46), (.96, .78, 2.66), (.88, 1.06, 2.7))], RK, .04)
    hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.62, .96, 1.34), (.6, 1.26, 1.36), (.44, 1.0, 1.08), (.42, 1.22, 1.06))], INK, .03)
    on("Jaw", (0, .6, 1.3)); hull([(a * x, y, z) for a in (-1, 1) for x, y, z in ((.66, .9, 1.18), (.6, 1.4, 1.2), (.5, .86, .72), (.42, 1.26, .74))], RD, .06, None, RL)
    for x, h in ((-.36, .42), (.4, .34), (.08, .2)): hull([(x + a, 1.36 + b, 1.12) for a in (-.1, .1) for b in (-.07, .07)] + [(x * 1.06, 1.42, 1.18 + h)], TOOTH, .012)
    on("Tail", tuple(c))
    for i in range(6):
        a = math.tau * i / 6 + .3; blob((math.cos(a) * 2.16, math.sin(a) * 2.16, 1.7 + math.sin(a * 2) * .3), (.2 + .06 * (i % 3), .18, .16 + .05 * (i % 2)), RD if i % 2 else LAVA, HOT, None, 6, .03)


# --- eggs, in two halves so that they can break open -----------------------------------
def shell(col, col_l, inner, h=3.5, r=1.32, n=14):
    def at(t, i): a = math.tau * i / n; k = math.sin(math.pi * t ** .86) ** .74 * r if 0 < t < 1 else 0; return V((math.cos(a) * k, math.sin(a) * k, t * h))
    crack = lambda i: .5 + (.05 if i % 2 else -.05)
    for name, rows in (("Bottom", lambda i: [q * crack(i) for q in (0, .14, .34, .56, .78, 1)]), ("Top", lambda i: [crack(i) + (1 - crack(i)) * q for q in (0, .2, .42, .64, .84, 1)])):
        on(name, (0, 0, h * .5)); out, inn = [], []
        for i in range(n):
            a, b = rows(i), rows(i + 1)
            for j in range(5):
                p = [at(a[j], i), at(b[j], i + 1), at(b[j + 1], i + 1), at(a[j + 1], i)]; c = V((0, 0, h * .5))
                for t in ((0, 1, 2), (0, 2, 3)):
                    q = [p[x] for x in t]
                    if (q[1] - q[0]).cross(q[2] - q[0]).length > 1e-5: out.append(q); inn.append([c + (x - c) * .95 for x in reversed(q)])
        poly(out, col); g.pieces[-1] = (*g.pieces[-1][:2], col_l, g.pieces[-1][3]); poly(inn, inner)
    return at
def stuck(at, t, a, n=14):
    p = at(t, a / 360 * n); q = at(t + .01, a / 360 * n) - at(t - .01, a / 360 * n); out = q.cross(V((-math.sin(math.radians(a)), math.cos(math.radians(a)), 0))); out = -out if out.dot(p - V((0, 0, 1.75))) < 0 else out
    return T(p) @ out.to_track_quat("Y", "Z").to_matrix().to_4x4()
def ForestEgg():
    at = shell(rgb(92, 178, 96), rgb(186, 236, 130), CREAM)
    for t, a, r in ((.18, 40, .3), (.24, 130, .36), (.2, 230, .3), (.3, 320, .28), (.36, 85, .22), (.34, 185, .26)): on("Bottom", (0, 0, 1.75)); oval(stuck(at, t, a), r, r * 1.1, -.08, .035, CREAM, 9, .015)
    for t, a, r in ((.68, 20, .27), (.72, 95, .33), (.66, 160, .24), (.74, 235, .3), (.68, 300, .27), (.88, 60, .2), (.88, 200, .22)): on("Top", (0, 0, 1.75)); oval(stuck(at, t, a), r, r * 1.1, -.08, .035, CREAM, 9, .015)
    on("Bottom", (0, 0, 1.75))
    for i in range(22):
        a = math.tau * i / 22; w = 1.18 + .16 * (i % 3); bar((math.cos(a) * w, math.sin(a) * w, .18 + .2 * (i % 2)), (math.cos(a + .62) * (w + .05), math.sin(a + .62) * (w + .05), .34 + .18 * ((i + 1) % 3)), .17, .15, (rgb(150, 100, 58), rgb(118, 76, 48), rgb(184, 134, 76))[i % 3], .025, (0, 0, 1))
def MoonEgg():
    RD, RL, RK = rgb(170, 20, 34), rgb(248, 58, 48), rgb(74, 12, 40)
    at = shell(RD, RL, HOTTER)
    for k, spots in (("Bottom", ((.2, 60, .3), (.28, 150, .34), (.22, 260, .32), (.34, 330, .24))), ("Top", ((.7, 40, .28), (.66, 190, .3), (.74, 290, .32), (.88, 120, .22)))):
        on(k, (0, 0, 1.75))
        for t, a, r in spots: m = stuck(at, t, a); oval(m, r, r, -.1, .05, RL, 9, .02); oval(m, r * .68, r * .68, -.06, .062, RK, 8, .01)
    on("Top", (0, 0, 1.75))
    for s in (-1, 1): cone((s * .62, 0, 2.86), (s * 1.2, 0, 3.3), .26, RK, None, 6, .7); cone((s * 1.14, 0, 3.22), (s * 1.3, 0, 3.96), .2, RK, HOT, 6, .06)
    m = stuck(at, .6, 90) @ T((0, .0, .06)); 
    for s in (-1, 1): oval(m @ T((s * .34, -.02, 0)) @ R(0, s * 20, 0), .22, .12, -.05, .05, HOTTER, 8, .01); oval(m @ T((s * .34, -.02, 0)), .045, .1, 0, .07, INK, 6, 0)
    on("Bottom", (0, 0, 1.75))
    for i in range(9):
        a = math.tau * i / 9; blob((math.cos(a) * 1.16, math.sin(a) * 1.16, .22), (.36, .32, .28 + .1 * (i % 2)), rgb(60, 44, 74), rgb(104, 78, 124), None, 6, .04)


ALL = (Fox, Penguin, Bat, Toadstool, Owl, Gloop, Piglet, Yeti, Golem, Dragon, Phoenix, Moon, ForestEgg, MoonEgg)


def pack(data, path):
    os.makedirs(path, exist_ok=True); blob_, rows = bytearray(), []
    for name, faces in data.items():
        s = SPOT[name.split("_")[0]]; seen, vb, tb = {}, bytearray(), bytearray(); pts = np.array([[(p.x - s[0], p.z - s[2], -(p.y - s[1])) for p in f[0]] for f in faces]); lo, hi = pts.reshape(-1, 3).min(0), pts.reshape(-1, 3).max(0); mid = (lo + hi) / 2; u = (hi - lo).max() / 2 / 32000
        for f, tri in zip(faces, pts):
            n = f[1]
            for p, c in zip(tri, f[2]):
                key = (*[int(round(v)) for v in (p - mid) / u], round(n.x * 127), round(n.z * 127), round(-n.y * 127), *[round(v * 255) for v in c])
                if key not in seen: seen[key] = len(seen); vb += struct.pack("<hhhbbbBBB", *key)
                tb += struct.pack("<H", seen[key])
        assert len(seen) < 60000 and len(faces) < 20000, (name, len(seen), len(faces)); t = TURN[name]
        rows.append('\t{ Name = "%s", At = %d, Vertices = %d, Triangles = %d, Unit = %.12f, Size = Vector3.new(%.5f, %.5f, %.5f), Middle = Vector3.new(%.5f, %.5f, %.5f), Turn = Vector3.new(%.4f, %.4f, %.4f) },' % (name, len(blob_), len(seen), len(faces), u, *(hi - lo), *mid, t[0], t[2], -t[1])); blob_ += vb + tb
    text = base64.b64encode(bytes(blob_)).decode().rstrip("="); size = 180000; chunks = [text[k:k + size] for k in range(0, len(text), size)]
    for k, t in enumerate(chunks): open(os.path.join(path, "Blob%02d.luau" % (k + 1)), "w", newline="\n").write('return "%s"\n' % t)
    open(os.path.join(path, "Index.luau"), "w", newline="\n").write("return { Chunks = %d, Meshes = {\n%s\n} }\n" % (len(chunks), "\n".join(rows)))


def picture(data, path, wide, high, tweak):
    """The whole grid from the front, from a corner and from behind."""
    g.CENTRE = (high - 1) * 2.7 + 2; across = max(wide * 6.6, high * 5.6) + .6; g.FAR = 6; g.LENS = 36 / across * 66
    g.render(data, path, tweak)


def main():
    global who
    a = sys.argv[sys.argv.index("--") + 1:]; bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.preferences.addon_enable(module="cycles"); opt = dict(zip(a[::2], a[1::2])); log = opt.get("--log")
    try:
        want = opt["--only"].split(",") if "--only" in opt else [f.__name__ for f in ALL]; todo = [f for f in ALL if f.__name__ in want]; wide = min(5, len(todo)); high = math.ceil(len(todo) / wide)
        for i, f in enumerate(todo): who = f.__name__; SPOT[who] = ((i % wide - (wide - 1) / 2) * 6.6, 0, (high - 1 - i // wide) * 5.4); f()
        g.BRIGHT |= {WHITE, TOOTH, CREAM, HOT, HOTTER, LAVA, CYAN, ICE_L, GOLD_L}; data = g.finish(); msg = "tris %d, %d meshes\n%s" % (sum(map(len, data.values())), len(data), {k: len(v) for k, v in data.items()})
        if "--out" in opt: pack(data, opt["--out"])
        if "--render" in opt:
            def tweak():
                sc = bpy.context.scene
                for loc in ((-14, 30, 26), (22, 26, 10)): l = bpy.data.lights.new("s", "SUN"); l.energy = 1.7; o = bpy.data.objects.new("s", l); o.location = loc; o.rotation_euler = (-V(loc)).to_track_quat("-Z", "Y").to_euler(); sc.collection.objects.link(o)
            picture(data, opt["--render"], wide, high, tweak)
    except Exception: msg = traceback.format_exc()
    if log: open(log, "w").write(msg)
    print(msg)


if __name__ == "__main__": main()
