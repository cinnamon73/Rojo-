"""
Turns the bosses' exported shapes into src/server/BossMeshData, which BossPublisher uploads.

    DETAIL=.6 OPT=1 blender -b --python tools/blender_alpha.py -- --out DIR/alpha1.npz --log FILE     (and so on)
    python tools/pack_bosses.py DIR src/server/BossMeshData

Wants alpha1 to 3 (detail .6, .6, .42), megaslime1 and 2 (.68), bonelordx1 to x3 (.72) and
bonelordxr and xl (.75). Shapes that two stages share are stored, and uploaded, once.
"""
import base64, hashlib, os, re, struct, sys
import numpy as np
SRC, OUT = sys.argv[1:3]
V = lambda *k: np.array(k, float)
turned = lambda p: np.stack([p[..., 0], p[..., 2], -p[..., 1]], -1)                     # Blender's axes to Roblox's


def shapes(name):
    z = np.load(os.path.join(SRC, name + ".npz")); out = {}
    for b in dict.fromkeys(k.split("|")[0] for k in z.files): out[b] = tuple(z[b + "|" + k] for k in "pnc")
    for hand in ("RightHand", "LeftHand"):
        if hand in out: out["Palm"] = tuple(np.concatenate([a, b]) for a, b in zip(out["Palm"], out.pop(hand)))
    return out


meshes, index, blob = [], {}, bytearray()


def mesh(name, tri, k, origin):
    """Welds and stores one. Returns (its number, where its middle is, in studs from the root)."""
    p = turned(tri[0].astype(float) - origin) * k; n = turned(tri[1]); c = tri[2]; lo, hi = p.reshape(-1, 3).min(0), p.reshape(-1, 3).max(0); mid = (lo + hi) / 2; unit = max((hi - lo).max() / 2, .01) / 32000
    n = n / np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-9)
    rows = np.concatenate([np.round((p - mid) / unit), np.round(n * 127), np.round(np.clip(c, 0, 1) * 255)], -1).reshape(-1, 9).astype(int)
    verts, idx = np.unique(rows, axis=0, return_inverse=True); idx = idx.reshape(-1, 3); idx = idx[(idx[:, 0] != idx[:, 1]) & (idx[:, 1] != idx[:, 2]) & (idx[:, 0] != idx[:, 2])]; assert len(verts) < 65536 and len(idx) < 20000, (name, len(verts), len(idx))
    data = b"".join(struct.pack("<hhhbbbBBB", *v) for v in verts.tolist()) + idx.astype("<u2").tobytes(); key = hashlib.sha1(data + struct.pack("<d", round(unit, 9))).hexdigest()[:12]
    if key not in index:
        index[key] = len(meshes) + 1; meshes.append(dict(Name=name, Hash=key, At=len(blob), Vertices=len(verts), Triangles=len(idx), Unit=unit, Size=(rows[:, :3].max(0) - rows[:, :3].min(0)) * unit)); blob.extend(data)
    return index[key], mid


bodies = []


def body(name, stage, sets, k, origin, hip, joints, looks, points=(), own=None, resize=1.0):
    """joints: name -> (parent part, part, place) in Blender's axes. place None: its middle.
    sets: part -> shape. looks: part -> (colour, material, transparency)."""
    parts, mids = [], {}; b = dict(Name=name + ("_%d" % stage if stage > 1 else ""), Hip=hip, Resize=resize)
    for part, (label, tri) in sets.items():
        m, mid = mesh(label, tri, k / resize, origin); mids[part] = mid * resize; col, mat, clear = looks.get(part, ((255, 255, 255), "SmoothPlastic", 0)); parts.append((part, m, col, mat, clear))
    spot = lambda p: turned(np.array(p, float) - origin) * k
    links = [(j, a, p, mids[p] if at is None else spot(at)) for j, (a, p, at) in joints.items() if p in mids]
    assert {l[2] for l in links} == set(mids), set(mids) ^ {l[2] for l in links}
    b.update(Parts=parts, Mids=mids, Joints=links, Points=[(n, p, spot(at)) for n, p, at in points if p in mids]); bodies.append(b)


NEON = lambda *c: (c, "Neon", 0)
# ---- the skull and its hands
FIRE = {1: (NEON(255, 96, 24), NEON(255, 186, 64), NEON(255, 150, 40)), 3: (NEON(46, 118, 255), NEON(150, 226, 255), NEON(90, 190, 255))}; FIRE[2] = FIRE[1]
O = V(0, 0, 0)
first = shapes("bonelordx1")
for st in (1, 2, 3):
    z = shapes("bonelordx%d" % st); fl, fi, gl = FIRE[st]
    J = {"Skull": ("Root", "Skull", (0, 0, 0)), "Jaw": ("Skull", "Jaw", (0, -.1, -.22)), "Horns": ("Skull", "Horns", (0, 0, 0)), "Candles": ("Skull", "Candles", (0, 0, 1)), "Glow": ("Skull", "Glow", (0, 0, 0)), "Flame": ("Skull", "Flame", (0, -.4, .4)), "FlameIn": ("Skull", "FlameIn", (0, -.4, .4))}
    body("BoneLord", st, {p: ("BoneLord1_" + p, first[p]) if p in ("Skull", "Jaw", "Horns", "Candles") else ("BoneLord%d_%s" % (st, p), t) for p, t in z.items()}, 4.0, O, 4.4, J, {"Flame": fl, "FlameIn": fi, "Glow": gl}, [("Muzzle", "Skull", (0, 1.5, -.75))])
for side, letter in (("R", "r"), ("L", "l")):
    z = shapes("bonelordx" + letter); at = eval(re.search(r"JOINTS (\{.*\})", open(os.path.join(SRC, "bonelordx%s.log" % letter)).read()).group(1))
    J = {"Palm": ("Root", "Palm", (0, 0, 0)), "Flame": ("Palm", "Flame", (0, -.85, 0)), "FlameIn": ("Palm", "FlameIn", (0, -.85, 0))}
    for q in ("F1", "F2", "F3", "F4", "T1"): J[q + "a"] = ("Palm", q + "a", at[q + "a"]); J[q + "b"] = (q + "a", q + "b", at[q + "b"])
    body("BoneHand" + side, 1, {p: ("BoneHand%s_%s" % (side, p), t) for p, t in z.items()}, 3.8, O, 2.0, J, {"Flame": FIRE[1][0], "FlameIn": FIRE[1][1]}, [("Muzzle", "Palm", (0, .1, -.55))])
# ---- the wolf, on the war wolf's joints
W = {"Hips": ("Root", "Hips", (0, -1.0, 2.8)), "Chest": ("Hips", "Chest", (0, -.2, 2.85)), "Neck": ("Chest", "Neck", (0, .95, 3.2)), "Head": ("Neck", "Head", (0, 1.7, 3.8)), "Hackles": ("Chest", "Hackles", (0, .2, 3.75)), "Tag": ("Neck", "Tag", (0, 1.62, 2.72)),
     "Tail1": ("Hips", "Tail1", (0, -2.1, 3.15)), "Tail2": ("Tail1", "Tail2", (0, -2.85, 2.95)), "Tail3": ("Tail2", "Tail3", (0, -3.65, 2.8)), "Glow": ("Chest", "Glow", (0, 0, 3))}
big = lambda *p: tuple(V(0, 1.7, 3.8) + 1.16 * (V(*p) - V(0, 1.7, 3.8)))
W.update({"Jaw": ("Head", "Jaw", big(0, 2.2, 3.52)), "EarR": ("Head", "EarRight", big(.5, 1.85, 4.6)), "EarL": ("Head", "EarLeft", big(-.5, 1.85, 4.6)), "EyeGlow": ("Head", "EyeGlow", big(0, 2.7, 4.2))})
for s, k, n in ((1, "R", "Right"), (-1, "L", "Left")):
    W.update({"Shoulder" + k: ("Chest", n + "Arm", (s * .72, .95, 2.65)), "Elbow" + k: (n + "Arm", n + "Forearm", (s * .82, .4, 1.62)), "Wrist" + k: (n + "Forearm", n + "Paw", (s * .84, .95, .5)), "Hip" + k: ("Hips", n + "Thigh", (s * .62, -1.35, 2.6)), "Knee" + k: (n + "Thigh", n + "Shin", (s * .78, -.75, 1.68)), "Hock" + k: (n + "Shin", n + "Foot", (s * .78, -1.78, 1.02))})
one = shapes("alpha1"); two = shapes("alpha2"); three = shapes("alpha3"); K, O = 2.2, V(0, 0, 2.1); hip = 2.1 * K - 1
MANED = {"Hips", "Chest", "Neck", "Head", "Hackles", "Tail3", "RightForearm", "LeftForearm", "Glow"}; singed = ((196, 172, 166), "SmoothPlastic", 0)
body("Alpha", 1, {p: ("Alpha1_" + p, t) for p, t in one.items()}, K, O, hip, W, {"EyeGlow": NEON(255, 40, 24)}, [("Muzzle", "Jaw", (0, 3.6, 3.5))])
body("Alpha", 2, {p: ("Alpha2_" + p, t) if p in MANED else ("Alpha1_" + p, one[p]) for p, t in two.items()}, K, O, hip, W, dict({p: singed for p in two if p not in MANED}, EyeGlow=NEON(255, 170, 40), Glow=NEON(255, 104, 24)), [("Muzzle", "Jaw", (0, 3.6, 3.5))])
T3 = dict(W); T3.pop("Tag"); ghost = ((255, 255, 255), "SmoothPlastic", .22)
tag = {"Tag": ("Alpha3_Tag", tuple(a[:60] for a in three["Neck"]))}                    # the poses want every joint, so it keeps a scrap of one, unseen
body("Alpha", 3, {**{p: ("Alpha3_" + p, t) for p, t in three.items()}, **tag}, K, O, hip, W, dict({p: ghost for p in three}, EyeGlow=NEON(214, 255, 255), Glow=NEON(150, 240, 255), Tag=((255, 255, 255), "SmoothPlastic", 1)), [("Muzzle", "Jaw", (0, 3.6, 3.5))])
# ---- the slime. Every part hangs from the middle of the body and is stretched with it
K, O = 2.6, V(0, 0, 1.6); goo = {"Body": ((255, 255, 255), "SmoothPlastic", .3), "Buds": ((255, 255, 255), "SmoothPlastic", .2), "Bubbles": ((255, 255, 255), "SmoothPlastic", .35)}
first = shapes("megaslime1")
for st in (1, 2):
    z = {p: first[p] if p in ("PupilR", "PupilL", "PupilM", "Core", "Boot", "Loot", "Arrows", "Skull", "Maw") else t for p, t in shapes("megaslime%d" % st).items()}; J = {p: ("Root" if p == "Body" else "Body", p, None) for p in z}
    body("MegaSlime", st, {p: ("MegaSlime%d_%s" % (st, p), t) for p, t in z.items()}, K, O, 1.6 * K - 1, J, dict(goo, Core=NEON(255, 110, 40) if st == 2 else NEON(255, 120, 220), Flame=FIRE[1][0], FlameIn=FIRE[1][1]), [("Muzzle", "Maw", (0, 2.6, 1.05))])
    if st == 1:
        small = {p: ("MegaSlime1_" + p, t) for p, t in z.items() if p not in ("Sword", "Buds", "Boot", "Loot", "Arrows")}; k = .6
        body("MegaSlimeSplit", 1, small, K * k, O, 1.6 * K * k - 1, J, dict(goo, Core=NEON(255, 120, 220)), [("Muzzle", "Maw", (0, 2.6, 1.05))], resize=k)

os.makedirs(OUT, exist_ok=True)
for q in os.listdir(OUT):
    if re.fullmatch(r"(Blob\d+|Index)\.luau", q): os.remove(os.path.join(OUT, q))
text = base64.b64encode(bytes(blob)).decode(); size = 190000; chunks = [text[i:i + size] for i in range(0, len(text), size)]
for i, t in enumerate(chunks): open(os.path.join(OUT, "Blob%02d.luau" % (i + 1)), "w", newline="\n").write('return "%s"\n' % t)
v3 = lambda p: "V(%.4f, %.4f, %.4f)" % tuple(p + 0.0)
s = "-- Written by tools/pack_bosses.py. See BossPublisher.\nlocal V = Vector3.new\nreturn {\n\tChunks = %d,\n\tMeshes = {\n" % len(chunks)
for m in meshes: s += '\t\t{ Name = "%(Name)s", Hash = "%(Hash)s", At = %(At)d, Vertices = %(Vertices)d, Triangles = %(Triangles)d, Unit = %(Unit).10f, Size = ' % m + "V(%.4f, %.4f, %.4f) },\n" % tuple(m["Size"])
s += "\t},\n\tBodies = {\n"
for b in bodies:
    s += '\t\t{\n\t\t\tName = "%s", Hip = %.4f, Resize = %.3f,\n\t\t\tParts = { -- name, mesh, middle, colour, material, transparency\n' % (b["Name"], b["Hip"], b["Resize"])
    for p, m, c, mat, clear in b["Parts"]: s += '\t\t\t\t{ "%s", %d, %s, Color3.fromRGB(%d, %d, %d), "%s", %.2f },\n' % (p, m, v3(b["Mids"][p]), *c, mat, clear)
    s += "\t\t\t},\n\t\t\tJoints = { -- name, from, to, where\n" + "".join('\t\t\t\t{ "%s", "%s", "%s", %s },\n' % (j, a, p, v3(at)) for j, a, p, at in b["Joints"])
    s += "\t\t\t},\n\t\t\tPoints = {" + ", ".join('{ "%s", "%s", %s }' % (n, p, v3(at)) for n, p, at in b["Points"]) + "},\n\t\t},\n"
s += "\t},\n}\n"; open(os.path.join(OUT, "Index.luau"), "w", newline="\n").write(s)
print(len(meshes), "meshes,", sum(m["Triangles"] for m in meshes), "triangles,", len(chunks), "chunks,", len(text) // 1024, "KB")
for b in bodies: print(b["Name"], sum(meshes[p[1] - 1]["Triangles"] for p in b["Parts"]), "tris; heavies", max(meshes[p[1] - 1]["Triangles"] for p in b["Parts"]))
