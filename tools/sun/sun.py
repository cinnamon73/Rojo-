# The sun's shapes and textures, measured off the picture. Ball radius 1, x right, z up, looks along -y.
import numpy as np, sys
try: from PIL import Image
except ImportError: pass # inside Blender, where it is not needed
rng=np.random.default_rng(4); SM=lambda a,b,x: (lambda t:t*t*(3-2*t))(np.clip((x-a)/(b-a),0,1))
P=rng.permutation(4096); V=rng.random(4096)
def noise(p,f,seed=0):
    p=p*f+seed*17.13; i=np.floor(p).astype(np.int64); f=p-i; f=f*f*(3-2*f); out=0
    for dx in (0,1):
        for dy in (0,1):
            for dz in (0,1):
                h=V[P[(P[(P[(i[...,0]+dx)&4095]+i[...,1]+dy)&4095]+i[...,2]+dz)&4095]]
                out=out+h*(f[...,0] if dx else 1-f[...,0])*(f[...,1] if dy else 1-f[...,1])*(f[...,2] if dz else 1-f[...,2])
    return out
def fbm(p,f,n=4,seed=0): return sum(noise(p,f*2**k,seed+k)*.5**k for k in range(n))/sum(.5**k for k in range(n))
smax=lambda a,b,k: np.maximum(a,b)+np.maximum(k-np.abs(a-b),0)**2/(4*k)
def ball(d,c,r):
    c=np.asarray(c,float); b=d@c; q=r*r-(c@c-b*b)
    return np.where(q>0,b+np.sqrt(np.maximum(q,0)),0)
def chain(d,pts,rad,n=26):
    pts=np.asarray(pts,float); rad=np.asarray(rad,float); t=np.linspace(0,len(pts)-1,n); out=0
    for u in t:
        i=min(int(u),len(pts)-2); f=u-i; f2=f
        out=np.maximum(out,ball(d,pts[i]*(1-f2)+pts[i+1]*f2,rad[i]*(1-f2)+rad[i+1]*f2))
    return out
def on(x,z,h=0.): # a point over the front of the ball
    v=np.array([x,-np.sqrt(max(1-x*x-z*z,0)),z]); return v*(1+h)
TIP=[1.62,1.58,1.58,1.58,1.54,1.55,1.52,1.55,1.58,1.60,1.63,1.65,1.68,1.66,1.62,1.63,1.67,1.68,1.66]
def lines(a):
    t=np.clip((a-.10)/(.78-.10),0,1); base=.285+(.10-.285)*t; m=4*t*(1-t)
    return base+.112*m**.75, base-.108*m**.6, t
def radius(d):
    x,y,z=d[...,0],d[...,1],d[...,2]; front=SM(.15,-.15,y); a=np.abs(x)
    r=1+.012*(fbm(d,3.5,3,3)-.5)*2+.004*(fbm(d,16,3,9)-.5)*2
    # forehead, cheeks, jowls, chin
    r=smax(r,ball(d,on(0,.62,-.42),.45),.05)
    for s,k in ((-1,1.0),(1,.94)):
        r=smax(r,ball(d,on(.56*s,-.375,-.185),.305*k),.03)
        r=smax(r,ball(d,on(.47*s,-.70,-.19),.2),.09)
    r=smax(r,ball(d,on(.0,-.69,-.15),.235),.05)
    # eyes
    lid=np.zeros_like(r); hole=np.zeros_like(r)
    for s in (-1,1):
        side=SM(-.02,.02,x*s); up=.02 if s>0 else 0
        ca,sa=np.cos(-.27),np.sin(-.27); u=(a-.44)*ca+(z-.2)*sa; v=-(a-.44)*sa+(z-.2)*ca
        e=np.sqrt((u/.385)**2+(v/np.where(v>0,.285+up,.225))**2)
        C=on(.44*s,.2); C=C*.517; eye=ball(d,C,.55)
        zu,zl,t=lines(a)
        top=SM(-.05,.12,v)
        fr=SM(-.05,-.42,y); r=r-side*fr*(.035+(.045 if s>0 else .02)*top)*np.exp(-((e-1.07)/.075)**2)             # the crease all round
        r=r+side*fr*(.018+(.022 if s>0 else 0))*top*np.exp(-((e-1.33)/.17)**2) # the brow over it
        L=eye+.034*SM(1.08,.80,e)-.2*SM(1.0,1.12,e)
        L=L+.006*np.exp(-((np.minimum(np.abs(z-zu),np.abs(z-zl)))/.022)**2)     # rims
        r=np.where((side>.5)&(y<0),smax(r,L,.016),r)
        o=np.minimum(np.minimum(zu-z,z-zl),np.minimum(t,1-t)*.6-.012)
        o=SM(-.012,.022,o)*(side>.5)*(y<0); hole=np.maximum(hole,o); lid=np.maximum(lid,SM(1.03,.93,e)*(side>.5)*(y<0))
        r=r*(1-o)+(eye-.05)*o
    # nose
    r=smax(r,chain(d,[on(0,.50,-.10),on(0,.30,-.05),on(0,.14,.0),on(0,.0,.062),on(0,-.055,.078)],[.085,.09,.12,.155,.162]),.17)
    for s in (-1,1): r=smax(r,ball(d,on(.125*s,-.105,-.05),.115),.16)
    for s in (-1,1): r=r-.05*np.exp(-(((x-.075*s)/.04)**2+((z+.215)/.022)**2))*front
    # lips
    xs=np.linspace(-.29,.29,9); q=1-(xs/.29)**2
    up=chain(d,[on(X,-.425+.055*Q+.010*np.cos(X*21)*Q,-.035+.035*Q) for X,Q in zip(xs,q)],.018+.042*q,40)
    lo=chain(d,[on(X,-.432-.022*Q,-.045+.060*Q) for X,Q in zip(xs,q)],.018+.050*q,40)
    r0=r; r=smax(r,up,.014); r=smax(r,lo,.008)
    part=np.exp(-((z+.430-.024*(1-(x/.29)**2))/.010)**2)*(np.abs(x)<.30)*front
    r=r-.03*part
    lip=np.maximum(SM(.0,.012,up-r0),SM(.0,.012,lo-r0))*front*SM(.33,.27,np.abs(x))
    r=r-.03*np.exp(-(((np.abs(x)-.325)/.03)**2+((z+.43)/.06)**2))*front       # mouth corners
    r=r-.012*np.exp(-((x/.03)**2+((z+.30)/.04)**2))*front                       # under the nose
    return r,lid,hole,lip,part*lip
def dirs(th,ph): return np.stack([np.sin(th)*np.cos(ph),-np.cos(th),np.sin(th)*np.sin(ph)],-1)
def blur(im,s):
    f=np.fft.rfft2(im); h,w=im.shape; fy=np.fft.fftfreq(h)[:,None]; fx=np.fft.rfftfreq(w)[None]
    return np.fft.irfft2(f*np.exp(-2*(np.pi*s)**2*(fx*fx+fy*fy)),im.shape)
C=lambda *c: np.array(c,float)
def mix(a,b,t): return a*(1-t[...,None])+b*t[...,None]
def save(im,n): Image.fromarray(np.clip(im,0,255).astype(np.uint8)).save(n)
def head(N):
    g=(np.arange(N)+.5)/N*2-1; X,Z=np.meshgrid(g,-g); th=np.minimum(np.hypot(X,Z),1)*np.pi; d=dirs(th,np.arctan2(Z,X))
    r,lid,hole,lip,part=radius(d)
    # lava: red, with tangled orange and gold hairs gathered in patches
    w=d+.05*np.stack([fbm(d,9,2,s) for s in (21,22,23)],-1)
    rid=lambda f,s: 1-np.abs(noise(w,f,s)*2-1)
    hair=np.maximum(SM(.72,.96,rid(52,31))*SM(.25,.6,noise(d,30,40)),SM(.74,.96,rid(84,33))*SM(.25,.6,noise(d,44,41)))
    clump=SM(.50,.70,fbm(d,5.2,3,50)); mid=SM(.3,.7,fbm(d,24,3,60))
    col=mix(C(150,10,5),C(206,24,8),mid)
    col=mix(col,C(206,62,22),clump*.55*(1-.6*lid)); col=mix(col,C(228,120,38),hair*(.42+.58*clump)*(1-.35*lid)); col=mix(col,C(247,186,72),hair*clump*SM(.55,.8,noise(d,60,70))*.9)
    col=mix(col,C(112,8,6),SM(.62,.8,fbm(d,38,2,80))*.5*(1-clump))
    lipc=mix(C(196,14,14),C(214,30,22),fbm(d,30,2,90)); col=mix(col,lipc,lip*.93)
    col=mix(col,C(84,6,6),lip*SM(-.41,-.385,d[...,2])*.72)
    cav=np.zeros_like(r)
    for s,k in ((5,.010),(14,.03),(36,.07)): cav=np.maximum(cav,np.clip((blur(r,s*N/2048)-r)/k,0,1))
    cav=cav*(1-hole)*SM(.3,-.1,d[...,1]); col=mix(col,C(26,3,6),np.clip(cav*1.0,0,.93)); col=mix(col,C(30,2,4),part*.9); col=mix(col,C(20,4,4),hole)
    save(col,'head.png')
def small():
    # eyes: white with purple-grey grain, a wedge of near-black green
    M=512; g=(np.arange(M)+.5)/M; A,B=np.meshgrid(g,1-g) # A across, inner corner 0; B up
    grain=rng.random((M//3+1,M//3+1)).repeat(3,0).repeat(3,1)[:M,:M]
    for i,s in enumerate((-1,1)):
        a=.05+A*.80 if s>0 else .05+(1-A)*.80; z=-.06+B*.52; zu,zl,t=lines(a); x=a*s
        e=mix(C(232,216,240),C(150,124,168),(grain>.62)*SM(-.2,1,A if s<0 else A)*.9)
        h=np.clip((z-.05)/.27,0,1); cx=.455*s+(-.008+.0*h); half=.043+.047*h
        pu=SM(.006,-.006,np.abs(x-cx)-half)
        lash=SM(.028,.012,zu-z); corner=SM(.27,.17,a) if s>0 else SM(.27,.17,a); corner=corner*SM(.05,.0,zu-z-.045)
        corner2=SM(.62,.74,a)*SM(.06,.0,zu-z-.045)*(s>0)
        e=mix(e,C(3,9,3),np.clip(np.maximum(np.maximum(pu,lash),np.maximum(corner*.9,corner2*.8)),0,1)); save(e,'eye%d.png'%i)
    # rays: flame streaked along them, red at the edges and the tip. Four of them side by side
    W,H=256,512; out=[]
    for k in range(4):
        u=(np.arange(W)+.5)/W*2-1; v=(np.arange(H)+.5)/H; U,Vv=np.meshgrid(u,1-v); half=1; q=np.stack([U*5,Vv*2.6,np.full_like(U,k*9.)],-1)
        s1=fbm(q,2.0,3,5); q2=np.stack([U*9,Vv*3.4+U*1.2,np.full_like(U,k*5.)],-1); s2=fbm(q2,2,3,8)
        core=1-np.abs(U)**1.6-1.05*SM(.35,1.0,Vv)-.12
        f=core*.80-.13+(s1-.5)*2.5+(s2-.5)*1.7
        c=mix(C(120,10,4),C(204,42,10),SM(-.55,.0,f)); c=mix(c,C(240,122,22),SM(-.02,.26,f)); c=mix(c,C(242,218,28),SM(.24,.46,f)); c=mix(c,C(252,244,70),SM(.75,1.2,f)); out.append(c)
    save(np.concatenate(out,1),'rays.png')
    # the red glow round the rays, to go on a sheet behind them
    n=512; g=((np.arange(n)+.5)/n*2-1)*2; X,Y=np.meshgrid(g,-g); a=np.degrees(np.arctan2(Y,X)); R=np.hypot(X,Y); k=(77.3-a)*19/360; q=np.round(k); T=np.array(TIP)[q.astype(int)%19]
    off=np.abs(k-q)*2*np.pi/19*R; w=.155*np.clip((T-R)/(T-.9),0,1); m=((off<w)|(R<.95)).astype(float); al=np.clip(blur(m,9)*1.0+blur(m,24)*.45,0,1)*SM(2,1.75,R)
    Image.fromarray(np.dstack([np.full((n,n),235),40+30*al,np.full((n,n),6),al*215]).astype(np.uint8),'RGBA').save('halo.png')
    # gold
    G=512; g=(np.arange(G)+.5)/G; A,B=np.meshgrid(g,g); an=A*2*np.pi; q=np.stack([np.cos(an),np.sin(an),B*9],-1)
    k=fbm(q,2.6,4,7); c=mix(C(196,122,10),C(244,176,24),SM(.3,.6,k)); c=mix(c,C(255,214,84),SM(.62,.78,k)); save(c,'gold.png')
def mesh(nt,npn):
    # rings round the nose, close together on the face
    t=np.linspace(0,1,nt+1)[1:-1]; tt=np.pi*(t*.62+.38*t**2.2); T,F=np.meshgrid(tt,np.arange(npn)*2*np.pi/npn,indexing='ij'); D=dirs(T,F)
    D=np.concatenate([[[0,-1,0]],D.reshape(-1,3),[[0,1,0]]]); R=radius(D)[0]; th=np.arccos(np.clip(-D[:,1],-1,1)); ph=np.arctan2(D[:,2],D[:,0])
    uv=np.stack([.5+.5*th/np.pi*np.cos(ph),.5+.5*th/np.pi*np.sin(ph)],-1)
    idx=lambda i,j: 1+i*npn+j%npn; q=[]
    J=np.arange(npn); tri=[np.stack([np.zeros(npn,int),idx(0,J),idx(0,J+1)],-1)]
    for i in range(len(tt)-1):
        a,b,c,e=idx(i,J),idx(i+1,J),idx(i+1,J+1),idx(i,J+1); tri+= [np.stack([a,b,c],-1),np.stack([a,c,e],-1)]
    last=len(D)-1; i=len(tt)-1; tri.append(np.stack([idx(i,J),np.full(npn,last),idx(i,J+1)],-1))
    np.savez('head.npz',co=D*R[:,None],uv=uv,tri=np.concatenate(tri))

if __name__=="__main__":
    fine=len(sys.argv)>2
    {'head':lambda:head(2048 if fine else 1024),'small':small,'mesh':lambda:mesh(*((420,720) if fine else (260,440)))}[sys.argv[1]]()
