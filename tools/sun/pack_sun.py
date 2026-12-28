"""The sun in the sky, for the game: python pack_sun.py OUT (a folder for Blob01.luau.. and Index.luau).
Only ever seen from the front, so there is no back, and every triangle is spent on the face. It is
painted, not textured: Neon shows a mesh's own colours whatever the light, which the night needs.
Needs bake.png (scene.py -- flat 0.25 bake) and rays.png (sun.py small) beside it."""
import numpy as np, sys, os, struct, base64, hashlib
from PIL import Image
HERE=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,HERE); import sun
FLAT=.25; rng=np.random.default_rng(2); SM=sun.SM; mix=sun.mix; C=sun.C; meshes={}
def look(im,u,v): # colours at points across a picture, blended
    h,w=im.shape[:2]; x=np.clip(u*w-.5,0,w-1.001); y=np.clip(v*h-.5,0,h-1.001); i=x.astype(int); j=y.astype(int); f=(x-i)[...,None]; g=(y-j)[...,None]
    return (im[j,i]*(1-f)+im[j,i+1]*f)*(1-g)+(im[j+1,i]*(1-f)+im[j+1,i+1]*f)*g
# the face: even rings, in quarters
N=100; ring=[np.zeros((1,2))]
for i in range(1,N+1): a=np.arange(6*i)*2*np.pi/(6*i); ring.append(np.stack([np.cos(a),np.sin(a)],-1)*(i/N))
a=np.arange(6*N)*2*np.pi/(6*N); q=np.concatenate(ring); d=np.stack([q[:,0],-np.sqrt(np.maximum(1-(q**2).sum(1),0)),q[:,1]],-1)
skirt=np.stack([np.cos(a)*.97,np.full(6*N,.24),np.sin(a)*.97],-1); d=np.concatenate([d,skirt/np.linalg.norm(skirt,axis=1)[:,None]])
co=d*sun.radius(d)[0][:,None]; bake=np.asarray(Image.open(os.path.join(HERE,'bake.png')).convert('RGBA')).astype(float)
s=np.hypot(co[:,0],co[:,2]); k=np.minimum(1,.975/np.maximum(s,1e-6)); s=np.where(d[:,1]>-.2,k,1); col=look(bake[...,:3],.5+co[:,0]*s/2.3,.5-co[:,2]*s/2.3)
co[:,1]*=FLAT; start=lambda i: 0 if i==0 else 1+3*i*(i-1); tri=[]
for i in range(1,N+1):
    for side in range(6):
        for j in range(i):
            o=start(i)+(side*i+j)%(6*i); o2=start(i)+(side*i+j+1)%(6*i); p=start(i-1)+(side*(i-1)+j)%max(6*(i-1),1); tri.append((o,o2,p))
            if j<i-1: tri.append((o2,start(i-1)+(side*(i-1)+j+1)%(6*(i-1)),p))
b=start(N); n=6*N
for j in range(n): tri+=[(b+n+j,b+n+(j+1)%n,b+j),(b+n+(j+1)%n,b+(j+1)%n,b+j)]
tri=np.array(tri)
# the eyes are holes in the face, with the whites and the sliding pupils on flat sheets behind
# it: that way the lids always cover them, wherever they look
def opening(x,z,y): # more than 0 inside an eye
    A=np.abs(x); zu,zl,_=sun.lines(np.clip(A,.07,.81)); return np.where(y<0,np.minimum(np.minimum(zu-z,z-zl),np.minimum(A-.085,.80-A)),-1)
g=opening(co[:,0],co[:,2],co[:,1]); g=np.where(np.abs(g)<1e-4,-1e-4,g); inside=(g[tri]>0).sum(1); P=list(co); K=list(col); G=list(g); cut={}; keep=[t for t in tri[inside==0]]
def edge(i,j):
    k=(min(i,j),max(i,j))
    if k not in cut:
        lo,hi=0.,1.; p,q=P[k[0]],P[k[1]]
        for _ in range(18):
            m=(lo+hi)/2; x=p+(q-p)*m; same=(opening(x[0],x[2],x[1])>0)==(G[k[0]]>0); lo,hi=(m,hi) if same else (lo,m)
        o=k[0] if G[k[0]]<=0 else k[1]; cut[k]=len(P); P.append(p+(q-p)*lo); K.append(K[o])
    return cut[k]
for t in tri[(inside>0)&(inside<3)]:
    r=[int(v) for v in t]
    while not (G[r[0]]>0)!=(G[r[1]]>0) or not (G[r[0]]>0)!=(G[r[2]]>0): r=r[1:]+r[:1] # r[0] is the odd one out
    p,q=edge(r[0],r[1]),edge(r[0],r[2])
    keep+= [(p,r[1],r[2]),(p,r[2],q)] if G[r[0]]>0 else [(r[0],p,q)]
co=np.array(P); col=np.array(K); tri=np.array(keep); m=co[tri].mean(1); part=(m[:,0]>0)*1+(m[:,2]>0)*2
for k in range(4): meshes['Face%d'%(k+1)]=(co,tri[part==k],col)
near=(np.abs(co[:,0])>.03)&(np.abs(co[:,0])<.86)&(co[:,2]>-.12)&(co[:,2]<.50)&(co[:,1]<0); BACK=co[near,1].max()+.012; print('eyes lie at',round(BACK,3),'lids from',round(co[near,1].min(),3))
def sheet(A,s): n,m=A.shape; i=(np.arange(n-1)[:,None]*m+np.arange(m-1)).ravel(); t=np.concatenate([np.stack([i,i+1,i+m+1],-1),np.stack([i,i+m+1,i+m],-1)]); return t if s>0 else t[:,::-1]
for k,s in ((1,-1),(2,1)):
    A,Z=np.meshgrid(np.linspace(0,.93,124),np.linspace(-.12,.50,82)); zu,zl,_=sun.lines(np.clip(A,.07,.81))
    w=mix(C(214,200,224),C(140,116,158),(rng.random(A.shape)>.62)*SM(-.1,.8,(.81-A if s<0 else A-.07)/.74)*.85)
    dark=np.maximum(np.maximum(SM(.030,.010,zu-Z),SM(.27,.17,A)*SM(.05,.0,zu-Z-.045)*.9),SM(.62,.74,A)*SM(.06,0,zu-Z-.045)*(s>0)*.8); w=mix(w,C(10,16,9),np.clip(dark,0,1))
    meshes['EyeWhite%d'%k]=(np.stack([A*s,0*A+BACK,Z],-1).reshape(-1,3),(lambda f:f[(np.hypot(A,Z).ravel()[f]<.90).all(1)])(sheet(A,s)),w.reshape(-1,3))
    U,Z=np.meshgrid(np.linspace(-1,1,9),np.linspace(-.10,.48,30)); h=np.clip((Z-.05)/.27,-.3,1.3); x=.447*s+U*(.043+.047*h)
    meshes['Pupil%d'%k]=(np.stack([x,0*x+BACK-.008,Z],-1).reshape(-1,3),sheet(x,1),mix(C(4,12,5),C(8,26,10),SM(1,.2,np.abs(U))*SM(.0,.3,Z)).reshape(-1,3))
# the rays, their front halves only
fire=np.asarray(Image.open(os.path.join(HERE,'rays.png')).convert('RGB')).astype(float); n,rows=14,34; R={0:([],[],[]),1:([],[],[])}
for k in range(19):
    an=np.radians(77.3-k*360/19); out=np.array([np.cos(an),0,np.sin(an)]); side=np.array([np.sin(an),0,-np.cos(an)]); P,T,K=R[k%2]; base=len(P)*(rows+1)*(n+1)
    v=np.linspace(0,1,rows+1)[:,None]; t=np.linspace(-1,1,n+1)[None]; w=(1-v)**.94; L=.90+(sun.TIP[k]-.90)*v
    P.append((out*L[...,None]+side*(.155*w*t)[...,None]+np.array([0,1.,0])*(.02-.05*w*np.sqrt(np.maximum(1-t*t,0)))[...,None]).reshape(-1,3))
    K.append(look(fire,((k*3%4+.5+.485*t)/4+0*v),1-(.01+.98*v)+0*t).reshape(-1,3))
    for i in range(rows):
        for j in range(n): p=base+i*(n+1)+j; q=p+n+1; T+=[(p,p+1,q+1),(p,q+1,q)]
for k,(P,T,K) in R.items(): meshes['Rays%d'%(k+1)]=(np.concatenate(P),np.array(T),np.concatenate(K))
if __name__=="__main__":
    blob=bytearray(); rows=[]
    for name,(p,t,c) in meshes.items():
        used,inv=np.unique(t,return_inverse=True); p=p[used]; c=c[used]; t=inv.reshape(-1,3); p=np.stack([-p[:,0],p[:,2],p[:,1]],-1) # looks along -Z
        f=np.cross(p[t[:,1]]-p[t[:,0]],p[t[:,2]]-p[t[:,0]]); flip=f[:,2].sum()>0
        if flip: t=t[:,::-1]; f=-f
        nn=np.zeros_like(p); [np.add.at(nn,t[:,i],f) for i in range(3)]; nn/=np.maximum(np.linalg.norm(nn,axis=1,keepdims=True),1e-9); nn[np.linalg.norm(nn,axis=1)<.5]=(0,0,-1)
        lo,hi=p.min(0),p.max(0); mid=(lo+hi)/2; u=(hi-lo).max()/2/32000; assert len(p)<65535 and len(t)<20000,(name,len(p),len(t))
        rec=np.zeros(len(p),dtype=[('p','<i2',3),('n','i1',3),('c','u1',3)]); rec['p']=np.round((p-mid)/u); rec['n']=np.round(nn*127); rec['c']=np.clip(np.round(c),0,255)
        data=rec.tobytes()+t.astype('<u2').tobytes(); V=lambda v:"V(%.6f, %.6f, %.6f)"%tuple(v)
        rows.append('\t\t{ Name = "%s", Hash = "%s", At = %d, Vertices = %d, Triangles = %d, Unit = %.12f, Size = %s, Middle = %s },'%(name,hashlib.sha1(data+str(u).encode()).hexdigest()[:12],len(blob),len(p),len(t),u,V(hi-lo),V(mid))); blob+=data
        print(name,len(p),len(t),'flipped' if flip else '',f[:,2].max()<=1e-7)
    out=sys.argv[1]; os.makedirs(out,exist_ok=True); s=base64.b64encode(bytes(blob)).decode(); Z=190000; parts=[s[i:i+Z] for i in range(0,len(s),Z)]
    for i,x in enumerate(parts): open(os.path.join(out,'Blob%02d.luau'%(i+1)),'w',newline='\n').write('return "%s"\n'%x)
    open(os.path.join(out,'Index.luau'),'w',newline='\n').write('-- Made by tools/sun/pack_sun.py. The sun has a radius of 1 and looks along -Z.\nlocal V = Vector3.new\nreturn {\n\tChunks = %d,\n\tMeshes = {\n%s\n\t},\n}\n'%(len(parts),'\n'.join(rows)))
    print('blob',len(blob),'chunks',len(parts))
