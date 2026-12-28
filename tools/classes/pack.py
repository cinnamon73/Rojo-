"""
Turns the classes' exported bodies into src/server/ClassMeshData, which ClassPublisher
uploads, and src/shared/Config/ClassBodyConfig.luau, which says where the joints are.

    python tools/classes/pack.py DIR src/server/ClassMeshData src/shared/Config/ClassBodyConfig.luau
"""
import base64, hashlib, os, re, struct, sys
import numpy as np
from PIL import Image
SRC, OUT, CONFIG = sys.argv[1:4]
K = .9                                                                                  # as tall as the stock body
turned = lambda p: np.stack([p[..., 0], p[..., 2], -p[..., 1]], -1)                     # Blender's axes to Roblox's
T = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]], float)
spin = lambda m: T @ np.array(m, float).reshape(3, 3) @ T.T
GLOW = (176, 92, 255); FIST = np.array([.99, .16, 2.72]); SIDE = 512
blob, bodies = bytearray(), []


def mesh(name, z, keep):
    p = turned(z['p'][keep]) * K; n = turned(z['n'][keep]); n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-9); uv = z['uv'][keep]; w = z['w'][keep]
    lo, hi = p.reshape(-1, 3).min(0), p.reshape(-1, 3).max(0); mid = (lo + hi) / 2; unit = (hi - lo).max() / 2 / 32000
    top = np.argsort(-w, -1)[..., :4]; v = np.take_along_axis(w, top, -1); v /= v.sum(-1, keepdims=True); b = np.floor(v * 255).astype(int); b[..., 0] += 255 - b.sum(-1); top = np.where(b > 0, top, 0)
    rows = np.concatenate([np.round((p - mid) / unit), np.round(n * 127), np.round(np.clip(np.stack([uv[..., 0], 1 - uv[..., 1]], -1), 0, 1) * 65535), top, b], -1).reshape(-1, 16).astype(int)
    verts, idx = np.unique(rows, axis=0, return_inverse=True); idx = idx.reshape(-1, 3); idx = idx[(idx[:, 0] != idx[:, 1]) & (idx[:, 1] != idx[:, 2]) & (idx[:, 0] != idx[:, 2])]; assert len(verts) < 60000 and len(idx) < 20000, name
    at = len(blob); blob.extend(b"".join(struct.pack("<hhhbbbHHBBBBBBBB", *r) for r in verts.tolist()) + idx.astype("<u2").tobytes())
    return dict(Name=name, At=at, Vertices=len(verts), Triangles=len(idx), Unit=unit, Middle=mid)


v3 = lambda p: "V(%.4f, %.4f, %.4f)" % tuple(np.asarray(p) + 0.0)
cf = lambda m: "R(" + ", ".join("%.5f" % (x + 0.0) for x in np.asarray(m).ravel()) + ")"
files = sorted(f for f in os.listdir(SRC) if f.endswith(".npz")); stands = ""
for f in files:
    h = f[:-4]; z = np.load(os.path.join(SRC, f)); start = len(blob); names = [str(x) for x in z['names']]
    skin = mesh("Skin", z, ~z['glow']); glows = []
    for j, limb in enumerate(names):
        g = z['glow'] & (z['w'].sum(1).argmax(-1) == j)
        if g.any(): glows.append((limb, mesh("Glow", z, g)))
    pic = Image.fromarray((np.clip(z['img'][::-1], 0, 1) * 255).round().astype('uint8')).quantize(256, dither=0); pal = (pic.getpalette() + [0] * 768)[:768]; tex = len(blob); blob.extend(bytes(pal) + np.asarray(pic, 'uint8').tobytes())
    bodies.append((h, hashlib.sha1(bytes(blob[start:])).hexdigest()[:12], skin, glows, tex))
    stands += "\t%s = {\n\t\tDrop = %.4f, Gun = \"%s\", GunSize = %.4f, Hold = %s,\n\t\tPose = {\n" % (h, float(z['drop']) * K, z['gun'], float(z['k']) * K, cf(spin(z['gunrot']))) + "".join("\t\t\t%s = %s,\n" % (n, cf(spin(m))) for n, m in zip(names, z['pose']) if not np.allclose(np.array(m).reshape(3, 3), np.eye(3))) + "\t\t},\n\t},\n"
J = {n: turned(j) * K for n, j in zip(names, z['joints'])}; parents = [str(p) for p in z['parents']]

os.makedirs(OUT, exist_ok=True)
for q in os.listdir(OUT):
    if re.fullmatch(r"(Blob\d+|Index)\.luau", q): os.remove(os.path.join(OUT, q))
text = base64.b64encode(bytes(blob)).decode(); size = 190000; chunks = [text[i:i + size] for i in range(0, len(text), size)]
for i, t in enumerate(chunks): open(os.path.join(OUT, "Blob%02d.luau" % (i + 1)), "w", newline="\n").write('return "%s"\n' % t)
one = lambda m: "{ At = %d, Vertices = %d, Triangles = %d, Unit = %.10f, Middle = %s }" % (m['At'], m['Vertices'], m['Triangles'], m['Unit'], v3(m['Middle']))
s = "-- Written by tools/classes/pack.py. See ClassPublisher.\nlocal V = Vector3.new\nreturn {\n\tChunks = %d,\n\tBytes = %d,\n\tSide = %d, -- of a texture, in pixels\n\tBodies = {\n" % (len(chunks), len(blob), SIDE)
for h, key, skin, glows, tex in bodies: s += '\t\t{\n\t\t\tName = "%s", Hash = "%s", Texture = %d,\n\t\t\tSkin = %s,\n\t\t\tGlows = {%s},\n\t\t},\n' % (h, key, tex, one(skin), "".join('\n\t\t\t\t{ Limb = "%s", Color = Color3.fromRGB(%d, %d, %d), Mesh = %s },' % (l, *GLOW, one(m)) for l, m in glows) + ("\n\t\t\t" if glows else ""))
open(os.path.join(OUT, "Index.luau"), "w", newline="\n").write(s + "\t},\n}\n")
c = "--!strict\n--[[\n\tClassBodyConfig — where the classes' bodies bend, and how each stands at its shrine.\n\n\tWritten by tools/classes/pack.py. Places are in studs from the floor under the body;\n\tturns are about the joint. Limbs are listed parents first, and ClassMeshData counts\n\tthem in this order.\n]]\n\nlocal V, R = Vector3.new, function(...: number): CFrame\n\treturn CFrame.new(0, 0, 0, ...)\nend\n\nlocal ClassBodyConfig = {}\n\nClassBodyConfig.Limbs = { -- name, what it hangs from, where it turns\n"
order, done = [], set()
c += "".join('\t{ "%s", "%s", %s },\n' % (n, p or "HumanoidRootPart", v3(J[n])) for n, p in zip(names, parents)) + "} :: { { any } }\n\n-- From the right wrist to the middle of the fist.\nClassBodyConfig.Fist = %s\n\nClassBodyConfig.Stands = {\n" % v3(turned(FIST) * K - J['RightHand']) + stands + "} :: { [string]: any }\n\nreturn ClassBodyConfig\n"
seen = {""}
for n, p in zip(names, parents): assert p in seen, n; seen.add(n)
open(CONFIG, "w", newline="\n", encoding="utf8").write(c); print([(b[0], b[2]['Vertices'], b[2]['Triangles'], [g[0] for g in b[3]]) for b in bodies], len(chunks), "chunks", len(text) // 1024, "KB")
