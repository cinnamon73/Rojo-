import bpy,math,random,sys
from mathutils import Vector as V
# Pixels in, y down, as on the screen; z comes towards you. 100 pixels are one unit.
W,H=800,440
def P(x,y,z=0): return V((x/100,-y/100,z/100))
def start():
    NOW[0]="badge"
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.preferences.addon_enable(module="cycles"); MATS.clear()
MATS={}
NOW=["badge"]
def part(n): NOW[0]=n # what comes next belongs to this piece
def lin(h):
    h=h.lstrip('#'); return tuple((int(h[i:i+2],16)/255)**2.2 for i in (0,2,4))+(1,)
def mat(name,col,metal=0,rough=.5,wear=None,dirt=.55,glow=0,scale=9,coat=0,bump=.15,col2=None):
    if name in MATS: return MATS[name]
    m=bpy.data.materials.new(name); MATS[name]=m; m.use_nodes=True; t=m.node_tree; N=t.nodes; L=t.links; b=N["Principled BSDF"]
    co=N.new("ShaderNodeTexCoord"); no=N.new("ShaderNodeTexNoise"); no.inputs["Scale"].default_value=scale; no.inputs["Detail"].default_value=8; no.inputs["Roughness"].default_value=.65; L.new(co.outputs["Object"],no.inputs["Vector"])
    def mix(f,a,bb,mode="MIX"):
        x=N.new("ShaderNodeMix"); x.data_type="RGBA"; x.blend_type=mode
        for s,v in ((x.inputs[0],f),(x.inputs[6],a),(x.inputs[7],bb)):
            if hasattr(v,"links") or hasattr(v,"node"): L.new(v,s)
            else: s.default_value=v
        return x.outputs[2]
    def ramp(s,a,bb):
        r=N.new("ShaderNodeMapRange"); r.inputs[1].default_value=a; r.inputs[2].default_value=bb; L.new(s,r.inputs[0]); return r.outputs[0]
    c=lin(col); dk=tuple(x*(1-dirt) for x in c[:3])+(1,); out=mix(ramp(no.outputs["Fac"],.38,.62),dk,lin(col2) if col2 else c)
    ao=N.new("ShaderNodeAmbientOcclusion"); ao.inputs["Distance"].default_value=.09; out=mix(ramp(ao.outputs["AO"],.25,.95),tuple(x*.18 for x in c[:3])+(1,),out)
    if wear:
        bv=N.new("ShaderNodeBevel"); bv.inputs["Radius"].default_value=.022; g=N.new("ShaderNodeNewGeometry"); d=N.new("ShaderNodeVectorMath"); d.operation="DOT_PRODUCT"; L.new(bv.outputs[0],d.inputs[0]); L.new(g.outputs["True Normal"],d.inputs[1])
        e=ramp(d.outputs["Value"],.985,.88); k=N.new("ShaderNodeMath"); k.operation="MULTIPLY"; L.new(e,k.inputs[0]); L.new(ramp(no.outputs["Fac"],.3,.55),k.inputs[1]); out=mix(k.outputs[0],out,lin(wear))
    L.new(out,b.inputs["Base Color"]); b.inputs["Metallic"].default_value=metal; b.inputs["Coat Weight"].default_value=coat
    L.new(ramp(no.outputs["Fac"],.2,.8),(rm:=N.new("ShaderNodeMapRange")).inputs[0]); rm.inputs[3].default_value=min(rough+.16,1); rm.inputs[4].default_value=max(rough-.1,.03); L.new(rm.outputs[0],b.inputs["Roughness"])
    if bump:
        bp=N.new("ShaderNodeBump"); bp.inputs["Strength"].default_value=bump; bp.inputs["Distance"].default_value=.02; L.new(no.outputs["Fac"],bp.inputs["Height"]); L.new(bp.outputs[0],b.inputs["Normal"])
    if glow: L.new(out,b.inputs["Emission Color"]); b.inputs["Emission Strength"].default_value=glow
    return m
def liquid(name,hot,mid,deep,glow=1.6,scale=5,stretch=3.5,cy=95,h=18):
    """Something alive in a bar: bright along the top, dark below, with swirls drawn out along it."""
    if name in MATS: return MATS[name]
    m=bpy.data.materials.new(name); MATS[name]=m; m.use_nodes=True; t=m.node_tree; N=t.nodes; L=t.links; b=N["Principled BSDF"]
    g=N.new("ShaderNodeNewGeometry"); mp=N.new("ShaderNodeMapping"); mp.inputs["Scale"].default_value=(1/stretch,1,1); L.new(g.outputs["Position"],mp.inputs[0])
    n=N.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value=scale; n.inputs["Detail"].default_value=5; n.inputs["Distortion"].default_value=1.6; L.new(mp.outputs[0],n.inputs["Vector"])
    s=N.new("ShaderNodeSeparateXYZ"); L.new(g.outputs["Position"],s.inputs[0]); r=N.new("ShaderNodeMapRange"); r.inputs[1].default_value=-(cy+h)/100; r.inputs[2].default_value=-(cy-h)/100; L.new(s.outputs[1],r.inputs[0])
    a=N.new("ShaderNodeMath"); a.operation="MULTIPLY_ADD"; a.inputs[1].default_value=.75; L.new(n.outputs["Fac"],a.inputs[0]); k=N.new("ShaderNodeMath"); k.operation="MULTIPLY"; k.inputs[1].default_value=.55; L.new(r.outputs[0],k.inputs[0]); L.new(k.outputs[0],a.inputs[2])
    c=N.new("ShaderNodeValToRGB"); e=c.color_ramp.elements; e[0].position=.3; e[0].color=lin(deep); e[1].position=.9; e[1].color=lin(hot); x=e.new(.62); x.color=lin(mid); L.new(a.outputs[0],c.inputs[0])
    b.inputs["Base Color"].default_value=tuple(v*.5 for v in lin(deep)[:3])+(1,); L.new(c.outputs[0],b.inputs["Emission Color"]); b.inputs["Emission Strength"].default_value=.95; b.inputs["Roughness"].default_value=.22; b.inputs["Coat Weight"].default_value=.25
    return m
def light(name,col,s=3): 
    if name in MATS: return MATS[name]
    m=bpy.data.materials.new(name); MATS[name]=m; m.use_nodes=True; b=m.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value=lin(col); b.inputs["Emission Color"].default_value=lin(col); b.inputs["Emission Strength"].default_value=s; return m
def glass(name="glass",tint="#ffffff"):
    if name in MATS: return MATS[name]
    m=bpy.data.materials.new(name); MATS[name]=m; m.use_nodes=True; t=m.node_tree; N=t.nodes; N.clear(); o=N.new("ShaderNodeOutputMaterial"); a=N.new("ShaderNodeBsdfTransparent"); g=N.new("ShaderNodeBsdfGlossy"); g.inputs["Roughness"].default_value=.06; g.inputs["Color"].default_value=lin(tint); x=N.new("ShaderNodeMixShader"); f=N.new("ShaderNodeLayerWeight"); f.inputs[0].default_value=.35
    t.links.new(f.outputs["Facing"],x.inputs[0]); t.links.new(a.outputs[0],x.inputs[1]); t.links.new(g.outputs[0],x.inputs[2]); t.links.new(x.outputs[0],o.inputs[0]); return m
def obj(me,m,bevel=0,smooth=False,seg=3):
    o=bpy.data.objects.new("o",me); o["part"]=NOW[0]; bpy.context.collection.objects.link(o); me.materials.append(m)
    if smooth:
        for p in me.polygons: p.use_smooth=True
    if bevel: b=o.modifiers.new("b","BEVEL"); b.width=bevel/100; b.segments=seg; b.limit_method="ANGLE"; b.angle_limit=.5; b.harden_normals=False
    return o
def mesh(v,f,m,bevel=0,smooth=False):
    me=bpy.data.meshes.new("m"); me.from_pydata([P(*a) for a in v],[],f); me.validate(); import bmesh; b=bmesh.new(); b.from_mesh(me); bmesh.ops.recalc_face_normals(b,faces=b.faces); b.to_mesh(me); b.free(); return obj(me,m,bevel,smooth)
def prism(pts,z0,z1,m,bevel=2):
    n=len(pts); return mesh([(x,y,z0) for x,y in pts]+[(x,y,z1) for x,y in pts],[list(range(n)),list(range(n,2*n))]+[[i,(i+1)%n,n+(i+1)%n,n+i] for i in range(n)],m,bevel)
def box(x,y,w,h,z0,z1,m,bevel=2,a=0,r=0):
    c=[(-w/2,-h/2),(w/2,-h/2),(w/2,h/2),(-w/2,h/2)]
    if r: c=[(sx*(w/2-r)+r*math.cos(t),sy*(h/2-r)+r*math.sin(t)) for sx,sy,t0 in ((1,1,0),(-1,1,90),(-1,-1,180),(1,-1,270)) for t in [math.radians(t0+k*15) for k in range(7)]]
    q=math.radians(a); return prism([(x+p*math.cos(q)-s*math.sin(q),y+p*math.sin(q)+s*math.cos(q)) for p,s in c],z0,z1,m,bevel)
def pol(x,y,r,a): a=math.radians(a); return (x+r*math.cos(a),y+r*math.sin(a))
def disc(x,y,r,z0,z1,m,bevel=2,n=64): return prism([pol(x,y,r,i*360/n) for i in range(n)],z0,z1,m,bevel)
def sector(x,y,r0,r1,a0,a1,z0,z1,m,bevel=1,n=40):
    k=[a0+(a1-a0)*i/n for i in range(n+1)]; return prism([pol(x,y,r1,a) for a in k]+[pol(x,y,r0,a) for a in reversed(k)],z0,z1,m,bevel)
def ring(x,y,r0,r1,z0,z1,m,bevel=2,n=72):
    v=[];f=[]
    for i in range(n):
        a=i*360/n
        for r,z in ((r0,z0),(r1,z0),(r1,z1),(r0,z1)): v.append((*pol(x,y,r,a),z))
        j=(i+1)%n; f+=[[i*4+k,i*4+(k+1)%4,j*4+(k+1)%4,j*4+k] for k in range(4)]
    return mesh(v,f,m,bevel,False)
def dome(x,y,r,h,z,m,ry=None,n=32,k=12):
    ry=ry or r; v=[(x,y,z+h)]; f=[]
    for i in range(1,k+1):
        t=i/k*math.pi/2
        for j in range(n): a=j*2*math.pi/n; v.append((x+r*math.sin(t)*math.cos(a),y+ry*math.sin(t)*math.sin(a),z+h*math.cos(t)))
    for j in range(n):
        f.append([0,1+j,1+(j+1)%n])
        for i in range(k-1): a=1+i*n; f.append([a+j,a+n+j,a+n+(j+1)%n,a+(j+1)%n])
    return mesh(v,f,m,0,True)
def lathe(prof,m,y=95,z=0,axis="x",x=0,n=40,smooth=True,bevel=0):
    """prof: (along, radius). Turned about a line along x at height y, or along y at x."""
    v=[];f=[]
    for s,r in prof:
        for j in range(n):
            a=j*2*math.pi/n; u,w=r*math.cos(a),r*math.sin(a); v.append((s,y+u,z+w) if axis=="x" else (x+u,s,z+w))
    for i in range(len(prof)-1):
        for j in range(n): f.append([i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j])
    f+=[list(range(n)),list(range((len(prof)-1)*n,len(prof)*n))]
    o=mesh(v,f,m,bevel,smooth)
    if smooth: e=o.modifiers.new("e","EDGE_SPLIT"); e.split_angle=.6
    return o
def tube(pts,r,m,closed=False,taper=None,smooth=False,res=5):
    c=bpy.data.curves.new("c","CURVE"); c.dimensions="3D"; c.bevel_depth=r/100; c.bevel_resolution=res; c.use_fill_caps=True; s=c.splines.new("NURBS" if smooth else "POLY"); s.points.add(len(pts)-1)
    for i,p in enumerate(pts): q=P(*(p if len(p)>2 else (*p,0))); s.points[i].co=(*q,1); s.points[i].radius=taper(i/(len(pts)-1)) if taper else 1
    s.use_cyclic_u=closed
    if smooth: s.use_endpoint_u=True; s.order_u=3; s.resolution_u=10
    o=bpy.data.objects.new("t",c); o["part"]=NOW[0]; bpy.context.collection.objects.link(o); c.materials.append(m); return o
def facet(pts,c,z0,z1,m,base=-4,bevel=0):
    """An outline raised to one point in the middle: stars, gems, rays."""
    n=len(pts); v=[(*p,base) for p in pts]+[(*p,z0) for p in pts]+[(*c,z1)]
    return mesh(v,[list(range(n))]+[[i,(i+1)%n,n+(i+1)%n,n+i] for i in range(n)]+[[n+i,n+(i+1)%n,2*n] for i in range(n)],m,bevel)
def spike(x,y,a,r0,r1,wide,m,z0=0,z1=9):
    l,r,t=pol(x,y,r0,a-wide),pol(x,y,r0,a+wide),pol(x,y,r1,a); b=pol(x,y,r0,a); v=[(*l,-4),(*t,-4),(*r,-4),(*l,z0),(*t,z0+1),(*r,z0),(*b,z1)]
    return mesh(v,[[0,1,2],[0,1,4,3],[1,2,5,4],[3,4,6],[4,5,6],[0,3,6,5,2]],m)
def rivet(x,y,r,z,m): return dome(x,y,r,r*.75,z,m,n=14,k=5)
def shoot(paths,k=2.6,samples=64):
    """paths: {piece: file}. Each piece is pictured by itself, all in the same place and light."""
    sc=bpy.context.scene; c=bpy.data.cameras.new("c"); c.type="ORTHO"; c.ortho_scale=W/100; o=bpy.data.objects.new("c",c); o.location=(W/200-.2,-H/200+.2,12); bpy.context.collection.objects.link(o); sc.camera=o
    def area(loc,to,size,e,col):
        l=bpy.data.lights.new("l","AREA"); l.shape="RECTANGLE"; l.size,l.size_y=size; l.energy=e; l.color=col; a=bpy.data.objects.new("l",l); a.location=loc; a.rotation_euler=(V(to)-V(loc)).to_track_quat("-Z","Y").to_euler(); bpy.context.collection.objects.link(a)
    area((1,3.2,5),(3.5,-1.5,0),(5,1.4),420,(1,.93,.82)); area((-3,-1,3.5),(2,-1.5,0),(1.5,5),130,(.75,.85,1)); area((6,-7.5,3),(4,-2,0),(7,1.2),110,(1,.55,.35)); area((4,-2,9),(4,-2,0),(8,5),90,(1,1,1))
    w=bpy.data.worlds.new("w"); sc.world=w; w.use_nodes=True; t=w.node_tree; g=t.nodes.new("ShaderNodeTexCoord"); s=t.nodes.new("ShaderNodeSeparateXYZ"); t.links.new(g.outputs["Generated"],s.inputs[0]); r=t.nodes.new("ShaderNodeValToRGB"); e=r.color_ramp.elements; e[0].position=.3; e[0].color=(.02,.015,.02,1); e[1].position=.75; e[1].color=(.9,.85,.8,1); q=e.new(.52); q.color=(.12,.1,.12,1); mr=t.nodes.new("ShaderNodeMapRange"); mr.inputs[1].default_value=-1; t.links.new(s.outputs[1],mr.inputs[0]); t.links.new(mr.outputs[0],r.inputs[0]); t.links.new(r.outputs[0],t.nodes["Background"].inputs[0]); t.nodes["Background"].inputs[1].default_value=.9
    sc.render.resolution_x,sc.render.resolution_y=int(W*k),int(H*k); sc.render.film_transparent=True; sc.render.image_settings.color_mode="RGBA"; sc.render.engine="CYCLES"; sc.cycles.samples=samples; sc.cycles.use_denoising=True; sc.cycles.max_bounces=5; sc.view_settings.view_transform="Standard"
    try:
        p=bpy.context.preferences.addons["cycles"].preferences; p.compute_device_type="OPTIX"; p.get_devices(); [setattr(d,"use",d.type=="OPTIX") for d in p.devices]; sc.cycles.device="GPU"; sc.cycles.denoiser="OPTIX"
    except Exception as x: print("cpu",x)
    for piece,path in paths.items():
        for o in bpy.context.scene.objects:
            if "part" in o: o.hide_render=o["part"]!=piece
        sc.render.filepath=path; bpy.ops.render.render(write_still=True)
