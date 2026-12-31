"""
The pictures of the gamepasses and Robux products, made out of the real eggs, pets and shop models.

    blender -b --python tools/blender_pass_icons.py -- --out DIR [--only VIP,DoubleCoins] [--log FILE]

Writes one PNG each, 512 square. Roblox shows them cut to a circle,
so nothing that matters goes in the corners. See "Egg passes" in MonetizationConfig.
"""
import bpy, math, sys, os, traceback
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blender_goblin as g
import blender_pets as p
import blender_shop as shop
from blender_goblin import R, V
from mathutils import Matrix
import numpy as np

T, S = Matrix.Translation, lambda k: Matrix.Scale(k, 4)
SIZE = 1024
FONT = "C:/Windows/Fonts/ariblk.ttf"
lin = lambda x: x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4
glowing = []


def paint(name, col=None, glow=0, rough=.42):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; b = nt.nodes["Principled BSDF"]; b.inputs["Roughness"].default_value = rough
    if col: b.inputs["Base Color"].default_value = (*[lin(c / 255) for c in col], 1)
    else: v = nt.nodes.new("ShaderNodeVertexColor"); v.layer_name = "C"; nt.links.new(v.outputs[0], b.inputs["Base Color"])
    if glow: b.inputs["Emission Color"].default_value = (*[lin(c / 255) for c in col], 1); b.inputs["Emission Strength"].default_value = glow
    return m


def model(make):
    """A pet or an egg, as {piece: mesh}."""
    g.pieces.clear(); p.who = make.__name__; p.SPOT[p.who] = (0, 0, 0); make(); out = {}
    for name, faces in g.finish().items():
        me = bpy.data.meshes.new(name); me.from_pydata([q for f in faces for q in f[0]], [], [(i * 3, i * 3 + 1, i * 3 + 2) for i in range(len(faces))])
        a = me.color_attributes.new("C", "FLOAT_COLOR", "CORNER")
        for i, c in enumerate(c for f in faces for c in f[2]): a.data[i].color = (*[lin(x) for x in c], 1)
        me.materials.append(paint(name)); out[name.split("_")[1]] = me
    return out


def put(me, m):
    o = bpy.data.objects.new("o", me); o.matrix_world = m; bpy.context.scene.collection.objects.link(o); return o
def egg(meshes, m, lift=None):
    put(meshes["Bottom"], m); put(meshes["Top"], m @ (lift or Matrix.Identity(4)))
def ball(at, r, col, glow):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=at); bpy.context.object.data.materials.append(paint("ball", col, glow))
def lamp(at, col, e):
    l = bpy.data.lights.new("p", "POINT"); l.energy = e; l.color = [lin(c / 255) for c in col]; l.shadow_soft_size = .4; o = bpy.data.objects.new("p", l); o.location = at; bpy.context.scene.collection.objects.link(o)


def words(text, at, size, face, side):
    # The camera looks along -y, so words are stood up and turned to face it.
    for grow, deep, y, col, glow in ((.1, .16, -.12, (34, 16, 44), 0), (0, .16, .1, face, .28)):
        c = bpy.data.curves.new("t", "FONT"); c.body = text; c.font = bpy.data.fonts.load(FONT, check_existing=True); c.size = size; c.align_x = "CENTER"; c.align_y = "CENTER"
        c.extrude = deep; c.offset = grow * size * .55; c.bevel_depth = .03 * size; c.bevel_resolution = 3; c.shear = .12; c.space_character = .95; c.materials.append(paint("t", col, glow, .3))
        put(c, T((at[0], at[1] + y, at[2])) @ R(0, 0, 180) @ R(90, 0, 0) @ R(0, 0, 4))


def arrows(r, w, col, edge):
    """Two arrows chasing each other round the picture."""
    for grow, y, c, glow in ((.13, -.1, edge, 0), (0, .1, col, .3)):
        for turn in (0, 180):
            pts = []; a0, a1 = 62, 168; n = 28
            for k in range(n + 1): q = math.radians(a0 + (a1 - a0) * k / n); pts.append(((r + w / 2 + grow) * math.cos(q), (r + w / 2 + grow) * math.sin(q)))
            head = [((r + w * 1.05 + grow * 1.6), a1 - grow * 22), (r, a1 + 23 + grow * 30), ((r - w * 1.05 - grow * 1.6), a1 - grow * 22)]
            pts += [(k * math.cos(math.radians(q)), k * math.sin(math.radians(q))) for k, q in head]
            for k in range(n, -1, -1): q = math.radians(a0 + (a1 - a0) * k / n); pts.append(((r - w / 2 - grow) * math.cos(q), (r - w / 2 - grow) * math.sin(q)))
            if grow: q = math.radians(a0 - 3); pts[0] = ((r + w / 2 + grow) * math.cos(q), (r + w / 2 + grow) * math.sin(q)); pts[-1] = ((r - w / 2 - grow) * math.cos(q), (r - w / 2 - grow) * math.sin(q))
            cu = bpy.data.curves.new("a", "CURVE"); cu.dimensions = "2D"; cu.fill_mode = "BOTH"; cu.extrude = .14; cu.bevel_depth = .05; cu.bevel_resolution = 3; s = cu.splines.new("POLY"); s.points.add(len(pts) - 1)
            for k, (x, z) in enumerate(pts): s.points[k].co = (x, z, 0, 1)
            s.use_cyclic_u = True; cu.materials.append(paint("a", c, glow, .3)); put(cu, T((0, y - .6, 2.1)) @ R(0, turn, 0) @ R(0, 0, 180) @ R(90, 0, 0))


def Triple():
    a, b, c = model(p.ForestEgg), model(p.MoonEgg), model(p.SunEgg)
    egg(a, T((1.72, -.7, .95)) @ R(0, 14, 16) @ S(.86)); egg(b, T((-1.72, -.7, .95)) @ R(0, -14, -16) @ S(.86))
    egg(c, T((0, .6, .95)) @ R(0, 0, 0) @ S(1), T((0, -.1, .42)) @ T((0, 0, 1.75)) @ R(-9, -7, 0) @ T((0, 0, -1.75)))
    ball((0, .5, 2.72), .92, (255, 236, 150), 5); lamp((0, 1.7, 3.0), (255, 214, 110), 60)
    words("3x", (0, 2.5, .78), 2.15, (255, 205, 60), None)
    return (118, 52, 190), (38, 12, 78), (255, 214, 120)


def Auto():
    e, f = model(p.MoonEgg), model(p.Dragon)
    k = S(.9); egg(e, T((0, 0, .95)) @ k, T((.35, -.5, 1.3)) @ T((0, 0, 1.75)) @ R(-10, 18, 0) @ T((0, 0, -1.75)))
    for me in f.values(): put(me, T((0, .1, 1.5)) @ R(0, 0, 10) @ S(.56))
    ball((0, -.1, 2.1), .8, (220, 255, 150), 3); lamp((0, 1.7, 2.4), (210, 255, 150), 50)
    arrows(2.5, .44, (255, 214, 70), (26, 40, 30))
    words("AUTO", (0, 2.6, .62), 1.12, (255, 255, 255), None)
    return (44, 168, 104), (8, 52, 58), (226, 255, 150)


def prop(make, size, at, turn=(0, 0, 0)):
    """Something from the shop, so many units across at its widest, with its middle at `at`."""
    m = model(make); pts = [v.co for me in m.values() for v in me.vertices]
    lo = [min(q[i] for q in pts) for i in range(3)]; hi = [max(q[i] for q in pts) for i in range(3)]
    k = size / max(hi[0] - lo[0], hi[2] - lo[2]); mid = V([(a + b) / 2 for a, b in zip(lo, hi)])
    for me in m.values(): put(me, T(at) @ R(*turn) @ S(k) @ T(-mid))


def Vip():
    prop(shop.Crown, 4.1, (0, 0, 2.75), (12, 0, 14)); lamp((0, 2.2, 3.4), (255, 220, 150), 60)
    words("VIP", (0, 2.5, .78), 1.95, (255, 205, 60), None)
    return (206, 40, 74), (74, 8, 42), (255, 214, 130)


def Coins():
    prop(shop.CoinPile, 4.3, (0, 0, 2.55), (8, 0, 14)); lamp((0, 2.2, 3.4), (255, 220, 150), 50)
    words("2x", (0, 2.5, .8), 2.15, (255, 255, 255), None)
    return (28, 128, 206), (10, 30, 92), (190, 236, 255)


def Luck():
    prop(shop.LuckyEgg, 4.3, (0, -.1, 2.86), (6, 0, 12)); lamp((0, 2.2, 3.6), (225, 255, 170), 60)
    words("1.5x", (0, 2.6, .74), 1.6, (255, 205, 60), None)
    return (30, 158, 88), (5, 48, 48), (206, 255, 150)


# What is bought again and again: the thing itself, its size, the words and the colours.
GOLDEN, GREEN, PINKISH, VIOLET = ((214, 132, 24), (92, 40, 8), (255, 226, 130)), ((30, 146, 78), (6, 52, 44), (190, 255, 150)), ((214, 58, 104), (80, 10, 52), (255, 190, 210)), ((122, 62, 206), (38, 14, 88), (226, 180, 255))
def product(make, size, text, big, look, face=(255, 205, 60), turn=(8, 0, 14), z=2.65):
    def made():
        prop(make, size, (0, 0, z), turn); lamp((0, 2.2, 3.4), (255, 220, 150), 45); words(text, (0, 2.5, .72), big, face, None)
        return look
    return made
PRODUCTS = {
    "StarterBundle": product(p.Axolotl, 4.3, "BUNDLE", 1.0, VIOLET, turn=(4, 0, 16), z=2.75),
    "Coins50k": product(shop.CoinBag, 3.3, "50K", 1.5, GOLDEN, (255, 255, 255)), "Coins150k": product(shop.CoinPile, 4.0, "150K", 1.4, GOLDEN, (255, 255, 255)),
    "Coins500k": product(shop.CoinChest, 4.0, "500K", 1.4, GOLDEN, (255, 255, 255)), "Coins1500k": product(shop.Treasure, 4.7, "1.5M", 1.5, GOLDEN, (255, 255, 255)),
    "CoinBoost1H": product(shop.CoinPotion, 2.7, "2x 1H", 1.2, GOLDEN, (255, 255, 255), z=2.75), "PetBoost1H": product(shop.PetPotion, 2.7, "+25% 1H", .95, PINKISH, (255, 255, 255), z=2.75),
    "LuckBoost1H": product(shop.LuckPotion, 2.7, "LUCK 1H", .95, GREEN, (255, 255, 255), z=2.75), "AllBoosts1H": product(shop.Gift, 3.3, "ALL 3", 1.25, VIOLET, (255, 255, 255)),
}


# One of each thing on Fergus's shelves, and the trails and auras, which are only colours.
PRODUCTS.update({
    "ShelfCoinBoost": product(shop.CoinPotion, 3.1, "2x", 1.7, GOLDEN, (255, 255, 255), z=2.8), "ShelfLuckBoost": product(shop.LuckPotion, 3.1, "LUCK", 1.35, GREEN, (255, 255, 255), z=2.8),
    "ShelfPetBoost": product(shop.PetPotion, 3.1, "+25%", 1.4, PINKISH, (255, 255, 255), z=2.8), "ShelfExperience": product(shop.StarPotion, 3.1, "XP", 1.7, ((40, 96, 214), (10, 24, 92), (180, 226, 255)), (255, 255, 255), z=2.8),
    "ShelfSecondWind": product(shop.WingHeart, 4.3, "UNDYING", .95, ((200, 44, 66), (74, 8, 36), (255, 190, 180)), (255, 255, 255)), "ShelfHeadStart": product(shop.WingBoot, 3.7, "+1", 1.8, GOLDEN, (255, 255, 255)),
    "ShelfReroll": product(shop.Dice, 3.3, "REROLL", 1.1, VIOLET, (255, 255, 255)),
})


def ribbon(cols, a, b, c, wide, glow=.25):
    """A sweep of light along a bend from a to c, thin at the far end."""
    n = 60; a, b, c = V(a), V(b), V(c); vs, fs = [], []; at = lambda t: a * (1 - t) ** 2 + b * 2 * t * (1 - t) + c * t * t
    for i in range(n + 1):
        t = i / n; d = (at(min(t + .01, 1)) - at(max(t - .01, 0))).normalized(); up = V((-d.z, 0, d.x)); w = wide * (1 - t) ** .7 * min(1, .35 + t * 6)
        for y in (-.1, .1): vs += [tuple(at(t) + up * w + V((0, y, 0))), tuple(at(t) - up * w + V((0, y, 0)))]
    for i in range(n):
        q, r = i * 4, i * 4 + 4; fs += [(q + 2, q + 3, r + 3, r + 2), (q + 1, q, r, r + 1), (q, q + 2, r + 2, r), (q + 3, q + 1, r + 1, r + 3)]
    for part in range(20):
        me = bpy.data.meshes.new("r"); lo, hi = part * 3, part * 3 + 3; me.from_pydata(vs[lo * 4:hi * 4 + 4], [], [tuple(k - lo * 4 for k in f) for f in fs[lo * 4:hi * 4]])
        k = (part + .5) / 20 * (len(cols) - 1); j = min(int(k), len(cols) - 2); col = [cols[j][q] + (cols[j + 1][q] - cols[j][q]) * (k - j) for q in range(3)]
        me.materials.append(paint("r", col, glow, .3)); put(me, Matrix.Identity(4))
def gem(at, r, col, glow=1.0):
    pts = [(r, 0, 0), (-r, 0, 0), (0, r * .5, 0), (0, -r * .5, 0), (0, 0, r * 1.6), (0, 0, -r * 1.6)]; me = bpy.data.meshes.new("d")
    me.from_pydata(pts, [], [(0, 2, 4), (2, 1, 4), (1, 3, 4), (3, 0, 4), (2, 0, 5), (1, 2, 5), (3, 1, 5), (0, 3, 5)]); me.materials.append(paint("d", col, glow, .3)); put(me, T(at))
def shade(c, k): return tuple(int(q * k) for q in c)
def trail(cols, back, count=3):
    def made():
        for i in range(count): z = (i - (count - 1) / 2) * 1.12; ribbon(cols, (-2.05 + abs(z) * .25, .5 - i * .35, 2.7 + z), (-.2, 0, 1.0 + z), (2.5, 0, 3.5 + z * .7), .42)
        rnd = np.random.default_rng(3)
        for i in range(12): gem((rnd.uniform(-2.2, 2.2), .9, rnd.uniform(.3, 3.9)), rnd.uniform(.07, .17), [(c + 255) // 2 for c in cols[i % len(cols)]])
        return back, shade(back, .3), tuple((c + 255) // 2 for c in cols[0])
    return made
def aura(cols, back):
    def made():
        rnd = np.random.default_rng(8); ball((0, -.4, 2.1), .62, cols[0], 1.6)
        for ring, r, n in ((0, 1.15, 10), (1, 1.95, 16)):
            for i in range(n): a = math.tau * (i + ring * .5) / n; gem((math.cos(a) * r, .3, 2.1 + math.sin(a) * r), rnd.uniform(.13, .3), cols[(i + ring) % len(cols)], .8)
        return back, shade(back, .3), tuple((c + 255) // 2 for c in cols[0])
    return made
PRODUCTS.update({
    "ShelfEmber": trail(((255, 210, 90), (255, 90, 30)), (130, 34, 20)), "ShelfFrost": trail(((235, 252, 255), (90, 190, 255)), (24, 70, 150)), "ShelfToxic": trail(((200, 255, 120), (40, 190, 70)), (24, 86, 60)),
    "ShelfRoyal": trail(((255, 226, 120), (150, 70, 240)), (70, 30, 130)), "ShelfBlood": trail(((255, 80, 60), (150, 0, 30)), (84, 14, 40)),
    "ShelfRainbow": trail(((255, 80, 80), (255, 190, 60), (110, 240, 100), (70, 190, 255), (200, 90, 255)), (44, 40, 100)), "ShelfAurora": trail(((30, 255, 150), (20, 190, 255), (110, 60, 255), (200, 80, 255)), (16, 50, 110), 4),
    "ShelfFireflies": aura(((230, 255, 130), (130, 220, 90)), (24, 86, 60)), "ShelfCinders": aura(((255, 200, 80), (255, 70, 20)), (120, 30, 24)), "ShelfSnowfall": aura(((255, 255, 255), (160, 220, 255)), (30, 84, 160)),
    "ShelfVoid": aura(((190, 90, 255), (90, 20, 180)), (54, 20, 96)), "ShelfSunfire": aura(((255, 250, 200), (255, 170, 30)), (170, 74, 16)),
})


def picture(make, path):
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.preferences.addon_enable(module="cycles")
    mid, dark, light = make(); sc = bpy.context.scene
    sc.render.engine = "CYCLES"; pr = bpy.context.preferences.addons["cycles"].preferences; pr.compute_device_type = "OPTIX"; pr.get_devices()
    for d in pr.devices: d.use = d.type == "OPTIX"
    sc.cycles.device = "GPU"; sc.cycles.samples = 96; sc.cycles.use_denoising = True; sc.view_settings.view_transform = "Standard"; sc.render.film_transparent = True
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (*[lin(c / 255) for c in light], 1); w.node_tree.nodes["Background"].inputs[1].default_value = .62
    for loc, e, sz, col in (((3, 9, 8), 1500, 4, (1, .96, .9)), ((-7, 6, 4), 650, 4, (.8, .85, 1)), ((3, -6, 7), 900, 3, (1, .9, .7)), ((-4, -6, 5), 700, 3, (.8, .7, 1))):
        l = bpy.data.lights.new("l", "AREA"); l.energy = e; l.size = sz; l.color = col; o = bpy.data.objects.new("l", l); o.location = loc; o.rotation_euler = (V((0, 0, 2.2)) - V(loc)).to_track_quat("-Z", "Y").to_euler(); sc.collection.objects.link(o)
    cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co; cam.lens = 62
    c = V((0, 0, 2.1)); d = V((0, 11.6, .9)); co.location = c + d; co.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sc.render.resolution_x = sc.render.resolution_y = SIZE; sc.render.filepath = path + "_fg.png"; sc.render.image_settings.color_mode = "RGBA"; bpy.ops.render.render(write_still=True)

    im = bpy.data.images.load(path + "_fg.png"); fg = np.array(im.pixels[:], dtype=np.float32).reshape(SIZE, SIZE, 4); al = fg[..., 3:]; rgb = fg[..., :3]
    y, x = np.mgrid[0:SIZE, 0:SIZE] / SIZE * 2 - 1; r = np.hypot(x, y - .04); q = np.arctan2(y - .04, x)
    mid, dark, light = [np.array(c, dtype=np.float32) / 255 for c in (mid, dark, light)]
    sm = lambda a, b, v: (lambda t: t * t * (3 - 2 * t))(np.clip((v - a) / (b - a), 0, 1))
    bg = mid + (dark - mid) * sm(.15, 1.0, r)[..., None]
    ray = sm(-.12, .12, np.sin(q * 11 + .4)) * (1 - sm(.35, 1.05, r)) * .34; bg = bg + (light - bg) * ray[..., None]
    bg = bg + (light - bg) * (np.exp(-(r / .42) ** 2) * .75)[..., None]
    rnd = np.random.default_rng(5)
    for _ in range(26):  # four-pointed glints
        a, k, s = rnd.uniform(0, math.tau), rnd.uniform(.5, .88), rnd.uniform(.012, .034); dx, dy = np.abs(x - math.cos(a) * k), np.abs(y - math.sin(a) * k)
        bg = bg + (1 - bg) * (np.clip(1 - (np.sqrt(dx / s) + np.sqrt(dy / s)) / 1.25, 0, 1) * .9)[..., None]
    def soft(v, n):
        for ax in (0, 1):
            for _ in range(2): c = np.cumsum(np.pad(v, [(n + 1, n) if i == ax else (0, 0) for i in (0, 1)], mode="edge"), axis=ax); v = (np.take(c, range(2 * n + 1, c.shape[ax]), ax) - np.take(c, range(0, c.shape[ax] - 2 * n - 1), ax)) / (2 * n + 1)
        return v
    edge = sm(.05, .3, soft(al[..., 0], 7))[..., None] * .9; shade = np.roll(soft(al[..., 0], 26), -16, 0)[..., None] * .5
    bg = bg * (1 - shade); bg = bg + (dark * .45 - bg) * edge; out = bg + (rgb - bg) * al
    full = np.hypot(x, y); rim = sm(.925, .932, full) * (1 - sm(.985, .992, full)); gold = np.stack([np.full_like(x, 1), .72 + .2 * y, .22 + .2 * y], -1)
    out = out + (gold - out) * rim[..., None]; line = sm(.905, .912, full) * (1 - sm(.925, .932, full)) + sm(.985, .992, full); out = out + (dark * .4 - out) * np.clip(line, 0, 1)[..., None]
    out = np.clip(out, 0, 1).reshape(SIZE // 2, 2, SIZE // 2, 2, 3).mean((1, 3)); px = np.ones((SIZE // 2, SIZE // 2, 4), dtype=np.float32); px[..., :3] = out
    o = bpy.data.images.new("o", SIZE // 2, SIZE // 2); o.pixels = px.ravel(); o.filepath_raw = path + ".png"; o.file_format = "PNG"; o.save(); os.remove(path + "_fg.png")


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]; opt = dict(zip(a[::2], a[1::2])); msg = "ok"
    try:
        os.makedirs(opt["--out"], exist_ok=True); g.BRIGHT |= {p.WHITE, p.TOOTH, p.CREAM, p.HOT, p.HOTTER, p.LAVA, p.CYAN, p.ICE_L, p.GOLD_L}
        only = opt.get("--only", "").split(",") if "--only" in opt else None
        for name, make in (("TripleHatch", Triple), ("AutoHatch", Auto), ("VIP", Vip), ("DoubleCoins", Coins), ("LuckyEggs", Luck), *PRODUCTS.items()):
            if not only or name in only: picture(make, os.path.join(opt["--out"], name))
    except Exception: msg = traceback.format_exc()
    if "--log" in opt: open(opt["--log"], "w").write(msg)
    print(msg)
