from kit import *
K = A
BODY = ['LowerTorso', 'UpperTorso']; LEGS = ['LowerTorso', 'LeftUpperLeg', 'RightUpperLeg']
def arm(n): return ['UpperTorso', n + 'UpperArm', n + 'LowerArm']
def leg(n): return ['LowerTorso', n + 'UpperLeg', n + 'LowerLeg']


def trousers(paint, w=1.0):
    loft([((0, 0, 2.88), .3, .24, .26), ((0, 0, 3.05), .43 * w, .29, .33), ((0, 0, 3.35), .43 * w, .29, .32), ((0, 0, 3.62), .38 * w, .27, .27)], paint, BODY, n=12)
    for s, n in SIDES: loft([((s * .25, -.01, 3.2), .22 * w, .27 * w, .3 * w), ((s * .29, 0, 2.85), .255 * w, .27 * w, .29 * w), ((s * .325, .02, 2.3), .215 * w, .24 * w, .23 * w), ((s * .355, .04, 1.86), .17 * w, .185 * w, .175 * w), ((s * .36, .05, 1.68), .165 * w, .185 * w, .165 * w), ((s * .365, .02, 1.42), .165 * w, .17 * w, .19 * w), ((s * .37, -.01, 1.1), .15 * w, .155 * w, .18 * w)], paint, leg(n), n=9)
def boots(paint, sole, top=1.42, w=1.0, cuff=None):
    for s, n in SIDES:
        x = s * .37; loft([((x, 0, top), .205 * w, .21 * w, .23 * w), ((x, -.01, top - .28), .185 * w, .185 * w, .22 * w), ((x, -.03, .72), .148 * w, .15 * w, .17 * w), ((x + s * .005, -.05, .42), .135 * w, .145 * w, .15 * w), ((x + s * .01, -.04, .2), .145 * w, .19 * w, .17 * w)], paint, [n + 'LowerLeg', n + 'Foot'], n=9)
        if cuff: loft([((x, 0, top + .03), .222 * w, .23 * w, .25 * w), ((x, 0, top - .1), .225 * w, .235 * w, .255 * w), ((x, 0, top - .14), .2 * w, .21 * w, .23 * w)], cuff, [n + 'LowerLeg'], n=9)
        x = s * .385; loft([((x, -.27, .15), .09 * w, .11, .1), ((x, -.2, .17), .13 * w, .15, .12), ((x, 0, .22), .14 * w, .2, .16), ((x + s * .01, .22, .16), .155 * w, .14, .1), ((x + s * .02, .45, .13), .16 * w, .085, .08), ((x + s * .015, .6, .11), .12 * w, .055, .06), ((x + s * .01, .68, .1), .05 * w, .03, .04)], paint, [n + 'Foot'], n=8, p=2.5)
        loft([((x, -.29, .035), .1 * w, .04, .035), ((x, -.16, .035), .145 * w, .05, .035), ((x, .1, .035), .135 * w, .035, .035), ((x + s * .02, .42, .035), .175 * w, .035, .035), ((x + s * .01, .69, .04), .08 * w, .03, .035)], sole, [n + 'Foot'], n=6, p=4)
def torso(paint, w=1.0, belly=0.0, n=12):
    loft([((0, 0, 3.4), .42 * w, .29 + belly * .8, .3), ((0, 0, 3.7), .4 * w, .285 + belly, .28), ((0, 0, 4.05), .465 * w, .32 + belly * .8, .3), ((0, 0, 4.4), .535 * w, .365 + belly * .2, .335), ((0, -.02, 4.68), .52 * w, .32, .33), ((0, -.03, 4.86), .36 * w, .24, .27), ((0, -.02, 5.0), .19 * w, .17, .19)], paint, BODY, n=n)
def sleeves(paint, w=1.0, end=2.98, flare=0.0):
    for s, n in SIDES:
        t = lambda z: (3.8 - z) / .82; loft([((s * .30, -.03, 4.74), .12, .17, .19), ((s * .46, -.02, 4.69), .165 * w, .19 * w, .2 * w), ((s * .6, -.015, 4.6), .185 * w, .205 * w, .205 * w), ((s * .69, -.015, 4.42), .17 * w, .2 * w, .195 * w), ((s * .79, -.02, 4.15), .16 * w, .175 * w, .175 * w), ((s * .855, -.03, 3.84), .14 * w, .15 * w, .155 * w), ((s * .885, -.01, 3.64), .14 * w, .15 * w, .145 * w), ((s * (.86 + .14 * t(end) * .6), -.03 + .11 * t(end) * .6, 3.8 - (3.8 - end) * .6), (.128 + flare * .4) * w, .135 * w + flare * .4, .13 * w + flare * .5), ((s * (.86 + .14 * t(end)), -.03 + .11 * t(end), end), (.112 + flare) * w, .115 * w + flare, .115 * w + flare * 1.3)], paint, arm(n), n=9)
def belt(z, w, f, b, paint, h=.12, buckle=None, tilt=0):
    sec = [((0, 0, z - h / 2), w, f, b), ((0, 0, z + h / 2), w * .985, f * .985, b * .985)]; p = loft(sec, paint, ['LowerTorso'], n=12)
    for v in p.v: v.z += v.x * tilt
    if buckle: block((0, f + .02, z), (.2, .06, .17), buckle, ['LowerTorso'], density=1.5)
def neck(paint): loft([((0, -.05, 4.8), .17, .15, .17), ((0, -.02, 5.05), .145, .14, .15), ((0, .0, 5.3), .15, .15, .16)], paint, ['UpperTorso', 'Head'], n=9, density=1.6)


# ================================================================ Sheriff
def sheriff():
    coat, lining = cloth(K(112, 74, 46), .8, seed=4, hem=1.28, depth=.62), cloth(K(74, 46, 38), .2, seed=9); lea = leather(K(92, 56, 36), 3); brass = metal(K(206, 158, 74), 2, .15); steel = metal(K(150, 156, 168), 3, .1); hair = K(196, 188, 176)
    f = headform(jaw=1.06, gaunt=.4, nose=1.15, brow=1.35); face = skin(K(206, 148, 112), K(96, 122, 138), K(150, 140, 128), age=1.0, stubble=.35, lid=.35, browtilt=.28)
    trousers(cloth(K(70, 68, 74), .5, seed=2), 1.14); boots(leather(K(86, 54, 38), 6), flat(K(34, 26, 26)), 1.5, 1.14, cuff=leather(K(108, 70, 46), 8))
    for s, n in SIDES:                                                                              # spurs
        block((s * .385, -.36, .3), (.05, .16, .04), brass, [n + 'Foot']); c = V((s * .385, -.46, .3)); add([c + V((sx, math.sin(TAU * i / 10) * (.085 if i % 2 else .04), math.cos(TAU * i / 10) * (.085 if i % 2 else .04))) for sx in (-.012, .012) for i in range(10)], [tuple(range(10)), tuple(range(19, 9, -1))] + [(i, (i + 1) % 10, 10 + (i + 1) % 10, 10 + i) for i in range(10)], brass, [n + 'Foot'], smooth=False)
    shirt = cloth(K(206, 192, 166), .3, (9, 9, 2), seed=5); wc = cloth(K(150, 96, 40), .4, (10, 10, 3), .35, seed=7)
    def waistcoat(P, N):
        c = wc(P, N); x, z = P[:, 0], P[:, 2]; vee = step(z - 4.02 - np.abs(x) * 2.6, 0, .02) * step(P[:, 1], 0, .02); c = mix(c, shirt(P, N), vee); c = mix(c, c * .4, band(z - 4.02 - np.abs(x) * 2.6, -.02, .012) * step(P[:, 1], 0, .02)); c = mix(c, c * .45, band(x, .02, .008) * (1 - vee) * step(P[:, 1], 0, .02))
        for i in range(4): c = mix(c, K(226, 184, 96), (((x + .05) / .022) ** 2 + ((z - 3.5 - i * .15) / .022) ** 2 < 1) * (P[:, 1] > 0))
        for s in (-1, 1): c = mix(c, c * .5, band(z, 3.72 + .04 * np.sign(x) * x, .012) * band(np.abs(x), .23, .08) * (P[:, 1] > 0))
        return c
    torso(waistcoat); neck(face); head(f, face)
    hp = lambda P, N: hair * (.55 + .7 * noise(P, (45, 45, 9), 2))[:, None]
    scalp(f, hp, .028, lambda z: 78 if z < .5 else 60, rows=(.12, .2, .3, .4, .5, .58, .66))
    for s in (-1, 1): c = CHIN + V((0, .375, .235)); tube([c + V((s * .0, .02, .012)), c + V((s * .06, .015, .01)), c + V((s * .125, -.03, -.035)), c + V((s * .165, -.065, -.12)), c + V((s * .185, -.075, -.175))], [.04, .048, .042, .027, .006], hp, ['Head'], n=6, density=2.4, side=(0, 1, 0))
    # neckerchief
    red = cloth(K(152, 38, 34), .4, (12, 12, 5), .6, seed=11); loft([((0, -.03, 4.86), .27, .25, .23), ((0, -.02, 4.98), .235, .235, .21), ((0, -.02, 5.1), .185, .19, .18)], red, ['UpperTorso'], n=11, density=1.4); add([V(p) for p in ((-.2, .2, 4.93), (.2, .2, 4.93), (0, .37, 4.58), (-.17, .3, 4.93), (.17, .3, 4.93), (0, .42, 4.6))], [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], red, ['UpperTorso'], density=1.4)
    # the coat
    rows = [(4.9, .33, .24, .27, 48, -.03), (4.78, .53, .31, .33, 44, -.02), (4.55, .60, .39, .37, 36), (4.2, .565, .40, .36, 34), (3.75, .475, .37, .34, 36), (3.35, .53, .41, .42, 38), (2.75, .62, .47, .53, 42), (2.05, .72, .53, .64, 46), (1.3, .8, .58, .74, 50)]
    wrap(rows, coat, BODY + ['LeftUpperLeg', 'RightUpperLeg'], n=20, inner=lining, thick=.05); sleeves(coat, 1.12, 3.0)
    for s, n in SIDES:
        d = [V((s * .975, .06, 3.14)), V((s * 1.003, .083, 2.95))]; loft([(d[0], .15, .155), (d[1], .155, .16)], cloth(K(92, 58, 38), .8, seed=14), [n + 'LowerArm'], n=9)
        # lapel
        g = []
        for z, op, wd, rf, rx in ((4.86, 42, 15, .29, .42), (4.7, 40, 28, .37, .56), (4.5, 36, 25, .42, .62), (4.2, 34, 19, .43, .59), (3.85, 34, 6, .40, .52)): g.append([(s * math.sin(rad(op + wd * t)) * rx * 1.02, math.cos(rad(op + wd * t)) * rf + .025 + .03 * t, z + .05 * t) for t in (-.12, .5, 1)])
        sheet(g, leather(K(70, 42, 32), 12), ['UpperTorso'], thick=.03, away=(0, -.2, 4.3), density=1.3)
    col = []                                                                                                    # collar, turned up
    for z, k in ((4.84, 1), (5.02, 1.0), (5.2, 1.12)): col.append([(math.sin(a) * .33 * k, -.05 + math.cos(a) * (.27 if math.cos(a) > 0 else .28) * k, z - .1 * max(0, math.cos(a))) for a in [rad(62 + 236 * j / 12) for j in range(13)]])
    sheet(col, leather(K(70, 42, 32), 12), ['UpperTorso'], thick=.04, inner=lining, away=lambda p: V((0, -.03, p.z)), density=1.3)
    # belt, holsters, cartridges
    belt(3.3, .465, .335, .365, lea, .15, brass, .12)
    for i in range(9): x = -.34 + i * .085; block((x, .345 - abs(x) ** 2 * .7, 3.3 + x * .12), (.034, .03, .13), brass, ['LowerTorso'])
    for s, n in SIDES: loft([((s * .57, .05, 3.16), .06, .15), ((s * .59, .06, 2.85), .065, .14), ((s * .59, .07, 2.5), .05, .08)], lea, ['LowerTorso', n + 'UpperLeg'], n=8, p=3, side=(1, 0, 0)); block((s * .6, -.02, 3.22), (.07, .1, .26), leather(K(60, 36, 28), 5), ['LowerTorso', n + 'UpperLeg'], R(-22))
    for i in range(5):                                                                                          # star
        pass
    c = V((-.40, .405, 4.32)); M = TR(c) @ R(-4, 0, 34) @ R(0, 8, 0); pts = [(math.sin(TAU * i / 10) * (.115 if i % 2 == 0 else .05), 0, math.cos(TAU * i / 10) * (.115 if i % 2 == 0 else .05)) for i in range(10)]; add([M @ V(p) for p in pts] + [M @ V((0, .04, 0)), M @ V((0, -.03, 0))], [(i, (i + 1) % 10, 10) for i in range(10)] + [((i + 1) % 10, i, 11) for i in range(10)], metal(K(236, 192, 96), 4, .0), ['UpperTorso'], smooth=False, density=2.2)
    for s, n in SIDES: hand(s, n, leather(K(84, 52, 36), 9))
    # hat
    felt = leather(K(78, 52, 40), 21, .8); m = TR(CHIN + V((0, -.03, .60))) @ R(-5, 4, 0) if False else TR(CHIN + V((0, -.03, .60))) @ R(-4, -5, 0); q = 20; rowsb = []
    for r, dz in ((.27, .0), (.42, .0), (.56, .02), (.68, .05)): rowsb.append([m @ V((math.sin(TAU * j / q) * r * 1.04, math.cos(TAU * j / q) * r * 1.08, dz * 1.0 + (r - .27) * (.42 * abs(math.sin(TAU * j / q)) ** 3 - .2 * abs(math.cos(TAU * j / q)) ** 3))) for j in range(q + 1)])
    sheet(rowsb, felt, ['Head'], thick=.025, inner=leather(K(52, 34, 30), 22, .3), away=lambda p: p - V((0, 0, 1)), density=1.2)
    loft([(m @ V((0, 0, -.03)), .315, .375, .375), (m @ V((0, 0, .1)), .31, .37, .365), (m @ V((0, 0, .27)), .285, .32, .33), (m @ V((0, -.01, .36)), .2, .2, .26), (m @ V((0, -.03, .33)), .07, .1, .18)], felt, ['Head'], n=12, density=1.2); loft([(m @ V((0, 0, .0)), .33, .39, .39), (m @ V((0, 0, .075)), .327, .385, .382)], leather(K(44, 28, 26), 23, .3), ['Head'], n=12, density=1.2)


# ================================================================ Scout
def path(pts, n):
    """n even steps along some points: (place, direction)."""
    pts = [V(q) for q in pts]; L = [(b - a).length for a, b in zip(pts, pts[1:])]; T = sum(L); o = []
    for i in range(n):
        t = (i + .5) / n * T; k = 0
        while k < len(L) - 1 and t > L[k]: t -= L[k]; k += 1
        o.append((pts[k].lerp(pts[k + 1], t / L[k]), (pts[k + 1] - pts[k]).normalized()))
    return o
def strap(a, b, paint, w=.1, rx=.55, rf=.4, rb=.38, n=9, back=True):
    """A strap across the chest from a to b (x, z), and up the back."""
    g = []; go = [(a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n, 1) for i in range(n + 1)]
    if back: go += [(b[0] + (a[0] - b[0]) * i / n, b[1] + (a[1] - b[1]) * i / n, -1) for i in range(1, n + 1)]
    d = V((b[0] - a[0], 0, b[1] - a[1])).normalized(); u = V((-d.z, 0, d.x)); u = u if u.z > 0 else -u
    for x, z, f in go: y = (rf if f > 0 else rb) * math.sqrt(max(.05, 1 - (x / rx) ** 2)); g.append([V((x, f * y, z)) + u * k * w / 2 for k in (-1, 0, 1)])
    sheet(g, paint, ['UpperTorso', 'LowerTorso'], thick=.03, away=lambda p: V((0, 0, p.z)), density=1.2)


def scout():
    blue, dark = cloth(K(52, 84, 118), .7, seed=31, depth=.6), cloth(K(34, 46, 66), .2, seed=32); lea, lea2 = leather(K(104, 72, 48), 33), leather(K(66, 46, 38), 34); brass, steel = metal(K(196, 150, 76), 35, .15), metal(K(140, 146, 158), 36, .2); linen = cloth(K(190, 176, 148), .3, (10, 10, 4), .5, seed=37)
    f = headform(jaw=.95, gaunt=.35, nose=.92, brow=.95); face = skin(K(196, 142, 110), K(74, 128, 140), K(46, 32, 28), stubble=.7, lid=.34, browtilt=.34, scar=True)
    trousers(cloth(K(66, 60, 58), .6, seed=38), 1.04); boots(lea2, flat(K(30, 24, 24)), 1.62, 1.06, cuff=lea)
    for s, n in SIDES:
        for z in (1.2, .92, .64): loft([((s * .37, -.025, z - .03), .2 - (1.2 - z) * .05, .2 - (1.2 - z) * .04, .225 - (1.2 - z) * .05), ((s * .37, -.025, z + .03), .2 - (1.2 - z) * .05, .2 - (1.2 - z) * .04, .225 - (1.2 - z) * .05)], lea, [n + 'LowerLeg'], n=9)
    s, n = 1, 'Right'; loft([((s * .36, .1, 1.95), .1, .13, .02), ((s * .362, .12, 1.72), .14, .16, .02), ((s * .365, .1, 1.5), .09, .13, .02)], lea, [n + 'LowerLeg', n + 'UpperLeg'], n=8)
    jer = leather(K(96, 70, 52), 40)
    def jerkin(P, N):
        c = jer(P, N); x, y, z = P.T; F = y > 0; v = step(z - 4.3 - np.abs(x) * 1.7, 0, .02) * F; c = mix(c, linen(P, N), v); c = mix(c, c * .35, band(x, .035, .006) * (1 - v) * F); c = mix(c, K(196, 176, 140), F * (1 - v) * (np.abs(x) < .06) * (np.abs(((z * 7) % 1) - .5) < .13)); c = mix(c, c * .5, band(np.abs(x), .3, .008) * F); return c
    torso(jerkin, .98)
    g = [(3.5, .43, .32, .33, 14), (3.2, .47, .35, .37, 17), (2.75, .53, .40, .43, 20)]; wrap(g, jerkin, BODY + ['LeftUpperLeg', 'RightUpperLeg'], n=14, inner=dark, thick=.04)
    sleeves(blue, 1.0); neck(face); head(f, face); hp = lambda P, N: K(52, 36, 30) * (.6 + .8 * noise(P, (40, 40, 9), 2))[:, None]
    scalp(f, hp, .016, lambda z: 74 if z < .55 else (40 if z < .62 else 16), rows=(.3, .4, .5, .58, .65, .72, .78)); 
    for x, dx, dz in ((-.1, .05, -.1), (-.02, .06, -.13), (.07, .05, -.09)): a = CHIN + V((x, .3, .70)); tube([a, a + V((dx * .4, .045, dz * .4)), a + V((dx, .05, dz))], [.05, .035, .006], hp, ['Head'], n=5, density=2)
    hood(blue, dark, .29, 1.0); cowl(blue, dark, 1.0, 4.42, lambda j: -.05 * (j % 2))
    # scarf in the neck, with its ends down his back
    sc = cloth(K(104, 146, 168), .5, (12, 12, 6), .7, seed=41); loft([((0, .0, 4.98), .27, .28, .26), ((0, .01, 5.1), .285, .31, .27), ((0, .02, 5.22), .22, .25, .2)], sc, ['UpperTorso', 'Head'], n=11, density=1.4)
    sheet([[(x + w * k, -.44 - i * .06 - (.05 if i % 2 else 0), z) for k in (-1, 0, 1)] for i, (x, z, w) in enumerate(((.05, 4.95, .1), (.08, 4.5, .13), (.12, 4.05, .15), (.13, 3.55, .16)))], sc, ['UpperTorso'], away=(0, 0, 4.4))
    # cape: short, and torn along the bottom
    wrap([(4.86, .42, .2, .33, 84), (4.6, .70, .3, .43, 86), (4.1, .74, .3, .54, 92), (3.5, .70, .3, .64, 98), (2.9, .72, .3, .74, 102)], blue, ['UpperTorso', 'LowerTorso'], n=14, jag=lambda i, j, a: (-.22 if j % 3 == 1 else .06 * (j % 2)) if i == 4 else 0, inner=dark, thick=.035)
    belt(3.42, .455, .345, .355, lea2, .11, brass, -.1); belt(3.27, .485, .365, .38, lea, .08, None, .22); strap((-.44, 4.72), (.42, 3.55), lea2, .11)
    for x, z in ((-.36, 3.2), (.3, 3.3)): block((x, .37 - abs(x) * .22, z), (.17, .12, .2), lea, ['LowerTorso'], R(0, 0, -x * 70)); block((x, .385 - abs(x) * .22, z + .07), (.18, .13, .07), lea2, ['LowerTorso'], R(0, 0, -x * 70))
    for k in range(3):                                                                                      # rope at his hip
        c = V((-.62 - k * .035, -.02 + k * .02, 2.95)); L = [c + V((math.sin(TAU * i / 12) * .02, math.sin(TAU * i / 12) * (.17 + .01 * k), math.cos(TAU * i / 12) * (.25 - .015 * k))) for i in range(13)]; tube(L, .032, lambda P, N: K(176, 150, 108) * (.6 + .55 * ((P[:, 1] * 22 + P[:, 2] * 22) % 1))[:, None], ['LowerTorso', 'LeftUpperLeg'], n=5, side=(1, 0, 0))
    # bracers, and the grapple on his left arm
    for s, n in SIDES: loft([((s * .905, .005, 3.5), .15, .155), ((s * .95, .04, 3.25), .14, .145), ((s * .99, .072, 3.02), .125, .13)], lea2, [n + 'LowerArm'], n=9)
    m = TR((-.95, .04, 3.26)) @ R(6, 6, 0); B = ['LeftLowerArm']; block(m @ V((-.16, .02, 0)), (.1, .2, .46), steel, B, R(6, 6)); loft([(m @ V((-.2, .02, .1)), .13, .13), (m @ V((-.29, .02, .1)), .13, .13)], brass, B, n=10, side=(0, 1, 0)); tube([m @ V((-.24, .02, -.02)), m @ V((-.24, .02, -.34))], .045, steel, B, n=6)
    for a in range(3): d = V((math.cos(TAU * a / 3), math.sin(TAU * a / 3), 0)); c = V((-.24, .02, -.34)); tube([m @ (c + V((0, 0, .02))), m @ (c + d * .09 + V((0, 0, -.09))), m @ (c + d * .14 + V((0, 0, .0))), m @ (c + d * .12 + V((0, 0, .06)))], [.022, .022, .018, .003], steel, B, n=5, side=(.37, .51, .77))
    for s, n in SIDES: hand(s, n, lea2)


# ================================================================ Gunner
def gunner():
    green, gdark = cloth(K(70, 86, 52), .6, (9, 9, 2.2), seed=51, depth=.55), cloth(K(48, 54, 40), .3, seed=52); st, st2 = metal(K(116, 120, 130), 53, .75), metal(K(78, 80, 90), 54, .9); brass, cop = metal(K(196, 146, 66), 55, .1), metal(K(178, 92, 52), 56, 0); lea = leather(K(84, 56, 40), 57); w = 1.2
    trousers(gdark, 1.26); boots(st2, flat(K(28, 24, 26)), 1.5, 1.3, cuff=st)
    for s, n in SIDES:
        loft([((s * .37, .06, 1.98), .1, .16, .04), ((s * .37, .1, 1.74), .19, .2, .04), ((s * .37, .06, 1.46), .13, .17, .04)], st, [n + 'LowerLeg', n + 'UpperLeg'], n=8)
        for k, (z, x, y) in enumerate(((3.08, .40, .30), (2.82, .43, .345), (2.56, .45, .375))): sheet([[(s * (x * .1 + .52 * math.sin(rad(a)) * (1 + k * .06)), y * math.cos(rad(a)) + .06, z + dz) for a in (4, 30, 58, 84, 108)] for dz in (.17, -.15)], (st, st2)[k % 2], ['LowerTorso', n + 'UpperLeg'], thick=.04, away=(0, -.1, z))
    quilt = lambda P, N: mix(green(P, N), green(P, N) * .55, np.maximum(band((P[:, 0] * 6 + P[:, 2] * 6) % 1, .5, .04, .05), band((P[:, 0] * 6 - P[:, 2] * 6) % 1, .5, .04, .05)) * .8)
    torso(quilt, w * .98, .03); sleeves(quilt, 1.32)
    # tabard: long, frayed, a skull on it
    def tab(P, N):
        c = green(P, N) * 1.1; x, z = P[:, 0], P[:, 2]; e = .23 - np.abs(x); c = mix(c, K(186, 150, 70) * .9, band(e, .035, .014)); u = np.abs(x) / .95; k = (((u / .115) ** 2 + ((z - 2.86) / .12) ** 2) < 1) | ((u < .07) & (z < 2.81) & (z > 2.66)); eye = ((u - .05) / .03) ** 2 + ((z - 2.84) / .035) ** 2 < 1; t = (z < 2.735) & ((np.abs(((x * 32) % 1) - .5)) > .32) & (u < .07); return mix(c, K(208, 198, 172) * (.8 + .3 * noise(P, 14, 5))[:, None], (k & ~eye & ~t & ~((u < .018) & (z > 2.74) & (z < 2.79))) * 1.0)
    bp = [((0, .02, 3.55), .47, .35, .33), ((0, .02, 3.85), .52, .41, .35), ((0, .02, 4.25), .62, .47, .39), ((0, 0, 4.58), .60, .42, .39), ((0, -.02, 4.8), .43, .31, .31), ((0, -.02, 4.92), .27, .24, .24)]; loft(bp, st, BODY, n=14)
    sheet([[(x, y, z) for x in (-.23, -.08, .08, .23)] for y, z in ((.47, 4.6), (.525, 4.3), (.505, 4.0), (.48, 3.7), (.475, 3.4), (.48, 2.9), (.50, 2.35))], tab, ['UpperTorso', 'LowerTorso'], thick=.03, away=(0, 0, 3.7), density=1.3)
    loft([((0, 0, 4.84), .34, .3, .3), ((0, 0, 5.0), .27, .27, .27), ((0, .01, 5.16), .285, .31, .28)], st2, ['UpperTorso', 'Head'], n=12)
    belt(3.42, .52, .45, .40, lea, .17, brass)
    # fur over the shoulders
    fur = lambda P, N: K(112, 90, 70) * (.35 + 1.15 * noise(P, (34, 34, 8), 6))[:, None]; g = []
    for i, (z, k) in enumerate(((5.12, .62), (5.06, .85), (4.88, 1.1), (4.68, 1.2))): g.append([(math.sin(rad(a)) * .60 * k, -.04 + math.cos(rad(a)) * .42 * k, z + (-.13 if i == 3 and j % 2 else 0) + (.04 if i == 1 and j % 2 else 0)) for j, a in enumerate([70 + 220 * j / 18 for j in range(19)])])
    sheet(g, fur, ['UpperTorso'], thick=.07, away=(0, 0, 4.3))
    # pauldrons
    for s, n in SIDES:
        for k, (r, z, x) in enumerate(((.25, 4.18, .78), (.295, 4.38, .75), (.34, 4.6, .70))):
            g = [[(s * (x + math.sin(rad(b)) * r * 1.02 * q), -.015 + math.cos(rad(b)) * r * 1.12 * q, z + dz) for b in (-24, 4, 32, 62, 90, 118, 148, 176, 204)] for q, dz in ((1.04, -.12), (.99, .04), (.76, .19), (.3, .27))]; sheet(g, (st2, st, st)[k], [n + 'UpperArm', 'UpperTorso'] if k == 2 else [n + 'UpperArm'], thick=.035, away=(s * x, 0, z - .1))
        tube([(s * .86, -.02, 4.8), (s * .95, -.02, 4.92), (s * .98, -.02, 5.08)], [.06, .04, .004], flat(K(196, 184, 156)), [n + 'UpperArm', 'UpperTorso'], n=6)
        loft([((s * .9, .0, 3.56), .19, .2), ((s * .945, .035, 3.28), .165, .17), ((s * .985, .07, 3.04), .145, .15), ((s * .995, .075, 2.96), .165, .17)], st, [n + 'LowerArm'], n=9); loft([((s * .85, -.05, 3.95), .1, .12, .16), ((s * .86, -.07, 3.8), .17, .15, .2), ((s * .87, -.05, 3.66), .1, .12, .15)], st2, [n + 'UpperArm', n + 'LowerArm'], n=8); hand(s, n, st2)
    # helm
    hl = metal(K(108, 112, 122), 60, .7)
    def helm(P, N):
        c = hl(P, N); q = P - np.array(CHIN); x, y, z = q.T; ax = np.abs(x); F = y > .06; c = mix(c, brass(P, N), F * band(x, .0, .026) * (z < .72)); c = mix(c, brass(P, N), F * band(z, .425, .062) * (ax < .29)); c = mix(c, K(8, 6, 8), F * band(z, .425, .021, .003) * (ax < .245) * (ax > .02))
        for hx in (.07, .115, .16):
            for hz in (.27, .2, .13): c = mix(c, K(10, 8, 10), F * ((((ax - hx) / .014) ** 2 + ((z - hz) / .02) ** 2) < 1))
        for hx in (.05, .13, .21): c = mix(c, c * 1.8, F * (((ax - hx) / .012) ** 2 + ((z - .5) / .012) ** 2 < 1))
        c = mix(c, c * .4, band(z, .705, .006)); d = band(x * .8 + z, .62, .006, .006) * F * (x > .02); return mix(c, c * 1.7, d)
    c = CHIN; loft([(c + V((0, .0, -.08)), .27, .33, .29), (c + V((0, .0, .1)), .30, .385, .335), (c + V((0, 0, .42)), .318, .40, .37), (c + V((0, 0, .7)), .305, .365, .36), (c + V((0, -.02, .86)), .22, .25, .27), (c + V((0, -.02, .93)), .08, .1, .11)], helm, ['Head'], n=14, density=2.2)
    # rounds across him, and the drum they come from
    pts = [(-.36, -.46, 4.72), (-.44, -.1, 4.98), (-.42, .26, 4.82), (-.24, .485, 4.45), (.05, .53, 4.1), (.3, .47, 3.82), (.5, .28, 3.62), (.56, -.02, 3.55), (.48, -.34, 3.6)]
    for p, d in path(pts, 30):
        o = V((p.x * .6, p.y, .9 if p.z > 4.85 else 0)).normalized(); u = d.cross(o).normalized(); u = u if u.z + u.x * .3 > 0 else -u; tube([p - u * .11, p + u * .05], .036, brass, ['UpperTorso'], n=6, side=tuple(d)); tube([p + u * .05, p + u * .08, p + u * .14], [.03, .026, .004], cop, ['UpperTorso'], n=6, side=tuple(d)); block(p - o * .02 - u * .03, (.05, .05, .05), st2, ['UpperTorso'])
    loft([((0, -.42, 4.1), .43, .43), ((0, -.78, 4.1), .43, .43)], green, ['UpperTorso'], n=14); loft([((0, -.40, 4.1), .45, .45), ((0, -.46, 4.1), .45, .45)], st2, ['UpperTorso'], n=14); loft([((0, -.74, 4.1), .45, .45), ((0, -.81, 4.1), .45, .45)], st2, ['UpperTorso'], n=14); loft([((0, -.8, 4.1), .16, .16), ((0, -.86, 4.1), .12, .12)], brass, ['UpperTorso'], n=8)


# ================================================================ Warlock
def warlock():
    pur, black = cloth(K(74, 48, 104), .5, (8, 8, 1.2), seed=71, depth=.7), cloth(K(38, 32, 50), .3, (9, 9, 1.4), seed=72, depth=.7); gold = metal(K(196, 150, 72), 73, .1); lea = leather(K(62, 42, 40), 74); trim = K(186, 142, 66)
    def edged(col, z0, wide=.05, open_=None):
        def f(P, N):
            c = col(P, N); z = P[:, 2]; a = np.arctan2(P[:, 0], P[:, 1]); t = trim * (.75 + .5 * noise(P, 12, 4))[:, None]; c = mix(c, t, band(z, z0 + .09, .022)); c = mix(c, t, band(z, z0 + .25, .012)); k = ((a * 11) % 1) - .5; c = mix(c, t, (np.abs(k) * .12 + np.abs(z - z0 - .17) < .035) * 1.0); return c
        return f
    f = headform(jaw=.9, gaunt=1.0, nose=1.05, brow=1.2); face = skin(K(158, 142, 140), brow=K(70, 62, 66), age=.8, lid=1.0, browtilt=.3, lips=K(104, 78, 84)); dimf = lambda P, N: face(P, N) * (.42 + .5 * step(-(P[:, 2] - CHIN.z), -.45, -.05))[:, None]
    boots(lea, flat(K(24, 20, 26)), 1.4, 1.05); neck(dimf); head(f, dimf)
    # under-robe, then the robe over it
    loft([((0, 0, 3.6), .4, .3, .29), ((0, 0, 3.0), .46, .36, .36), ((0, 0, 2.0), .56, .44, .46), ((0, 0, .75), .68, .54, .58), ((0, 0, .22), .73, .58, .64)], edged(black, .22), LEGS + ['LeftLowerLeg', 'RightLowerLeg'], n=14); torso(black)
    fr = lambda i, j, a: (-.10 if j % 4 == 2 else .03 * (j % 2)) if i == 6 else 0
    wrap([(4.86, .4, .26, .28, 30), (4.5, .58, .40, .38, 26), (3.9, .47, .36, .34, 24), (3.4, .49, .38, .40, 26), (2.6, .60, .48, .54, 30), (1.5, .74, .58, .70, 34), (.42, .86, .66, .84, 37)], edged(pur, .42), BODY + ['LeftUpperLeg', 'RightUpperLeg', 'LeftLowerLeg', 'RightLowerLeg'], n=20, jag=fr, inner=black, thick=.04)
    for s in (-1, 1):                                                                                       # gold down both edges
        g = [[(s * math.sin(rad(op + k)) * rx * 1.015, math.cos(rad(op + k)) * rf * 1.02 + .005, z) for k in (-1, 5)] for z, rx, rf, op in ((4.7, .5, .345, 28), (4.3, .54, .39, 25), (3.9, .47, .36, 24), (3.4, .49, .38, 26), (2.6, .60, .48, 30), (1.5, .74, .58, 34), (.46, .855, .655, 37))]; sheet(g, gold, BODY + ['LeftUpperLeg', 'RightUpperLeg', 'LeftLowerLeg', 'RightLowerLeg'], thick=.02, away=(0, 0, 2.6))
    sleeves(pur, 1.1, 3.0, .11); 
    for s, n in SIDES: a, b = V((s * .985, .062, 3.07)), V((s * .999, .074, 2.985)); loft([(a, .236, .242, .28), (b, .246, .25, .295)], gold, [n + 'LowerArm'], n=10); loft([(b + V((0, 0, .01)), .22, .225, .265), (b - V((0, 0, .008)), .22, .225, .265)], flat(K(14, 10, 18)), [n + 'LowerArm'], n=10); hand(s, n, skin(K(150, 134, 134), paint_eyes=False))
    # stole over the shoulders, points and all
    pts = lambda j: -.26 if j % 2 else .02
    cowl(edged(pur, 4.36), black, 1.04, 4.42, pts); hood(pur, flat(K(16, 12, 22)), .40, 1.05, .0, .10)
    g = []
    for d, k in ((.455, 1.0), (.425, 1.05)): g.append([CHIN + V((math.sin(rad(t)) * .297 * k * 1.05 * (1 if abs(t) < 105 else 1 - (abs(t) - 105) / 150), d + .05 * math.cos(rad(t)) - .10 * max(0, -math.cos(rad(t))), .43 + math.cos(rad(t)) * .42 * k * 1.05)) for t in [-150 + 300 * j / 16 for j in range(17)]])
    sheet(g, gold, ['Head', 'UpperTorso'], thick=.025, away=lambda p: CHIN + V((0, p.y - CHIN.y, .42)), density=1.4)
    vio = lambda P, N: np.ones((len(P), 3)) * K(176, 92, 255)
    for s in (-1, 1): e = CHIN + V((s * .108, .325, .415)); add([e + V((s * x, y, z)) for x, y, z in ((-.045, .012, -.012), (-.01, .02, .012), (.045, -.004, .024), (.05, -.012, .006), (.0, .012, -.016))] + [e + V((0, -.05, 0))], [(0, 1, 2, 3, 4)] + [(i, 5, (i + 1) % 5) for i in range(5)], vio, ['Head'], smooth=False, glow=True)
    # the eye he wears
    c = V((0, .46, 4.36)); add([c + V((x, y, z)) for y in (-.03, .025) for x, z in ((-.17, 0), (-.08, .075), (.08, .075), (.17, 0), (.08, -.075), (-.08, -.075))], [tuple(range(6)), tuple(range(11, 5, -1))] + [(i, (i + 1) % 6, 6 + (i + 1) % 6, 6 + i) for i in range(6)], gold, ['UpperTorso'], smooth=False, density=1.6); loft([(c + V((0, .02, 0)), .055, .055), (c + V((0, .055, 0)), .035, .035)], lambda P, N: mix(vio(P, N), K(20, 6, 30), np.abs(P[:, 0]) < .012), ['UpperTorso'], n=8, glow=True)
    for s in (-1, 1): tube([(s * .15, .45, 4.4), (s * .24, .40, 4.7), (s * .22, .33, 4.95)], .018, gold, ['UpperTorso'], n=4)
    # rope belt, a chained book, bones and a bottle
    belt(3.45, .52, .42, .43, lea, .13, gold); m = TR((-.62, .06, 2.78)) @ R(4, 7, 0); red = leather(K(112, 34, 38), 77); B = ['LowerTorso', 'LeftUpperLeg']
    pg = lambda P, N: K(204, 188, 150) * (.7 + .35 * ((P[:, 0] * 60) % 1))[:, None]; q = R(4, 7, 0); block(m @ V((0, .0, 0)), (.13, .37, .5), pg, B, q); block(m @ V((-.08, 0, 0)), (.035, .42, .56), red, B, q); block(m @ V((.08, 0, 0)), (.035, .42, .56), red, B, q); block(m @ V((0, -.21, 0)), (.19, .035, .56), red, B, q); block(m @ V((-.105, .02, 0)), (.02, .13, .16), gold, B, q)
    for z in (-.23, .23):
        for y in (.17, ): block(m @ V((-.1, y, z)), (.02, .09, .09), gold, B, q)
    tube([(-.5, .1, 3.42), (-.6, .12, 3.2), (-.62, .08, 3.05)], .02, gold, B, n=4)
    for i, (x, y, L) in enumerate(((.5, .28, .3), (.56, .18, .42), (.6, .06, .34))): tube([(x, y, 3.4), (x + .05, y + .03, 3.4 - L * .5), (x + .06, y + .03, 3.4 - L)], .008, lea, ['LowerTorso'], n=4); block((x + .06, y + .03, 3.36 - L), (.06, .05, .09), flat(K(204, 194, 168)), ['LowerTorso', 'RightUpperLeg'])


HERO = dict(Scout=scout, Sheriff=sheriff, Gunner=gunner, Warlock=warlock)
POSE = dict(Scout={'UpperTorso': (-4, 0, -10), 'Head': (2, 0, 12), 'RightUpperArm': (10, -3, 0), 'RightLowerArm': (52, 0, 18), 'LeftUpperArm': (4, 4, 0), 'LeftLowerArm': (24, 0, -20), 'RightUpperLeg': (-7, -5, 0), 'RightLowerLeg': (-8, 0, 0), 'LeftUpperLeg': (16, 6, 0), 'LeftLowerLeg': (-16, 0, 0), 'RightFoot': (15, 5, -14), 'LeftFoot': (0, -6, 10)},
    Gunner={'UpperTorso': (0, 0, 9), 'Head': (0, 0, -4), 'RightUpperArm': (4, -8, 0), 'RightLowerArm': (56, 0, 26), 'LeftUpperArm': (18, 6, 0), 'LeftLowerArm': (62, 0, -44), 'RightUpperLeg': (2, -9, 0), 'LeftUpperLeg': (5, 10, 0), 'LeftLowerLeg': (-8, 0, 0), 'RightFoot': (-2, 9, -16), 'LeftFoot': (3, -10, 18)},
    Warlock={'UpperTorso': (0, 0, 6), 'Head': (5, 0, -4), 'RightUpperArm': (8, -5, 0), 'RightLowerArm': (50, 0, 12), 'LeftUpperArm': (14, 8, 0), 'LeftLowerArm': (76, 0, -22), 'RightUpperLeg': (2, -3, 0), 'LeftUpperLeg': (2, 3, 0)},Sheriff={'UpperTorso': (0, 0, 8), 'Head': (-3, 0, 6), 'RightUpperArm': (6, -3, 0), 'RightLowerArm': (34, 0, 14), 'LeftUpperArm': (-10, 7, 0), 'LeftLowerArm': (38, 0, -52), 'RightUpperLeg': (3, -5, 0), 'LeftUpperLeg': (6, 7, 0), 'LeftLowerLeg': (-10, 0, 0), 'RightFoot': (-3, 5, -10), 'LeftFoot': (4, -7, 14)})
GUN = dict(Scout=('Pistol', .42, (-46, 0, 0)), Gunner=('SMG', .5, (-52, 0, 8)), Warlock=('Seekers', .44, (-52, 0, 0)), Sheriff=('Revolver', .37, (-58, 0, 0)))
