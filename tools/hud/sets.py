import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); from kit import *
from math import sin,cos,pi
CX,CY=85,95 # middle of the badge; the bar runs from 165 to 600 along the same line
RX,RY=640,300; MAPR=92
def steel(): return mat("steel","#8d949c",1,.32,"#e8eef2",.55)
def iron(): return mat("iron","#3b3e42",1,.48,"#a9b0b4",.5)
def brass(): return mat("brass","#c98f35",1,.27,"#ffe39a",.5)
def gold(): return mat("gold","#e0a02e",1,.2,"#fff0b0",.45)
def leather(): return mat("leather","#6b3c1c",0,.62,"#b57a48",.45,scale=16,bump=.5)
def pit(): return mat("pit","#15100f",0,.75,None,.6)
def under(x0,x1,y,full,metal,col,h=7): # experience: a thin inlaid line
    box((x0+x1)/2,y,x1-x0+8,h+6,-4,4,metal,2,r=4); box((x0+x1)/2,y,x1-x0,h,2,5,pit(),0)
    if full: lathe([(x0,h*.42),(x1,h*.42)],mat("xp",col,0,.25,glow=.45,dirt=.2),y=y,z=3)
def castle(full,outline,trimmat,r=2.6):
    prism(outline,-6,2,pit(),0)
    if full: 
        c=(sum(p[0] for p in outline)/len(outline),290); prism([(c[0]+(x-c[0])*.985,290+(y-290)*.72) for x,y in outline],0,7,liquid("moat","#c4e2f2","#7ba9c2","#2f5068",.25,cy=290,h=7),3)
    tube([(x,y,5) for x,y in outline],r,trimmat,True)
def base_ring(m,inner=None):
    ring(RX,RY,MAPR-6,MAPR+3,-5,6,m,3); ring(RX,RY,MAPR-9,MAPR-6,-5,3,inner or brass(),1)
def scout(full):
    s,i,b=steel(),mat("blued","#33475c",1,.33,"#b8d2e6",.5),brass(); glowt=light("glowb","#bfeaff",5)
    ring(CX,CY,48,62,-12,12,i,3); ring(CX,CY,53,57,10,16,b,1)
    for k in range(44): box(*pol(CX,CY,62.5,k*360/44),4,4.6,-8,8,s,1,a=k*360/44)
    for x,y,w,h in ((CX,CY-72,30,16),(CX-72,CY,16,30)):
        box(x,y,w,h,-8,8,i,3)
        for k in range(5): d=(k-2)*6; box(x+(d if w>h else 0),y+(0 if w>h else d),2.4 if w>h else h*.62,h*.95 if w>h else 2.4,6,10,s,.6)
    L=mat("lens","#10324f",0,.05,None,.3,glow=.35,coat=1,bump=0,col2="#3a86b8",scale=2); dome(CX,CY,49,13,-4,L,n=64)
    for a in range(0,360,90): p,q=pol(CX,CY,20,a),pol(CX,CY,46,a); tube([(*p,13),(*q,8)],1.1,glowt)
    for a in range(0,360,90):
        for k in (27,33,39): x,y=pol(CX,CY,k,a); box(x,y,1.5,7,8,13,glowt,0,a=a)
    part("body") # the bar: a rifle barrel, opened up
    lathe([(158,17),(162,23),(190,23),(194,19),(204,19)],i); box(176,CY-25,26,8,-6,6,s,2); [box(167+k*5,CY,2,40,18,25,s,.5) for k in range(4)]
    lathe([(200,15),(566,15)],pit(),z=-9); 
    if full: lathe([(203,13.5),(563,13.5)],liquid("ice","#d4f1ff","#3d9ede","#0c3c63",.62),z=-1)
    lathe([(202,15.5),(564,15.5)],glass(),z=-1)
    for y in (CY-18,CY+18): tube([(198,y,4),(568,y,4)],4.2,i)
    for x in (276,352,428,504): box(x,CY,8,46,12,20,s,2); rivet(x,CY-19,2.6,20,b); rivet(x,CY+19,2.6,20,b)
    lathe([(560,20),(566,23),(578,23),(582,17),(594,16),(596,21),(622,21),(624,17),(624,9)],i)
    for x in (601,608,615): box(x,CY,3.4,30,14,22,pit(),1)
    box(382,CY+33,360,13,-4,4,b,2); [box(206+k*17.6,CY+(31 if k%5 else 33),1.8,7 if k%5 else 12,3,5.4,pit(),0) for k in range(21)]
    if full: box(382,CY+40,360,3,3,6,light("xp2","#ffe9a8",1.6),0)
    castle(full,[(24,282),(232,282),(244,290),(232,298),(24,298)],i); base_ring(i); [box(*pol(RX,RY,MAPR+(9 if k%9 else 12),k*10-90),10 if k%9 else 17,2 if k%9 else 4.5,-2,4,s,.5,a=k*10-90) for k in range(36)]
def sheriff(full):
    b,s,l=brass(),steel(),leather(); g=mat("star","#d99a34",1,.24,"#ffeeb0",.45)
    pts=[pol(CX,CY+3,66 if k%2==0 else 29,-90+k*36) for k in range(10)]; facet(pts,(CX,CY+3),5,20,g,-8,1.5); tube([(*p,5) for p in pts],2.2,b,True)
    for k in range(5): x,y=pol(CX,CY+3,67,-90+k*72); dome(x,y,8,9,1,g,n=24); dome(x,y,8,6,-4,g,n=24)
    ring(CX,CY+3,19,25,8,20,b,2); disc(CX,CY+3,20,8,17,mat("enamel","#4a2a14",.3,.35,None,.4,coat=.6),1); [dome(*pol(CX,CY+3,22,k*18),2,2,20,b,n=8,k=4) for k in range(20)]
    part("body") # the belt
    up=[(x,CY-16+1.6*sin(x/46)) for x in range(160,618,9)]; lo=[(x,CY+18+1.6*sin(x/46)) for x in range(160,618,9)]; prism(up+lo[::-1],-8,0,l,2.5)
    for o in (up,lo):
        for (x,y) in o[::1]: box(x+2,y+(4 if o is up else -4),5.2,1.7,-1,2.4,mat("thread","#e2c48c",0,.8,None,.2),.5)
    bu=mat("buckle","#c98f35",1,.25,"#ffe39a",.5); ring(163,CY+1,13,20,-4,8,bu,2,n=8); box(163,CY+1,30,4,6,11,bu,1)
    case=mat("case","#e3a63c",1,.18,"#fff2bf",.35); tip=mat("tip","#c4552e",1,.28,"#ffc59a",.4)
    for k in range(14):
        x=200+k*29
        if full:
            lathe([(CY+26,8.8),(CY+23,8.8),(CY+22,7.4),(CY+20.5,7.4),(CY+19.5,8.5),(CY-15,8.3),(CY-18,7.2)],case,axis="y",x=x,z=7,n=24); lathe([(CY-17,7),(CY-24,6.8),(CY-30,5.2),(CY-34,2.6),(CY-35.5,.4)],tip,axis="y",x=x,z=7,n=24)
        for s2 in (-1,): prism([(x-11.5,CY-5),(x+11.5,CY-5),(x+11.5,CY+9),(x-11.5,CY+9)],0,17 if full else 6,l,5)
        if not full: disc(x,CY-14,6.5,-1,1.4,pit(),0,n=18); rivet(x,CY+2,2.2,6,b)
    under(196,584,CY+40,full,b,"#ffe2a0")
    cx=668; o=[pol(cx,CY,44-(6.5 if abs((a+30)%60-30)<10 else 0)*(cos(min(abs((a+30)%60-30),10)/10*pi/2)),a+30-90) for a in range(0,360,3)]; prism(o,-10,10,s,2.5); ring(cx,CY,7,11,9,13,iron(),1); disc(cx,CY,7,8,11,iron(),1)
    for k in range(6):
        x,y=pol(cx,CY,25,-90+k*60); ring(x,y,10,12,8,11.5,iron(),.8,n=32)
        if full: disc(x,y,10,6,12,case,1.5,n=32); ring(x,y,4,5,11,12.6,iron(),.3,n=24); dome(x,y,4,1.6,12,tip,n=16)
        else: disc(x,y,10,6,10.4,pit(),0,n=32)
    castle(full,[(24,282),(240,282),(240,298),(24,298)],b); base_ring(l,b); ring(RX,RY,MAPR+1,MAPR+5,-3,7,b,1.5); [dome(*pol(RX,RY,MAPR-1,k*30),4.4,5,5,b,n=16) for k in range(12)]
def gunner(full):
    i,s=iron(),steel(); o=mat("olive","#6f8f4e",.55,.42,"#dfe6d6",.5,scale=6); y=mat("hazard","#f0b41e",.1,.45,"#fff0b0",.35,glow=.25)
    prism([pol(CX,CY,66,k*45+22.5) for k in range(8)],-14,0,i,4); ring(CX,CY,48,61,-2,14,s,3); [rivet(*pol(CX,CY,54.5,k*45),4.4,13,i) for k in range(8)]
    disc(CX,CY,49,-4,2,mat("face","#14160f",0,.5,None,.3),0); 
    sector(CX,CY,33,43,140,265,2,5,light("pg","#57c64a",.8)); sector(CX,CY,33,43,268,325,2,5,light("py","#f0c02a",.9)); sector(CX,CY,33,43,328,400,2,5,light("pr","#f0401e",1.2))
    for k in range(14): a=140+k*20; x,yy=pol(CX,CY,29,a); box(x,yy,6 if k%2 else 8,1.8,2,4,light("tick","#e8e6d6",.8),0,a=a)
    part("needle"); a=0; d=(cos(a),sin(a)); n=(-d[1],d[0]); prism([(CX-d[0]*12+n[0]*4,CY-d[1]*12+n[1]*4),(CX+d[0]*40,CY+d[1]*40),(CX-d[0]*12-n[0]*4,CY-d[1]*12-n[1]*4)],9,13,light("needle","#ffede0",1),1); dome(CX,CY,7.5,8,9,s); part("body")
    tube([(CX+58,CY+22,-6),(CX+78,CY+30,-6),(200,CY+30,-6)],6,mat("pipe","#8a5a34",1,.35,"#ffc08a",.5),smooth=True)
    prism([(168,CY-24),(612,CY-24),(600,CY+24),(156,CY+24)],-12,-2,i,3); 
    for k in range(9):
        x=176+k*47.5; q=[(x+8,CY-19),(x+48,CY-19),(x+38,CY+19),(x-2,CY+19)]
        if full:
            prism(q,-4,11,o,3.5); rivet(x+14,CY-12,2.8,11,s); rivet(x+33,CY+12,2.8,11,s); [box(x+22+j*3,CY+j*5-3,13,1.1,10.4,11.6,s,0,a=-38+j*9) for j in range(k%3)]
        else: prism([(a+(x+23-a)*.06,CY+(b-CY)*.9) for a,b in q],-3,-.5,pit(),0); rivet(x+14,CY-12,2.4,-1,i); rivet(x+33,CY+12,2.4,-1,i)
    for x0,x1 in ((150,172),(604,622)): prism([(x0+6,CY-30),(x1+6,CY-30),(x1-6,CY+30),(x0-6,CY+30)],-12,14,s,3); rivet((x0+x1)/2+4,CY-22,3.6,14,i); rivet((x0+x1)/2-4,CY+22,3.6,14,i)
    box(390,CY+42,400,14,-6,2,i,2)
    if full: [prism([(x+8,CY+37),(x+20,CY+37),(x+12,CY+47),(x,CY+47)],0,5,y,1) for x in range(194,572,22)]
    castle(full,[(32,281),(240,281),(230,299),(22,299)],s,3); base_ring(i,s); [rivet(*pol(RX,RY,MAPR-1,k*45+22.5),6,4,s) for k in range(8)]
    for k in range(4): x,yy=pol(RX,RY,MAPR+2,k*90); box(x,yy,16,36,-7,8,s,3,a=k*90)
def warlock(full):
    g=gold(); v=mat("violet","#4b2077",.35,.35,"#b98ae0",.5,coat=.5)
    al=lambda w,h,n=26:[(CX+w*(-1+2*t/n),CY-h*abs(sin(pi*t/n))**.9) for t in range(n+1)]+[(CX+w*(1-2*t/n),CY+h*abs(sin(pi*t/n))**.9) for t in range(1,n)]
    prism(al(74,48),-14,-3,v,3); tube([(x,y,-1) for x,y in al(74,48)],4,g,True); prism(al(64,38),-6,0,pit(),0)
    e=mat("white","#efe2ec",0,.15,None,.18,coat=1,bump=.05,col2="#fff6fa",scale=7); dome(CX,CY,62,22,-14,e,ry=37,n=48)
    dome(CX,CY,30,16,2,liquid("iris","#f0b8ff","#9a38f0","#2c0860",.8,scale=7,stretch=1,h=30),n=48); ring(CX,CY,27,31,8,12,mat("limbal","#26063f",0,.2),1)
    prism([(CX,CY-25),(CX+4.5,CY-14),(CX+6.5,CY),(CX+4.5,CY+14),(CX,CY+25),(CX-4.5,CY+14),(CX-6.5,CY),(CX-4.5,CY-14)],14,20,mat("slit","#06010a",0,.1,coat=1,bump=0),1); dome(CX-11,CY-12,5,3,15,light("glint","#ffffff",4),n=14)
    lid=[(CX+64*(-1+2*t/26),CY-38*abs(sin(pi*t/26))**.9) for t in range(27)]; low=[(CX+64*(1-2*t/26),CY-20*abs(sin(pi*t/26))**.8) for t in range(27)]; prism(lid+low,4,19,v,3); tube([(x,y,19) for x,y in low],2.6,g)
    for a,l in ((-90,32),(-62,24),(-118,24),(90,24),(64,18),(116,18)): x,y=CX+52*cos(math.radians(a)),CY+45*sin(math.radians(a)); spike(x,y,a,0.1,l,0,g); facet([pol(x,y,7,a+90),pol(x,y,l,a),pol(x,y,7,a-90)],pol(x,y,l*.25,a),0,9,g)
    part("body") # the vial
    lathe([(176,18.5),(560,18.5),(580,15),(592,8),(595,1)],pit(),z=-12)
    if full:
        lathe([(190,16),(560,16),(578,13),(589,6),(591,1)],liquid("soul","#f2b8ff","#9a30ee","#2c0666",.7,scale=6),z=-1)
        for x,y,r in ((260,88,3.4),(318,101,2.4),(340,86,2),(415,99,3.6),(470,88,2.4),(498,101,2),(545,92,3)): dome(x,y,r,r,15,light("bub","#f4d0ff",1.1),n=14)
    lathe([(182,19),(560,19),(581,15.5),(594,8),(597,1)],glass("g2","#f2e0ff"),z=-1); box(372,CY-11,330,2.6,18,19,light("shine","#f0d8ff",.5),1)
    lathe([(160,11),(163,15),(174,15),(176,22),(184,24),(190,24),(193,21),(196,21)],g); lathe([(152,8),(162,10)],mat("cork","#a87444",0,.8,None,.4),z=0)
    for x in (300,440): lathe([(x-5,20),(x-3,22.5),(x+3,22.5),(x+5,20)],g,z=-1)
    for y0,s2 in ((CY-24,-1),(CY+24,1)): tube([(540,y0-s2*3,4),(565,y0,4),(590,y0-s2*6,4),(606,y0-s2*18,4)],4.4,g,taper=lambda t:1-.75*t,smooth=True)
    under(200,575,CY+38,full,g,"#ffe2a0")
    for k,(c,h) in enumerate((("#ff6a1e","#ffd08a"),("#45b8ff","#d8f4ff"),("#ffd21e","#fff6b8"),("#b24dff","#f0d0ff"))):
        x,y=222+k*50,34; on=full; q=[(x,y-19),(x+15,y),(x,y+19),(x-15,y)]; tube([(a,b,2) for a,b in q],2.6,g,True); prism(q,-5,1,pit(),0)
        facet([(x+(a-x)*.84,y+(b-y)*.84) for a,b in q],(x,y),3,13,mat(f"gem{k}" ,c,0,.08,h,.1,glow=1.3,coat=1,bump=0) if on else mat("dead","#2a1a38",0,.2,"#6d5585",.3,coat=1),0)
    castle(full,[(24,282)]+[(232+8*cos(a),290+8*sin(a)) for a in [(-90+k*22.5)*pi/180 for k in range(9)]]+[(24,298)],g); base_ring(g,v)
    for k in range(4): x,y=pol(RX,RY,MAPR,k*90); q=[(x,y-15),(x+12,y),(x,y+15),(x-12,y)]; tube([(a,b,6) for a,b in q],2.6,g,True); facet([(x+(a-x)*.9,y+(b-y)*.9) for a,b in q],(x,y),6,16,mat("gem3","#b24dff",0,.08,"#f0d0ff",.1,glow=1.3,coat=1,bump=0),0)
def blood(full):
    s=mat("dsteel","#77727a",1,.27,"#f2ecee",.5); r=mat("crim","#8c1420",.75,.3,"#ff8a80",.55,coat=.4); k0=mat("dark","#2b2226",1,.42,"#8f8488",.5)
    for m in (1,-1):
        f=lambda x,y:(CX+m*x,CY+y); sh=f(14,-6)
        tips=[f(32,-46),f(70,-44),f(62,-22),f(70,4),f(50,-2),f(44,20),f(28,10),f(10,26),f(6,-12)]
        facet(tips,f(34,-18),2,13,r,-6,1); tube([(*p,3) for p in tips],2,k0,True)
        for q in (f(70,-44),f(70,4),f(44,20)): tube([(*sh,10),(*f(34,-20),15),(*q,4)],3.2,k0,taper=lambda t:1.15-.7*t,smooth=True)
        facet([f(3,-20),f(8,-44),f(17,-18)],f(9,-24),10,18,r,0,.6) # ear
        facet([f(4,-10),f(13,-15),f(11,-7)],f(9,-11),26,28,light("beye","#ffd27a",6),20)
        facet([f(3,5),f(8,4),f(6,14)],f(6,7),22,25,mat("fang","#f2e8da",0,.3,None,.15),16)
    dome(CX,CY-6,19,26,2,r,ry=21,n=10,k=5).data.polygons.foreach_set("use_smooth",[False]*(10+10*4)); facet([(CX-13,CY+8),(CX+13,CY+8),(CX,CY+44)],(CX,CY+16),8,20,r,-4,1)
    part("body"); lathe([(132,8),(136,10)]+[(138+k*4,10.5 if k%2 else 8.5) for k in range(7)]+[(168,10)],leather(),z=0)
    for m in (1,-1):
        g=[(166,CY),(182,CY),(184,CY+m*16),(200,CY+m*30),(194,CY+m*44),(180,CY+m*34),(168,CY+m*22)]; facet(g,(178,CY+m*18),6,17,s,-6,1)
    dome(174,CY,10,13,8,mat("ruby","#d01020",0,.06,"#ffb0a0",.1,glow=1,coat=1,bump=0),n=8,k=3)
    bl=[(186,CY-25),(556,CY-25),(624,CY),(556,CY+25),(186,CY+25)]; v=[(*p,-4) for p in bl]+[(190,CY-14,12),(556,CY-14,12),(600,CY,10),(556,CY+14,12),(190,CY+14,12)]
    mesh(v,[[0,1,2,3,4],[0,1,6,5],[1,2,7,6],[2,3,8,7],[3,4,9,8],[0,5,9,4],[5,6,7,8,9]],s,1.2); inn=[(194,CY-13),(554,CY-13),(594,CY),(554,CY+13),(194,CY+13)]; prism(inn,10,12.6,pit(),0)
    if full: prism([(194+(x-194)*.997,CY+(y-CY)*.94) for x,y in inn],11,17,liquid("blood","#ff4a38","#c00814","#3a0006",.6,scale=6,h=14),3)
    tube([(x,y,13) for x,y in inn],1.5,k0,True); [tube([(x,CY-13,15),(x+9,CY,18),(x,CY+13,15)],1.6,k0) for x in (300,408,516)]
    under(204,560,CY+40,full,k0,"#f0d8c0")
    castle(full,[(24,281),(214,281),(246,290),(214,299),(24,299)],s); base_ring(k0,s); [spike(RX,RY,k*45-90,MAPR-1,MAPR+(25 if k%2==0 else 16),7,s,2,10) for k in range(8)]
def jester(full):
    g=gold(); pk=mat("pink","#e0307e",.15,.25,"#ffc0dc",.4,coat=.8); te=mat("teal","#22c8a2",.15,.25,"#d0fff2",.4,coat=.8); w=mat("bone","#efe8da",0,.3,"#ffffff",.25,coat=.6,scale=6); w2=mat("bone2","#b9b0a4",0,.3,"#ffffff",.3,coat=.6,scale=6); k=mat("black","#0e0a0e",0,.25,coat=.6)
    X=CX-2; nu,nv=24,22
    hw=lambda v:46*(1-max(0,(v-.45)/.55)**2.1)**.62*(1-.12*(1-v)**2)+1
    for m,mt in ((-1,w),(1,w2)):
        vs=[];fs=[]
        for j in range(nv+1):
            v=j/nv; y=CY-30+v*84
            for i in range(nu//2+1):
                u=i/(nu/2); z=30*math.sqrt(max(1-(u*.97)**2,0))*(1-.55*max(0,v-.6))+(9*max(0,1-u/.2)*max(0,1-abs(v-.47)/.2)); vs.append((X+m*hw(v)*u,y,z))
        for j in range(nv):
            for i in range(nu//2): a=j*(nu//2+1)+i; fs.append([a,a+1,a+nu//2+2,a+nu//2+1])
        mesh(vs,fs,mt,0,False)
    # eyes, grin
    for m,c in ((-1,"#ff3d94"),(1,"#3dffd0")):
        f=lambda x,y:(X+m*x,CY+y); prism([f(36,-14),f(8,-2),f(14,8),f(32,6)],14,34,k,1.5); dome(*f(21,1),5.4,4,33,light("je"+c,c,6),n=18); facet([f(18,10),f(25,10),f(21,32)],f(21,14),30,33,pk if m<0 else te,20)
        tube([(*f(38,-20),26),(*f(22,-20),34),(*f(6,-8),37)],2.6,k,taper=lambda t:.5+t,smooth=True)
    n=18; up=[(X+34*(2*t/n-1),CY+20+13*(1-(2*t/n-1)**2)-6) for t in range(n+1)]; lo=[(X+34*(1-2*t/n),CY+17+28*(1-(1-2*t/n)**2)-3) for t in range(n+1)]; prism(up+lo,12,33,k,1)
    for t in range(8): x=X-27+t*7.7; c=1-((x-X)/34)**2; yy=CY+16+13*c; mesh([(x-3.8,yy-2,31),(x+3.8,yy-2,31),(x,yy+11*c+3,31),(x-3.8,yy-2,37),(x+3.8,yy-2,37),(x,yy+11*c+3,35)],[[0,1,2],[3,4,5],[0,1,4,3],[1,2,5,4],[2,0,3,5]],w)
    for m,c in ((-1,pk),(1,te)): # the cap
        tube([(X+m*6,CY-34,8),(X+m*26,CY-66,10),(X+m*58,CY-74,8),(X+m*76,CY-44,4)],21,c,taper=lambda t:1.15-.95*t,smooth=True); lathe([(CY-50,1),(CY-48,5),(CY-41,9.5),(CY-34,10.5),(CY-29,8),(CY-27,2)],g,axis="y",x=X+m*77,z=4); box(X+m*77,CY-33,2.4,11,12,16,k,.5)
        tube([(X+m*2,CY-34,26),(X+m*26,CY-32,24),(X+m*46,CY-27,6)],5,g,smooth=True)
        for q in range(3): a=f2=(18+q*26); x,y=X+m*(12+q*15),CY+52-q*14; facet([(x-10,y-8),(x+m*12,y+20-q*2),(x+10,y-8)],(x,y),2,9,c if q%2==0 else w,-8)
    part("body") # the bar
    T=lambda x,y:(165+(x-165)*cos(-.045)-(y-CY)*sin(-.045),CY+6+(x-165)*sin(-.045)+(y-CY)*cos(-.045)); z=lambda i:(-6 if i%2 else 5); N=14; top=[(165+i*32,CY-17+z(i)) for i in range(N+1)]; bot=[(165+i*32,CY+17+z(i)) for i in range(N+1)]; out=[T(*p) for p in top+bot[::-1]]
    prism(out,-10,0,pit(),0)
    if full:
        for i in range(N): q=[(165+i*32,CY-17+z(i)),(197+i*32,CY-17+z(i+1)),(197+i*32,CY+17+z(i+1)),(165+i*32,CY+17+z(i))]; facet([T(*p) for p in q],T(181+i*32,CY+(z(i)+z(i+1))/2),7,13,mat("gp","#ff2e88",.1,.18,"#ffd0e4",.25,glow=.4,coat=1) if i%2==0 else mat("gt","#18d6aa",.1,.18,"#d8fff4",.25,glow=.4,coat=1),0)
    tube([(*p,6) for p in out],3.4,g,True); [dome(*T(165+i*32,CY+(17 if i%2==0 else -17)+z(i)),5,6,6,g,n=16) for i in range(N+1)]
    e=T(165+N*32,CY); lathe([(e[1]-13,2),(e[1]-10,9),(e[1],13),(e[1]+8,12),(e[1]+12,4)],g,axis="y",x=e[0]+12,z=4); box(e[0]+12,e[1]+5,3,13,14,18,k,.5)
    p0,p1=T(180,CY+40),T(590,CY+40); box((p0[0]+p1[0])/2,(p0[1]+p1[1])/2,414,11,-5,2,g,2,a=-2.6,r=4); box((p0[0]+p1[0])/2,(p0[1]+p1[1])/2,404,5,1,4,light("xj","#ffe9a0",1.3) if full else pit(),1,a=-2.6)
    for q in range(7 if full else 0): # one for each gun waiting
        x,y,a=212+q*42,32-(q*1.8)+(3 if q%2 else -2),(q-3)*4+(5 if q%2 else -4); c=(pk,te)[q%2]; lg=light("cg%d"%(q%2),("#ff5fa8","#4dffd4")[q%2],3.2); box(x,y,31,43,0,4,c,1.5,a=a,r=4); box(x,y,26,38,3,5.4,k,.5,a=a,r=3)
        R=lambda px,py:(x+px*cos(math.radians(a))-py*sin(math.radians(a)),y+px*sin(math.radians(a))+py*cos(math.radians(a))); tube([(*R(-9,2),6),(*R(0,15),6),(*R(9,2),6)],1.5,lg,smooth=True); tube([(*R(-9,-9),6),(*R(-3,-5),6)],1.7,lg); tube([(*R(9,-9),6),(*R(3,-5),6)],1.7,lg)
    castle(full,[(24,284),(54,279),(84,284),(114,279),(144,284),(174,279),(204,284),(240,279),(236,298),(24,300)],g); base_ring(pk,g); [sector(RX,RY,MAPR-6.5,MAPR+3.5,a*36,a*36+18,-4,7.5,te,1.5) for a in range(10)]; [dome(*pol(RX,RY,MAPR+(9),a*60-90),7,8,0,g,n=18) for a in range(6)]
def zealot(full):
    g=gold(); hot=mat("ray","#ffb02a",.8,.2,"#fff2b0",.35,glow=.55); cold=mat("rayoff","#54301c",.9,.45,"#a87850",.5)
    for k in range(16): a=-90+k*22.5; spike(CX,CY,a,42,76 if k%2==0 else 62,8.5,hot if full else cold,0,13)
    ring(CX,CY,39,46,-4,12,g,3)
    lava=liquid("lava","#ffb050","#e04410","#6a0f02",.75,scale=6,stretch=1,h=46); skin=mat("skin","#b0300c",.1,.5,"#ff9a4a",.6,glow=.22,scale=8,bump=.6,col2="#e8581a"); dk=mat("lid","#6e1a08",.1,.5,"#e0602a",.5,glow=.08,bump=.4)
    dome(CX,CY,40,24,-2,skin,n=56,k=18)
    for m in (-1,1):
        x=CX+m*16; dome(x,CY-4,13,7,15,dk,ry=9.5,n=28); dome(x,CY-2.6,10.8,7,17,mat("eyew","#efe6ea",0,.2,None,.1,glow=.3,coat=1,bump=0),ry=6.4,n=28); box(x,CY-2.5,4,11,21,25.6,mat("slit","#0a0202",0,.1,coat=1,bump=0),1)
        tube([(x-13.5,CY-2,20),(x-5,CY-12.5,25),(x+5,CY-12.5,25),(x+13.5,CY-2,20)],3.4,dk,smooth=True); pts=[(x-12,CY-7),(x+12,CY-7),(x+11,CY-3.6),(x-11,CY-3.6)]; prism(pts,20,27.5,dk,2)
    tube([(CX,CY-12,22),(CX,CY+4,28),(CX,CY+13,31)],4.6,skin,taper=lambda t:.7+.7*t,smooth=True); [dome(CX+m*6,CY+13,4.6,7,20,skin,n=14) for m in (-1,1)]
    prism([(CX-14,CY+23),(CX-4,CY+19.5),(CX,CY+21),(CX+4,CY+19.5),(CX+14,CY+23),(CX,CY+25)],14,23,dk,1.4); prism([(CX-13,CY+24),(CX,CY+26),(CX+13,CY+24),(CX,CY+31)],12,21,mat("lip","#c02a10",.1,.35,"#ff9a6a",.3,glow=.2),1.6)
    part("body"); f=lambda x,s:CY+s*(20+4*sin(x/23+(0 if s<0 else 2))+2*sin(x/9))*(1 if x<500 else max(0,1-((x-500)/136)**1.5))
    xs=list(range(168,637,6)); out=[(x,f(x,-1)) for x in xs]+[(x,f(x,1)) for x in reversed(xs)]
    prism(out,-10,0,pit(),0)
    if full: prism([(168+(x-168)*.995,CY+(y-CY)*.93) for x,y in out],-2,10,liquid("fire","#ffe070","#ff8a10","#b02000",.8,scale=7,stretch=2.6,h=22),4)
    tube([(x,y,7) for x,y in out],3.2,g,True)
    for x,s2,l in ((214,-1,24),(290,1,22),(366,-1,26),(440,1,22),(512,-1,24)): y=f(x,s2); facet([(x-9,y),(x+17,y+s2*l),(x+12,y)],(x+6,y+s2*5),4,13,g,-4)
    lathe([(160,14),(164,24),(172,26),(178,24)],g); dome(168,CY,8,6,24,mat("amber","#ff7a10",0,.06,"#ffe0a0",.1,glow=1.6,coat=1,bump=0),n=8,k=3)
    under(200,560,CY+42,full,g,"#fff0b8")
    w=lambda x,s:290+s*(9+1.6*sin(x/17+s))*(1 if x<200 else max(0,1-((x-200)/48)**1.6)); xs=list(range(24,249,4)); castle(full,[(x,w(x,-1)) for x in xs]+[(x,w(x,1)) for x in reversed(xs)],g); base_ring(g,mat("redm","#a82a10",.7,.35,"#ff9a6a",.4)); [spike(RX,RY,k*22.5-90,MAPR+1,MAPR+(27 if k%2==0 else 16),5.4,hot,0,9) for k in range(16)]
SETS=dict(Scout=scout,Sheriff=sheriff,Gunner=gunner,Warlock=warlock,BloodKnight=blood,Jester=jester,Zealot=zealot)
if __name__=="__main__": # blender -b --python sets.py -- OUT_FOLDER SAMPLES [CLASS...]
    a=sys.argv[sys.argv.index("--")+1:]; out=a[0].rstrip("/"); os.makedirs(out,exist_ok=True)
    for n in a[2:] or SETS:
        for full in (True,False):
            start(); SETS[n](full); w="full" if full else "empty"; f=lambda p:f"{out}/{n}_{p}_{w}.png"
            want={"body":f("body")}
            if full or n=="Zealot": want["badge"]=f("badge")
            if full and n=="Gunner": want["needle"]=f("needle")
            shoot(want,2.6,int(a[1]))
