"""Quillmere Comline IV. Run in background mode with -P this_file. Local dimensions in mm."""
import bpy,bmesh,numpy as np,json,sys
from pathlib import Path
from math import sin,cos,pi
from mathutils import Vector
root=Path(__file__).resolve().parent
key=root.name
bpy.ops.wm.read_factory_settings(use_empty=True)
groups={}
tiles=[]
def tile(w,h,m):
    tiles.append((w,h,m))
    return len(tiles)-1

# Every sweep has a dedicated rectangular strip and two convex end charts.
def sweep(group,rows,m,soft=True,mark=False,loop=False):
    vs,fs=groups.setdefault('Head_'+group,([],[]))
    a=np.array(rows,float)
    n,k,_=a.shape
    idx=np.arange(n*k).reshape(n,k)+len(vs)
    if loop:
        idx[-1]=idx[0]
        vs.extend(a[:-1].reshape(-1,3))
    else:vs.extend(a.reshape(-1,3))
    u=np.r_[0,np.cumsum(np.linalg.norm(np.roll(a,-1,1)-a,axis=2).mean(0))]
    v=np.r_[0,np.cumsum(np.linalg.norm(np.diff(a,axis=0),axis=2).mean(1))]
    t=tile(u[-1],v[-1],m)
    for i in range(n-1):
        for j in range(k):
            l=(j+1)%k
            fs.append(([idx[i,j],idx[i,l],idx[i+1,l],idx[i+1,j]],t,
                       [(u[j],v[i]),(u[j+1],v[i]),(u[j+1],v[i+1]),(u[j],v[i+1])],soft))
    if loop:return
    for i in [0,-1]:
        p=a[i]-a[i].mean(0)
        if mark and i==-1:
            uv=p[:,1:]*[s,1]*2
        else:
            uv=p@np.linalg.svd(p,full_matrices=False)[2][:2].T
        uv-=uv.min(0)
        fs.append((list(idx[i]),tile(*uv.max(0),'logo' if mark and i==-1 else m),uv,False))

def hose(g,path,r,m,N=8):
    p=np.array(path,float)
    rows=[]
    e=None
    for i,c in enumerate(p):
        d=p[min(i+1,len(p)-1)]-p[max(i-1,0)]
        d/=np.linalg.norm(d)
        if e is None:e=np.eye(3)[np.argmin(abs(d))]
        e=e-d*(e@d)
        e/=np.linalg.norm(e)
        f=np.cross(d,e)
        radius=r if np.isscalar(r) else r[i]
        rows.append([c+radius*(e*cos(t)+f*sin(t)) for t in np.arange(N)*2*pi/N])
    sweep(g,rows,m)

def rounded(w,h,r,N=3):
    return [(i*(w-r)+r*cos(t),j*(h-r)+r*sin(t)) for k,(i,j) in enumerate([(1,1),(-1,1),(-1,-1),(1,-1)])
            for t in np.linspace(k*pi/2,(k+1)*pi/2,N)]

arch=[(0,178,0),(55,176,.075)]+[(96+84*sin(t),92+81*cos(t),t) for t in np.linspace(0,pi/2,8)]+[(180,75,pi/2)]
curve=[(-x,z,-t) for x,z,t in arch[:0:-1]]+arch
sweep('Band',[[(x+b*sin(t),y,z+4+b*cos(t)) for y,b in rounded(19,7,5,4)] for x,z,t in curve],'wrap')
for sign in [-1,1]:
    hose('Band',[(x+2*sin(t),sign*18,z+4+2*cos(t)) for x,z,t in curve],2,'binding')
for s in [-1,1]:
    def link(path,r,m='rubber',N=8,g='Frame'):
        hose(g,[(s*x,y,z) for x,y,z in path],r,m,N)
    def stud(x,y,z,r,h,m):
        link([(x,y,z),(x+h-1,y,z),(x+h,y,z)],[r,r,r-1],m,12)
    # Three matching open layers follow the same rounded shoulders.
    track=[(-48,-124,pi,.64),(-48,-121,pi,.89),(-48,-114,pi,1),(-48,-12,pi,1)]
    track+=[(-19+29*cos(t),-12+37*sin(t),t,1) for t in np.linspace(pi,pi/2,6)[1:]]
    track+=[(-y,z,pi-t,f) for y,z,t,f in reversed(track)]
    def horseshoe(group,x,depth,width,r,m,N):
        rows=[]
        for y,z,t,f in track:
            rows.append([(s*(x+a*f),y-.08*(z+40)+b*f*cos(t),z+b*f*sin(t))
                         for a,b in rounded(depth,width,r,N)])
        sweep(group,rows,m)
    horseshoe('Seals',180,10.5,20,7,'seal',3)
    horseshoe('Cups',192,4,19,3,'umber',2)
    horseshoe('Cups',212,19,19,5,'coyote',3)

    # Recess the saddle into the arch, with the door overlapping its lip.
    def cover(x,y,z,w,h,d,m):
        sweep('Controls',[[(s*(x+i),y+a,z+b) for a,b in rounded(w-j,h-j,6-j,4)]
                           for i,j in [(0,2),(2,0),(d-2,0),(d,2)]],m,True,m=='door')
    cover(213,-5,24,43,17,23,'coyote')
    cover(235,-5,24,40,14,7,'door')
    for j in [-1,1]:
        link([(241,-5+j*32,24),(244,-5+j*32,24),(245,-5+j*32,24)],
             [5,5,4],'rubber',10,'Controls')
        link([(180,j*13,87),(186,j*19,78),(198,j*48,65),
              (203,j*57,59),(207,j*63,48),(211,j*69,12)],2.1,'steel')
        link([(209,j*66,32),(210,j*67,28),(215,j*70,-4),
              (217,j*69,-20),(218,j*65,-34)],[4,5,5,5,6])
        link([(209,j*66,33),(210,j*67,31),(211,j*68,21),(212,j*68,19)],[5,6,6,5])
        stud(202,j*64,-34,10,30,'rubber')
        stud(231,j*64,-34,7,4,'umber')
        stud(234,j*64,-34,5,2,'coyote')
    link([(180,0,85),(185,0,74)],8,'rubber',12)
    link([(185,-8,81),(190,-8,93),(191,-6,98),(191,0,100),
          (191,6,98),(190,8,93),(185,8,81)],2,'steel')
    link([(180,-14,82),(186,-15,66),(196,-10,57),(205,3,51),(211,4,40)],3)
    # The lead drapes beside the rear leg, leaving the ear clear.
    link([(238,31,15),(239,43,9),(241,52,-4),(242,58,-26),
          (242,61,-55),(241,60,-82),(238,54,-101),(238,46,-111)],1.9)
    link([(234,30,16),(235,38,12),(236,43,9)],[4,4,3])
    link([(238,51,-105),(238,45,-113),(238,41,-118),(238,38,-121)],
         [3,4,7,5],'rubber',10)
    link([(238,41,-118),(237,35,-118),(236,29,-118)],[6,6,4],'rubber',10)
    link([(236,32,-118),(236,30,-118),(235,27,-118),(235,25,-118),(234,22,-118)],
         [7,7,5,6,4],'foam',10)
    if s==1:
        stud(207,-40,-78,16,24,'umber')
        stud(229,-40,-78,14,9,'rubber')
        stud(237,-40,-78,10,3,'door')
        link([(230,-41,-83),(229,-49,-99),(224,-67,-111),(207,-109,-110)],[8,8,7,7],'rubber',10,'Boom')
        link([(209,-106,-111),(197,-129,-119),(180,-147,-121),(156,-167,-120),(129,-181,-120),(100,-189,-118),(60,-191,-115),(38,-191,-114)],4,'flex',12,'Boom')
        link([(67,-191,-115),(58,-191,-115),(52,-191,-115)],[5,8,8],'rubber',10,'Boom')
        for x,r in [(45,15),(21,17)]:
            a=np.linspace(-1.43,1.43,10)
            link([(x+r*sin(t),-191,-114) for t in a],[r*cos(t) for t in a],'foam',14,'Foam')

def pack(scale):
    rects={}
    x=y=line=0
    for i in sorted(range(len(tiles)),key=lambda i:-min(tiles[i][:2])):
        w,h,_=tiles[i]
        W,H=np.ceil(np.array([max(w,h),min(w,h)])*scale).astype(int)+6
        if W>1024:return
        if x+W>1024:x=0;y+=line;line=0
        if y+H>1024:return
        rects[i]=(x,y,W,H,w<h)
        line=max(line,H)
        x+=W
    return rects
for scale in np.arange(2,.1,-.01):
    boxes=pack(scale)
    if boxes:break
print('density',scale,flush=True)
rng=np.random.default_rng(42)
pixels=np.zeros((1024,1024,8))
pixels[:,:,3:]=[128,128,255,170,0]
colors=dict(wrap='222226',binding='232326',rubber='25252a',steel='29292c',seal='555457',umber='6a5030',coyote='8a6a3c',door='323135',logo='323135',brass='b29259',flex='29282a',foam='302b2d')
occupied=np.zeros((1024,1024),bool)
for i,(x,y,W,H,rot) in boxes.items():
    region=occupied[y:y+H,x:x+W]
    assert not region.any()
    region[:]=True
    w,h,m=tiles[i]
    grain=rng.normal(size=(H,W))
    amp=dict(foam=15,wrap=8,seal=12,steel=1).get(m,2)
    height=grain*amp
    rgb=np.array(list(bytes.fromhex(colors[m])))+height[:,:,None]*.64
    rough=dict(foam=235,wrap=164,steel=99,seal=224,brass=112).get(m,174)+height
    metal=215 if m in ('brass','steel') else 0
    if m=='logo':
        letters=np.array([[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],[0,0,0,0,0,0,0,0,255,255,255,255,255,191,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,116,255,255,116,0,116,255,255,116,0,116,255,255,116,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],[0,0,0,0,0,0,191,255,255,255,255,255,255,255,255,72,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,116,255,255,116,0,116,255,255,116,0,116,255,255,116,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],[0,0,0,0,0,191,255,255,255,255,255,255,255,255,255,255,72,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,116,255,255,116,0,116,255,255,116,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],[0,0,0,0,72,255,255,255,156,0,0,0,0,255,255,255,191,0,0,116,255,255,116,0,0,0,255,255,191,0,0,116,255,255,116,0,116,255,255,116,0,116,255,255,116,0,191,255,255,0,255,255,255,191,0,72,255,255,255,116,0,0,0,0,0,156,255,255,255,191,0,0,0,0,156,255,255,116,255,255,255,0,0,156,255,255,255,191,0,0,0,0,0,0,0],[0,0,0,0,156,255,255,156,0,0,0,0,0,0,224,255,255,0,0,116,255,255,116,0,0,0,255,255,191,0,0,116,255,255,116,0,116,255,255,116,0,116,255,255,116,0,191,255,255,255,255,255,255,255,224,255,255,255,255,255,116,0,0,0,224,255,255,255,255,255,255,0,0,0,156,255,255,255,255,255,191,0,224,255,255,255,255,255,255,0,0,0,0,0,0],[0,0,0,0,224,255,255,0,0,0,0,0,0,0,156,255,255,72,0,116,255,255,116,0,0,0,255,255,191,0,0,116,255,255,116,0,116,255,255,116,0,116,255,255,116,0,191,255,255,191,0,0,255,255,255,191,0,72,255,255,191,0,0,156,255,255,72,0,0,255,255,156,0,0,156,255,255,224,0,0,0,156,255,255,72,0,0,255,255,156,0,0,0,0,0],[0,0,0,0,224,255,224,0,0,0,0,0,0,0,116,255,255,116,0,116,255,255,116,0,0,0,255,255,191,0,0,116,255,255,116,0,116,255,255,116,0,116,255,255,116,0,191,255,255,72,0,0,224,255,255,72,0,0,224,255,224,0,0,224,255,191,0,0,0,156,255,224,0,0,156,255,255,156,0,0,0,224,255,191,0,0,0,156,255,224,0,0,0,0,0],[0,0,0,0,224,255,224,0,0,0,0,0,0,0,116,255,255,116,0,116,255,255,116,0,0,0,255,255,191,0,0,116,255,255,116,0,116,255,255,116,0,116,255,255,116,0,191,255,255,0,0,0,191,255,255,0,0,0,224,255,224,0,0,255,255,255,255,255,255,255,255,255,0,0,156,255,255,116,0,0,0,255,255,255,255,255,255,255,255,255,0,0,0,0,0],[0,0,0,0,224,255,255,0,0,0,116,224,0,0,191,255,255,72,0,116,255,255,116,0,0,0,255,255,191,0,0,116,255,255,116,0,116,255,255,116,0,116,255,255,116,0,191,255,255,0,0,0,191,255,224,0,0,0,224,255,224,0,0,255,255,255,255,255,255,255,255,255,72,0,156,255,255,72,0,0,0,255,255,255,255,255,255,255,255,255,72,0,0,0,0],[0,0,0,0,156,255,255,156,0,0,191,255,255,224,255,255,255,0,0,116,255,255,116,0,0,72,255,255,191,0,0,116,255,255,116,0,116,255,255,116,0,116,255,255,116,0,191,255,255,0,0,0,191,255,224,0,0,0,224,255,224,0,0,255,255,191,0,0,0,0,0,0,0,0,156,255,255,72,0,0,0,255,255,191,0,0,0,0,0,0,0,0,0,0,0],[0,0,0,0,72,255,255,255,156,0,0,191,255,255,255,255,191,0,0,116,255,255,116,0,0,72,255,255,191,0,0,116,255,255,116,0,116,255,255,116,0,116,255,255,116,0,191,255,255,0,0,0,191,255,224,0,0,0,224,255,224,0,0,224,255,224,0,0,0,0,0,0,0,0,156,255,255,72,0,0,0,224,255,224,0,0,0,0,0,0,0,0,0,0,0],[0,0,0,0,0,191,255,255,255,255,255,255,255,255,255,255,0,0,0,72,255,255,191,0,0,224,255,255,191,0,0,116,255,255,116,0,116,255,255,116,0,116,255,255,116,0,191,255,255,0,0,0,191,255,224,0,0,0,224,255,224,0,0,156,255,255,156,0,0,255,255,224,0,0,156,255,255,72,0,0,0,156,255,255,156,0,0,255,255,224,0,0,0,0,0],[0,0,0,0,0,0,191,255,255,255,255,255,255,255,255,255,191,0,0,0,224,255,255,255,255,255,255,255,191,0,0,116,255,255,116,0,116,255,255,116,0,116,255,255,116,0,191,255,255,0,0,0,191,255,224,0,0,0,224,255,224,0,0,0,224,255,255,255,255,255,255,72,0,0,156,255,255,72,0,0,0,0,224,255,255,255,255,255,255,72,0,0,0,0,0],[0,0,0,0,0,0,0,0,255,255,255,255,255,156,255,255,255,156,0,0,0,255,255,255,255,0,255,255,191,0,0,116,255,255,116,0,116,255,255,116,0,116,255,255,116,0,191,255,255,0,0,0,191,255,224,0,0,0,224,255,224,0,0,0,0,191,255,255,255,255,0,0,0,0,156,255,255,72,0,0,0,0,0,191,255,255,255,255,0,0,0,0,0,0,0],[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,156,255,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]])
        j,k=np.indices((H,W))
        a=((k-3)/scale/w-.5)*1.65+.5
        b=.5-((j-3)/scale/h-.5)*2.65
        mask=letters[(b*letters.shape[0]).astype(int).clip(0,letters.shape[0]-1),(a*letters.shape[1]).astype(int).clip(0,letters.shape[1]-1)]/255
        height-=mask*54
        rgb-=mask[:,:,None]*16
    dy,dx=np.gradient(height)
    n=np.stack([-dx,-dy,np.full_like(dx,98)],2)
    n=128+127*n/np.linalg.norm(n,axis=2,keepdims=True)
    pixels[y:y+H,x:x+W]=np.dstack([rgb,n,rough,rough*0+metal])
maps={}
(root/'textures_pbr').mkdir(exist_ok=True)
mat=bpy.data.materials.new('Quillmere')
mat.use_nodes=True
nodes=mat.node_tree.nodes
wire=mat.node_tree.links.new
shader=nodes.get('Principled BSDF')
for name,sl,port in [('BaseColor',slice(3),'Base Color'),('Normal',slice(3,6),'Normal'),('Roughness',6,'Roughness'),('Metalness',7,'Metallic')]:
    maps[name]=f'textures_pbr/{key}_{name}.png'
    im=bpy.data.images.new(name,1024,1024,alpha=False)
    if name!='BaseColor':im.colorspace_settings.name='Non-Color'
    data=pixels[:,:,sl]
    if data.ndim==2:data=np.repeat(data[:,:,None],3,2)
    im.pixels.foreach_set(np.dstack([data.clip(0,255)/255,np.ones((1024,1024))]).astype('f').ravel())
    im.filepath_raw=str(root/maps[name])
    im.file_format='PNG'
    im.save()
    node=nodes.new('ShaderNodeTexImage')
    node.image=im
    out=node.outputs[0]
    if name=='Normal':
        normal=nodes.new('ShaderNodeNormalMap')
        wire(out,normal.inputs[1])
        out=normal.outputs[0]
    wire(out,shader.inputs[port])
obs=[]
rig=dict(item=key,units='m',studM=.28,axes='+X character right, +Y up, +Z back (front -Z)',bodyCentres={'Head':[0,.392,0]},meshes={})
allpts=[]
gaps=[]
for name,(vs,fs) in groups.items():
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(np.array(vs)*.001+[0,0,.392],[],[f[0] for f in fs])
    layer=mesh.uv_layers.new()
    for poly,(_,i,uv,soft) in zip(mesh.polygons,fs):
        x,y,W,H,rot=boxes[i]
        poly.use_smooth=soft
        for j,p in zip(poly.loop_indices,uv):
            layer.data[j].uv=((np.array(p[::-1] if rot else p)*scale+[x+3,y+3])/1024)
    bm=bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    ob=bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(ob)
    obs.append(ob)
    mesh.materials.append(mat)
    assert len(mesh.uv_layers)==1 and ob.matrix_basis.is_identity
    pts=np.array(vs)[:,[0,2,1]]*[1,1,-1]
    allpts.extend(pts)
    rig['meshes'][name]=dict(part='Head',min=(pts.min(0)/1000).tolist(),max=(pts.max(0)/1000).tolist(),tris=len(mesh.polygons))
    t=pts[[list(f.vertices) for f in mesh.polygons]]
    p=t.mean(1)
    v=p-p.clip(-96,96)
    d=v/np.linalg.norm(v,axis=1)[:,None]
    gap=(t*d[:,None]).sum(2).min(1)-96*abs(d).sum(1)-72
    gap=np.maximum(gap,np.maximum(t.min(1),-t.max(1)).max(1)-168)
    face=np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0])
    face/=np.linalg.norm(face,axis=1)[:,None]
    gap=np.maximum(gap,abs((face*p).sum(1))-96*abs(face).sum(1)-72)
    # Supporting normals perpendicular to projected crown edges.
    for e in (np.roll(t,-1,axis=1)-t).transpose(1,0,2):
        normal=np.column_stack([-e[:,1],e[:,0],np.zeros(len(t))])
        normal/=np.maximum(1e-10,np.linalg.norm(normal,axis=1)[:,None])
        proj=(normal[:,None]*t).sum(2)
        gap=np.maximum(gap,np.maximum(proj.min(1),-proj.max(1))-96*abs(normal).sum(1)-72)
    gaps.append(gap.min())
    print(name,len(t),gap.min(),t[gap.argmin()],flush=True)
# Check contact across separate solids, including the leads and ear tips.
from mathutils.bvhtree import BVHTree
parts=[]
for ob in obs:
    bm=bmesh.new()
    bm.from_mesh(ob.data)
    for vertex in bm.verts:
        if vertex.tag:continue
        stack=[vertex]
        faces=set()
        while stack:
            v=stack.pop()
            if v.tag:continue
            v.tag=True
            faces.update(v.link_faces)
            stack.extend(edge.other_vert(v) for edge in v.link_edges)
        parts.append(BVHTree.FromPolygons([v.co for v in bm.verts],
                     [[v.index for v in face.verts] for face in faces],all_triangles=True))
    bm.free()
seen={0}
pending=[0]
while pending:
    i=pending.pop()
    for j in range(len(parts)):
        if j not in seen and parts[i].overlap(parts[j]):
            seen.add(j)
            pending.append(j)
print('connected',len(seen),len(parts),set(range(len(parts)))-seen,flush=True)
assert len(seen)==len(parts)
total=sum(v['tris'] for v in rig['meshes'].values())
print('TOTAL',total,flush=True)
assert total<10000 and min(gaps)>0
assert np.allclose(np.ptp(allpts,0),[490,319.365,282.776],atol=.001)
for f,data in [('rig',rig),('pbr',{o.name:maps for o in obs})]:
    (root/(f+'.json')).write_text(json.dumps(data,indent=2))
bpy.ops.export_scene.fbx(filepath=str(root/(key+'.fbx')),object_types={'MESH'},apply_unit_scale=False,global_scale=.01/.28,bake_space_transform=True,axis_forward='-Z',axis_up='Y',use_triangles=True,bake_anim=False,path_mode='RELATIVE')
w,h,d=np.ptp(allpts,0)
torso=168+np.min(allpts,0)[1]
(root/'CHECKS.md').write_text(f"""# Quillmere Comline IV

| Neutral fit | mm | studs |
|---|---:|---:|
"""+''.join(f'| {label} | {val:.3f} | {val/280:.4f} |\n' for label,val in [('Width',w),('Height',h),('Depth',d),('Crown rise',np.max(allpts,0)[1]-168),('Minimum head gap',min(gaps)),('Torso plane clearance',torso)])+"""
Supporting planes tested against every triangle on the 336 mm rounded head with 72 mm radius. Zero intersections. The minimum is the smallest verified supporting-plane gap. Torso top at -168 mm.

| Mesh | Triangles |
|---|---:|
"""+''.join(f"| {k} | {v['tris']} |\n" for k,v in rig['meshes'].items())+f"""| Total | {total} |

All {len(parts)} solids connect through surface intersections. One UV set per mesh, identity object transforms. Zero UV overlaps across the atlas. Each sweep uses a monotonic grid with closed seams or separate convex caps in disjoint padded rectangles checked during packing. Four shared 1024 x 1024 maps.
""")

(root/'README.md').write_text("""# Quillmere Comline IV

A bare-head R15 headset with open coyote horseshoe frames (#8a6a3c) and matching grey felt liners. Thin wire bails connect the padded black band to capped side pivots. Each upper bridge carries a charcoal two-button housing with the Quillmere wordmark. A short lead suspends an in-ear plug beside each rear leg. The flexible left boom carries a paired foam windscreen.

Attach all seven meshes together at the Head origin using rig.json. The FBX stores the neutral figure in studs, with the head centre 1.4 studs above the torso origin. The rig uses metres relative to Head. All meshes share the four 1024 x 1024 maps listed in pbr.json.

Run in background mode with `-P build_headset_quillmere_c4.py` to rebuild the FBX, maps, metadata, documentation and five studio views. The mannequin appears only in the worn renders. Use previews/preview_left.png to inspect the microphone side.
""")

def mannequin():
    def block(pos,dims,r,color):
        bpy.ops.mesh.primitive_cube_add(size=1,location=pos)
        o=bpy.context.object
        o.dimensions=dims
        bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
        m=o.modifiers.new('Round','BEVEL')
        m.width=r
        m.segments=16
        o.modifiers.new('Normals','WEIGHTED_NORMAL')
        mat=bpy.data.materials.new('Stand-in')
        mat.use_nodes=True
        mat.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*color,1)
        o.data.materials.append(mat)
    block((0,0,.392),(.336,)*3,.072,(.86,.57,.41))
    block((0,0,0),(.56,.28,.448),.026,(.075,.095,.068))
    ink=bpy.data.materials.new('Face')
    ink.use_nodes=True
    ink.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(.065,.038,.033,1)
    def mark(x,z,w,h,ang=0):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24,ring_count=12,location=(x,-.1682,.392+z))
        ob=bpy.context.object
        ob.scale=(w,.001,h)
        ob.rotation_euler.y=ang
        ob.data.materials.append(ink)
    for s in (-1,1):
        mark(s*.061,-.001,.012,.014)
        block((s*.061,-.1686,.414),(.059,.002,.006),.0009,(.036,.019,.016))
    mark(0,-.081,.037,.0035)
def previews(root,obs,center,scale,detail,size=800):
    sc=bpy.context.scene
    sc.view_settings.exposure=-1.22
    sc.render.engine='CYCLES'
    sc.cycles.samples=10
    sc.cycles.use_denoising=True
    sc.cycles.max_bounces=3
    sc.render.resolution_x=sc.render.resolution_y=size
    sc.render.resolution_percentage=100
    sc.world=bpy.data.worlds.new('Studio')
    sc.world.color=(.24,.26,.29)
    def aim(o,target):o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
    for pos,power,r in [((-.65,-.85,1.55),48,.95),((1,-.4,.85),22,.72),((.15,1,1.28),58,.65),((0,-.8,.31),11,.55)]:
        bpy.ops.object.light_add(type='AREA',location=pos)
        l=bpy.context.object
        l.data.energy=power
        l.data.shape='DISK'
        l.data.size=r
        aim(l,center)
    bpy.ops.object.camera_add()
    cam=sc.camera=bpy.context.object
    cam.data.type='ORTHO'
    (root/'previews').mkdir(exist_ok=True)
    for view,vec in [('closeup',detail[2]),('left',(1,0,0)),('34',(.47,-1,.145)),('front',(0,-1,0)),('back',(0,1,0))]:
        if view=='left':mannequin()
        target,cam.data.ortho_scale=detail[:2] if view=='closeup' else (center,scale)
        cam.data.type='PERSP' if view=='34' else 'ORTHO'
        cam.data.lens=300
        cam.location=Vector(target)+Vector(vec).normalized()*(4.25 if view=='34' else 2)
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)

if "--no-previews" not in sys.argv:previews(root,obs,(0,0,.396),.517,((.208,-.008,.36),.275,(1,-.34,.18)))
