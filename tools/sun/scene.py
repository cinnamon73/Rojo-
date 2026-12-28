import bpy, numpy as np, sys, os, math
from mathutils import Vector, Matrix
A=sys.argv[sys.argv.index('--')+1:]; NAME='Sun_flat' if 'flat' in A else 'Sun'; PRE='o' if 'flat' not in A else 'f'+A[A.index('flat')+1][-2:]; HERE=os.path.dirname(os.path.abspath(__file__)); f=lambda n: os.path.join(HERE,n)
sys.path.insert(0,HERE); import sun
bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene
def mat(name,img,emit=0,rough=.8,metal=0,bump=0):
    m=bpy.data.materials.new(name); m.use_nodes=True; n=m.node_tree.nodes; b=n['Principled BSDF']; t=n.new('ShaderNodeTexImage'); t.image=bpy.data.images.load(f(img),check_existing=True)
    m.node_tree.links.new(t.outputs[0],b.inputs['Base Color']); b.inputs['Roughness'].default_value=rough; b.inputs['Metallic'].default_value=metal; b.inputs['Specular IOR Level'].default_value=.5 if metal else .05
    if emit: m.node_tree.links.new(t.outputs[0],b.inputs['Emission Color']); b.inputs['Emission Strength'].default_value=emit
    if bump:
        k=n.new('ShaderNodeBump'); k.inputs['Strength'].default_value=bump; k.inputs['Distance'].default_value=.02; m.node_tree.links.new(t.outputs[0],k.inputs['Height']); m.node_tree.links.new(k.outputs[0],b.inputs['Normal'])
    return m
def make(name,co,tri,uv,m):
    me=bpy.data.meshes.new(name); me.from_pydata([tuple(c) for c in co],[],[tuple(int(i) for i in t) for t in tri]); l=me.uv_layers.new(); 
    vi=np.empty(len(me.loops),int); me.loops.foreach_get('vertex_index',vi); l.data.foreach_set('uv',np.asarray(uv)[vi].astype(np.float32).ravel()); me.shade_smooth(); me.materials.append(m)
    o=bpy.data.objects.new(name,me); sc.collection.objects.link(o); return o
def tube(pts,rad,n,uvs=(0,1),flat=None):
    pts=np.array(pts,float); co=[];uv=[];tri=[]; L=np.r_[0,np.cumsum(np.linalg.norm(np.diff(pts,axis=0),axis=1))]; L/=L[-1]
    side=np.array([1.,0,0])
    for i,p in enumerate(pts):
        d=pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)]; d/=np.linalg.norm(d); s=side-d*(side@d); s/=np.linalg.norm(s); q=np.cross(d,s); ru,rv=rad[i]
        for j in range(n+1):
            a=2*math.pi*j/n; co.append(p+s*math.cos(a)*ru+q*math.sin(a)*rv); uv.append((j/n,L[i]))
    for i in range(len(pts)-1):
        for j in range(n): a=i*(n+1)+j; b=a+n+1; tri+=[(a,b+1,b),(a,a+1,b+1)] if False else [(a,b,b+1),(a,b+1,a+1)]
    return co,tri,uv
# head
z=np.load(f('head.npz')); H=make('Head',z['co'],z['tri'],z['uv'],mat('Lava','head.png',emit=.06,rough=1,bump=.3))
if 'game' in A:
    d=H.modifiers.new('d','DECIMATE'); d.ratio=18500/len(z['tri'])
# eyes
for i,s in enumerate((-1,1)):
    n=48; g=np.linspace(0,1,n+1); a=.05+g*.80; Z=-.06+g*.52; AA,ZZ=np.meshgrid(a,Z); k=np.maximum(1-AA**2-ZZ**2,.02); D=np.stack([AA*s,-np.sqrt(k),ZZ],-1); D/=np.linalg.norm(D,axis=-1,keepdims=True)
    C=sun.on(.44*s,.2)*.517; R=sun.ball(D,C,.55); R=np.where(R>0,R,.9); co=(D*R[...,None]).reshape(-1,3); zu,zl,_=sun.lines(AA); keep=((ZZ<zu+.03)&(ZZ>zl-.03)&(AA>.085)&(AA<.80)).ravel()
    # drawn where the picture has it, seen from the front
    uu=(np.abs(co[:,0])-.05)/.80; uv=np.stack([uu if s>0 else 1-uu,(co[:,2]+.06)/.52],-1).clip(0,1); tri=[]
    for y in range(n):
        for x in range(n):
            p=y*(n+1)+x; q=p+n+1; t=[(p,p+1,q+1),(p,q+1,q)] if keep[p]|keep[p+1]|keep[q]|keep[q+1] else []; tri+= t if s>0 else [(b,a_,c) for a_,b,c in t]
    make('Eye%d'%i,co,tri,uv,mat('Eye%d'%i,'eye%d.png'%i,emit=.12,rough=.9))
# rays: nineteen flat blades, in a ring just behind the middle of the ball
co=[];tri=[];uv=[]; n=12; rows=9
TIP=sun.TIP
for k in range(19):
    a=math.radians(77.3-k*360/19); out=np.array([math.cos(a),0,math.sin(a)]); side=np.array([math.sin(a),0,-math.cos(a)]); y=np.array([0,1.,0]); base=len(co); L0,L1=.90,TIP[k]
    for i in range(rows+1):
        v=i/rows; w=(1-v)**.94
        for j in range(n+1):
            t=2*math.pi*j/n; co.append(out*(L0+(L1-L0)*v)+side*.155*w*math.cos(t)+y*(.10*w*math.sin(t)+.04))
            uv.append(((k*3%4+.5+.485*math.cos(t))/4,.01+.98*v))
    for i in range(rows):
        for j in range(n): p=base+i*(n+1)+j; q=p+n+1; tri+=[(p,q,q+1),(p,q+1,p+1)]
make('Rays',co,tri,uv,mat('Fire','rays.png',emit=1.0,rough=1))
hm=bpy.data.materials.new('Halo'); hm.use_nodes=True; n_=hm.node_tree; n_.nodes.clear(); t_=n_.nodes.new('ShaderNodeTexImage'); t_.image=bpy.data.images.load(f('halo.png')); e_=n_.nodes.new('ShaderNodeEmission'); tr=n_.nodes.new('ShaderNodeBsdfTransparent'); mx=n_.nodes.new('ShaderNodeMixShader'); ou=n_.nodes.new('ShaderNodeOutputMaterial')
for a_,b_ in ((t_.outputs[0],e_.inputs[0]),(t_.outputs[1],mx.inputs[0]),(tr.outputs[0],mx.inputs[1]),(e_.outputs[0],mx.inputs[2]),(mx.outputs[0],ou.inputs[0])): n_.links.new(a_,b_)
try: hm.surface_render_method='BLENDED'
except Exception: pass
hm.use_transparent_shadow=True; ho=make('Halo',[(-2,.04,-2),(2,.04,-2),(2,.04,2),(-2,.04,2)],[(0,1,2),(0,2,3)],[(0,0),(1,0),(1,1),(0,1)],hm); ho.visible_shadow=False
# legs
gold=mat('Gold','gold.png',emit=.05,rough=.3,metal=.6,bump=.2)
def cat(P,k=5):
    P=np.array(P,float); Q=np.vstack([2*P[0]-P[1],P,2*P[-1]-P[-2]]); o=[]
    for i in range(1,len(P)):
        for t in np.linspace(0,1,k,endpoint=False): a,b,c,d=Q[i-1:i+3]; o.append(.5*(2*b+(c-a)*t+(2*a-5*b+4*c-d)*t*t+(3*b-a-3*c+d)*t**3))
    return np.array(o+[P[-1]])
for s in (() if 'flat' in A else (-1,1)):
    pr=[(.26,-.10,-.86,.085,.085),(.27,-.27,-.93,.105,.10),(.275,-.40,-1.02,.098,.092),(.275,-.45,-1.13,.078,.076),(.27,-.44,-1.26,.076,.082),(.265,-.41,-1.39,.050,.054),(.265,-.40,-1.47,.043,.048),(.265,-.42,-1.535,.052,.056)]
    q=cat(pr); co,tri,uv=tube([(s*p[0],p[1],p[2]) for p in q],[(p[3]*.66*(1+.05*math.sin(i*1.9)),p[4]*.66*(1+.05*math.sin(i*2.3))) for i,p in enumerate(q)],18); make('Leg%d'%(s>0),co,tri,uv,gold)
    ft=[(.265,-.355,-1.555,.016,.018),(.265,-.375,-1.55,.038,.036),(.268,-.44,-1.55,.040,.044),(.275,-.54,-1.575,.044,.033),(.285,-.63,-1.587,.056,.026),(.29,-.665,-1.59,.048,.019),(.29,-.68,-1.59,.012,.008)]
    q=cat(ft); co,tri,uv=tube([(s*p[0],p[1],p[2]) for p in q],[(p[3],p[4]) for p in q],16); make('Foot%d'%(s>0),co,tri,uv,gold)
    for j,(dx,l,r) in enumerate(((-.036,.07,.019),(-.006,.066,.014),(.018,.056,.013),(.039,.043,.012))):
        q=[(s*(.29+dx),-.645-l*t,-1.588+.004*math.sin(t*3)) for t in (0,.35,.7,.92,1)]; co,tri,uv=tube(q,[(r*w,r*w) for w in (1,1.02,.95,.6,.05)],10); make('Toe',co,tri,uv,gold)
if 'flat' in A:
    # squash it front to back: the face keeps more of its depth than the back does
    front=float(A[A.index('flat')+1])
    for o in sc.objects:
        if o.type!='MESH' or o.name=='Halo': continue
        for v in o.data.vertices: v.co.y*= .5 if o.name=='Rays' else front if v.co.y<0 else front*.5
        o.data.update()
if 'export' in A:
    out=A[A.index('export')+1]; os.makedirs(out,exist_ok=True); import shutil
    dg=bpy.context.evaluated_depsgraph_get(); me=bpy.data.meshes.new_from_object(H.evaluated_get(dg)); H.modifiers.clear(); H.data=me
    def join(name,want):
        os_=[o for o in sc.objects if o.type=='MESH' and want(o)]; bpy.ops.object.select_all(action='DESELECT')
        for o in os_: o.select_set(True)
        bpy.context.view_layer.objects.active=os_[0]; bpy.ops.object.join(); os_[0].name=name; os_[0].data.name=name; return os_[0]
    legs=lambda s: (lambda o: o.name.startswith(('Leg','Foot','Toe')) and o.data.vertices[0].co.x*s>0)
    P=[H,join('EyeLeft',lambda o:o.name=='Eye0'),join('EyeRight',lambda o:o.name=='Eye1'),join('Rays',lambda o:o.name=='Rays')]+([] if 'flat' in A else [join('LegLeft',legs(-1)),join('LegRight',legs(1))])
    for im in bpy.data.images:
        if im.filepath: shutil.copy(bpy.path.abspath(im.filepath),out)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out,NAME+'.blend')); bpy.ops.file.make_paths_relative() if False else None
    bpy.ops.object.select_all(action='DESELECT')
    for o in P: o.select_set(True)
    bpy.ops.export_scene.fbx(filepath=os.path.join(out,NAME+'.fbx'),use_selection=True,path_mode='COPY',embed_textures=True,mesh_smooth_type='FACE',add_leaf_bones=False,bake_anim=False)
    print('OUT',[(o.name,sum(len(p.vertices)-2 for p in o.data.polygons)) for o in P])
# light: hard, from the upper left, as in the picture
def sunlamp(rot,e,c,ang=2):
    l=bpy.data.lights.new('s','SUN'); l.energy=e; l.color=c; l.angle=math.radians(ang); o=bpy.data.objects.new('s',l); sc.collection.objects.link(o); o.rotation_euler=Vector(rot).to_track_quat('-Z','Y').to_euler()
sunlamp((1.1,.85,-1.0),5.0,(1,.93,.86)); sunlamp((-.3,1,.2),.35,(.8,.5,1),30)
w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs[0].default_value=(.012,.01,.03,1); w.node_tree.nodes['Background'].inputs[1].default_value=1
cam=bpy.data.objects.new('c',bpy.data.cameras.new('c')); cam.data.sensor_fit='HORIZONTAL'; sc.collection.objects.link(cam); sc.camera=cam
try: sc.render.engine='BLENDER_EEVEE'
except Exception: sc.render.engine='BLENDER_EEVEE_NEXT'
sc.view_settings.view_transform='Standard'
print("TRIS",{o.name:len(o.evaluated_get(bpy.context.evaluated_depsgraph_get()).data.polygons) for o in sc.objects if o.type=='MESH' and 'Toe' not in o.name})
def shot(name,yaw,pitch,roll,dist,lens,res,target=(0,0,0),shift=(0,0)):
    yaw,pitch=math.radians(yaw),math.radians(pitch); p=Vector((math.sin(yaw)*math.cos(pitch),-math.cos(yaw)*math.cos(pitch),math.sin(pitch)))*dist+Vector(target)
    q=(Vector(target)-p).to_track_quat('-Z','Y').to_matrix().to_4x4(); cam.matrix_world=Matrix.Translation(p)@q@Matrix.Rotation(math.radians(roll),4,'Z'); cam.data.lens=lens; cam.data.shift_x,cam.data.shift_y=shift
    sc.render.resolution_x,sc.render.resolution_y=res; sc.render.filepath=f(name); bpy.ops.render.render(write_still=True)
# the picture's own camera: 6.5 degrees to one side, tipped 8. Ball radius 457/1340 of the width
D=9; asin=math.asin(1/D); r=457/1340; lens=36*r/math.tan(asin)
if 'bake' in A:
    # the skin as it is lit, seen square on: what the game's copy is painted with
    for o in sc.objects:
        if o.type=='MESH' and o.name!='Head': o.hide_render=True
    cam.data.type='ORTHO'; cam.data.ortho_scale=2.3; sc.render.film_transparent=True; shot('bake.png',0,0,0,9,50,(1840,1840))
if 'match' in A: shot(PRE+'_match.png',-6.5,0,-8,D,lens,(1005,1140),(0,0,0),((670-640)/1340,(762-760)/1340))
if 'views' in A:
    for i,(y,p) in enumerate(((-38,4),(35,-12),(0,0),(150,8) if 'flat' not in A else (-84,0))): shot(PRE+'_v%d.png'%i,y,p,0,D,lens*.78,(700,700),(0,0,-.05))
