"""
The four classes' bodies, out of Blender. Then tools/classes/pack.py.

    blender -b --factory-startup --python tools/classes/export.py -- DIR

Writes DIR/<Class>.npz: corners (place, normal, texture place), bones and weights, the
painted texture, and the pose and gun hold the class stands in at its shrine.
"""
import os, sys, traceback; sys.dont_write_bytecode = True; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
try:
    from people import *
    out = sys.argv[sys.argv.index('--') + 1]; os.makedirs(out, exist_ok=True); names = list(BONES)
    for h in ('Scout', 'Sheriff', 'Gunner', 'Warlock'):
        bpy.ops.wm.read_factory_settings(use_empty=True); pieces.clear(); HERO[h](); ob, names, W, n, img = make(h); me = ob.data; me.calc_loop_triangles()
        L = np.array([t.loops[:] for t in me.loop_triangles]); vi = np.array([l.vertex_index for l in me.loops])[L]; uv = np.array([u.uv[:] for u in me.uv_layers.active.data])[L]; cn = np.array([c.vector[:] for c in me.corner_normals])[L]; co = np.array([v.co[:] for v in me.vertices]); pid = np.array([a.value for a in me.attributes['pid'].data])[[t.polygon_index for t in me.loop_triangles]]
        g, k, r = GUN[h]; M = pose(ob, names, W, POSE[h]); P4 = np.c_[co, np.ones(len(co))]; drop = sum(W[:, j] * (P4 @ np.array(M[b]).T)[:, 2] for j, b in enumerate(names)).min()
        np.savez(os.path.join(out, h + '.npz'), p=co[vi], n=cn, uv=uv, w=W[vi], glow=np.array([p.glow for p in pieces])[pid], img=img, names=names, joints=np.array([BONES[b][1] for b in names], float), parents=[BONES[b][0] or '' for b in names], pose=np.array([R(*POSE[h].get(b, (0, 0, 0))).to_3x3()[:] for b in names]), gun=g, k=k, gunrot=np.array(R(*r).to_3x3()[:]), drop=drop); print('CLASS', h, n, drop)
except Exception: print('CLASS FAIL', traceback.format_exc())
