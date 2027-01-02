"""Cuts the pictures of the class fight screens into one sheet for each class, no bigger than
Roblox keeps them, and writes down where every piece is.

    blender -b --python tools/hud/sets.py -- RENDERS 64        models them and takes the pictures
    (a browser) tools/hud/cross.html -> RENDERS/cross.png      480 x 1120 at twice the size, clear
    python tools/hud/pack.py RENDERS                           (needs numpy and Pillow)

Out come tools/hud/sheets/<Class>.png, to be uploaded as images under the group that owns the
game (their ids go in AssetConfig.Images as Hud<Class>), and src/shared/Config/HudAtlas.luau.

Units are the pixels sets.py is laid out in, with the middle of the badge at 85, 95.
"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = sys.argv[1]
SHOT, KEEP, CROSS = 2.6, 1.3, 2.0        # pixels to a unit: as pictured, on the sheet, and the crosshairs
LEFT, TOP = 20, 20                       # the camera starts this much left of and above 0, 0
SIZE, GAP = 1024, 3
CLASSES = ["Scout", "Sheriff", "Gunner", "Warlock", "BloodKnight", "Jester", "Zealot"]
# Where health and experience begin and end, and the height of the line between them at x 160 and 620.
BARS = {
    "Scout": (203, 563, 202, 562, 129, 129), "Sheriff": (186, 592, 196, 584, 128, 128),
    "Gunner": (168, 604, 190, 582, 129, 129), "Warlock": (190, 591, 200, 575, 125, 125),
    "BloodKnight": (194, 594, 204, 560, 124, 124), "Jester": (165, 613, 180, 590, 134, 113),
    "Zealot": (168, 634, 200, 560, 130, 130),
}
CX, CY, RX, RY = 85, 95, 640, 300


def load(name):
    return Image.open(os.path.join(SRC, name + ".png")).convert("RGBA")


def shaded(im, blur=4.0, down=4.0, strength=0.6):
    """With a soft shadow under it."""
    a = im.getchannel("A").filter(ImageFilter.GaussianBlur(blur * SHOT / 2)).point(lambda v: int(v * strength))
    under = Image.new("RGBA", im.size)
    under.paste(Image.merge("RGBA", [Image.new("L", im.size)] * 3 + [a]), (0, round(down * SHOT)))
    return Image.alpha_composite(under, im)


def cut(im, polygon=None, circle=None, hole=None):
    """Only what is inside. Points are in units."""
    mask = Image.new("L", im.size)
    d = ImageDraw.Draw(mask)
    at = lambda p: ((p[0] + LEFT) * SHOT, (p[1] + TOP) * SHOT)
    if polygon:
        d.polygon([at(p) for p in polygon], fill=255)
    if circle:
        (x, y, r) = circle
        d.ellipse([at((x - r, y - r)), at((x + r, y + r))], fill=255)
    if hole:
        (x, y, r) = hole
        d.rectangle([0, 0, *im.size], fill=255)
        d.ellipse([at((x - r, y - r)), at((x + r, y + r))], fill=0)
    out = im.copy()
    out.putalpha(Image.fromarray((np.asarray(im.getchannel("A"), float) * np.asarray(mask) / 255).astype(np.uint8)))
    return out


def box(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def shrink(im, size):
    """Smaller, without the see-through pixels darkening the rest."""
    a = np.asarray(im, float)
    a[..., :3] *= a[..., 3:] / 255
    parts = [np.asarray(Image.fromarray(a[..., i].astype(np.float32)).resize(size, Image.LANCZOS)) for i in range(4)]
    out = np.stack(parts, -1)
    alpha = np.clip(out[..., 3:], 0, 255)
    out[..., :3] = np.where(alpha > 0.5, out[..., :3] / np.maximum(alpha, 0.5) * 255, 0)
    out[..., 3:] = alpha
    return Image.fromarray(np.clip(out + 0.5, 0, 255).astype(np.uint8))


def piece(im, tight=None):
    """(picture, x, y, w, h in units), cropped to what there is, or to `tight`."""
    if tight:
        x0, y0, x1, y1 = [round((v + o) * KEEP) for v, o in zip(tight, (LEFT, TOP, LEFT, TOP))]
    else:
        b = im.getchannel("A").point(lambda v: 255 if v > 2 else 0).getbbox()
        x0, y0 = int(b[0] / SHOT * KEEP), int(b[1] / SHOT * KEEP)
        x1, y1 = int(np.ceil(b[2] / SHOT * KEEP)), int(np.ceil(b[3] / SHOT * KEEP))
    k = SHOT / KEEP
    part = im.crop((round(x0 * k), round(y0 * k), round(x1 * k), round(y1 * k)))
    return shrink(part, (x1 - x0, y1 - y0)), x0 / KEEP - LEFT, y0 / KEEP - TOP, (x1 - x0) / KEEP, (y1 - y0) / KEEP


def bleed(a, rounds=3):
    """Colour carried a little way into the clear parts, or edges go dark when it is scaled."""
    a = a.astype(float)
    have = a[..., 3] > 0
    for _ in range(rounds):
        total, count = np.zeros(a.shape[:2] + (3,)), np.zeros(a.shape[:2])
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            h = np.roll(have, (dy, dx), (0, 1))
            total += np.roll(a[..., :3], (dy, dx), (0, 1)) * h[..., None]
            count += h
        new = ~have & (count > 0)
        a[new, :3] = total[new] / count[new][:, None]
        have |= new
    return a.astype(np.uint8)


def glow():
    y, x = np.mgrid[-1:1:96j, -1:1:96j]
    a = np.clip(1 - np.hypot(x, y), 0, 1) ** 1.7 * 255
    return Image.fromarray(np.dstack([np.full((96, 96, 3), 255, np.uint8), a.astype(np.uint8)])), CX - 85, CY - 85, 170, 170


def pieces(name):
    empty, full = load(name + "_body_empty"), load(name + "_body_full")
    h0, h1, x0, x1, left, right = BARS[name]
    line = lambda x: left + (right - left) * (x - 160) / 460
    vitals = box(-20, -20, 779, 174)
    out = {
        "Frame": piece(cut(shaded(empty), vitals)),
        "Health": piece(cut(full, [(h0 - 1, 57), (h1 + 1, 57), (h1 + 1, line(h1)), (h0 - 1, line(h0))])),
        "Level": piece(cut(full, [(x0 - 1, line(x0)), (x1 + 1, line(x1)), (x1 + 1, line(x1) + 24), (x0 - 1, line(x0) + 24)])),
        "Castle": piece(cut(shaded(empty), box(0, 262, 270, 322))),
        "CastleFill": piece(cut(full, box(22, 278, 250, 304))),
        "Ring": piece(cut(shaded(empty), box(510, 165, 778, 418)), (RX - 124, RY - 117, RX + 124, RY + 117)),
        "Glow": glow(),
    }
    badge = load(name + ("_badge_empty" if name == "Zealot" else "_badge_full"))
    out["Badge"] = piece(shaded(badge))
    if name == "Zealot":
        out["Rays"] = piece(cut(load("Zealot_badge_full"), hole=(CX, CY, 46.5)), (CX - 80, CY - 80, CX + 80, CY + 80))
    if name == "Gunner":
        out["Needle"] = piece(load("Gunner_needle_full"), (CX - 46, CY - 12, CX + 46, CY + 12))
    if name == "Sheriff":
        out["Round"] = piece(cut(full, circle=(668, CY - 25, 11.5)))
    if name == "Warlock":
        for i, element in enumerate(("Fire", "Frost", "Shock", "Arcane")):
            out[element] = piece(cut(full, box(222 + i * 50 - 14, 14, 222 + i * 50 + 14, 54)))
    if name == "Jester":
        out["Cards"] = piece(cut(full, box(188, -4, 490, 58)))
    sheet = Image.open(os.path.join(SRC, "cross.png")).convert("RGBA")
    row, cell = CLASSES.index(name), int(160 * CROSS)
    for column, what in enumerate(("Arm", "Middle", "Plain")):
        im = sheet.crop((column * cell, row * cell, (column + 1) * cell, (row + 1) * cell))
        b = im.getbbox()
        if b:
            out[what] = im.crop(b), b[0] / CROSS - 80, b[1] / CROSS - 80, (b[2] - b[0]) / CROSS, (b[3] - b[1]) / CROSS
    return out


def place(found):
    """Shelves, tallest first."""
    spots, x, y, tall = {}, GAP, GAP, 0
    for what, (im, *_) in sorted(found.items(), key=lambda e: -e[1][0].height):
        if x + im.width + GAP > SIZE:
            x, y, tall = GAP, y + tall + GAP, 0
        spots[what] = (x, y)
        x, tall = x + im.width + GAP, max(tall, im.height)
        assert x <= SIZE and y + tall <= SIZE, f"{what} does not fit"
    return spots


def main():
    os.makedirs(os.path.join(HERE, "sheets"), exist_ok=True)
    lines = [
        "--!strict", "--[[", "\tHudAtlas — where each piece is on the picture sheets of the class fight screens.",
        "\tWritten by tools/hud/pack.py: run that rather than changing it here.", "",
        "\tAt and Size are pixels on the sheet. Place and Room are where it goes and how big it is, in the",
        "\tunits Skin lays things out in; for the crosshair (Arm, Middle, Plain) they are screen pixels from its middle.",
        "]]", "", "export type Piece = { At: Vector2, Size: Vector2, Place: Vector2, Room: Vector2 }", "",
        "local function piece(x: number, y: number, w: number, h: number, left: number, top: number, wide: number, tall: number): Piece",
        "\treturn { At = Vector2.new(x, y), Size = Vector2.new(w, h), Place = Vector2.new(left, top), Room = Vector2.new(wide, tall) }",
        "end", "", "local HudAtlas: { [string]: { [string]: Piece } } = {",
    ]
    for name in CLASSES:
        found = pieces(name)
        spots = place(found)
        sheet = Image.new("RGBA", (SIZE, SIZE))
        lines.append(f"\t{name} = {{")
        for what in sorted(found):
            im, left, top, wide, tall = found[what]
            sheet.paste(im, spots[what])
            n = ", ".join(f"{v:.2f}".rstrip("0").rstrip(".") for v in (*spots[what], *im.size, left, top, wide, tall))
            lines.append(f"\t\t{what} = piece({n}),")
        lines.append("\t},")
        out = os.path.join(HERE, "sheets", name + ".png")
        Image.fromarray(bleed(np.asarray(sheet))).save(out, optimize=True)
        print(name, len(found), "pieces", os.path.getsize(out) // 1024, "KB")
    lines += ["}", "", "return HudAtlas", ""]
    with open(os.path.join(HERE, "..", "..", "src", "shared", "Config", "HudAtlas.luau"), "w", encoding="utf8", newline="\n") as f:
        f.write("\n".join(lines))


main()
