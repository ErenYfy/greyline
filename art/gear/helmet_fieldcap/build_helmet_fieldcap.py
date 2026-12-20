import sys
from pathlib import Path
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
import gearkit as g
import gearkit_helmet as h
import gearkit_armor as kit
import numpy as np
from math import sin,cos,pi

kit.start(__file__)
kit.part('Head_Shell')

def ring(c,r,z):
    row=[]
    for j in range(4):
        for i in range(8):
            a=i*pi/14
            x,y=c+r*sin(a),-c-r*cos(a)
            u,v=[(x,y),(-y,x),(-x,-y),(y,-x)][j]
            row.append((u,v,z+min(0,v*.06) * (z<150)))
    return row

h.loft([ring(*p) for p in [(120,79,194),(120,79,106),(120,80,100),(120,87,102),
        (120,89,112),(120,86,190),(120,83,205),(120,76,211),(120,66,213)]],0,smooth=False)
h.loft([ring(*p) for p in [(120,87,106),(120,91,108),(120,91,129),(120,87,132)]],1,True)

for sign in (-1,1):
    rows=[]
    for x,z,w,a in [(204,104,116,0),(213,115,131,0),(216,142,130,0),(216,181,119,0),
                     (213,204,107,.29),(201,216,99,1.25),(178,220,89,1.57),
                     (135,220,65,1.57),(102,219,36,1.57),(96,219,29,1.57)]:
        rows.append([(sign*(x+t*cos(a)),j*(w-off),z+t*sin(a)) for t,j,off in
                     [(-7,-1,6),(-4,-1,0),(4,-1,0),(7,-1,6),(7,1,6),(4,1,0),(-4,1,0),(-7,1,6)]])
    h.loft(rows,2,smooth=False)
    h.box((sign*67,0,226),(144,48,9),1,3)
    h.box((sign*114,0,231),(19,51,5),3,2)
h.disc((0,0,234),(0,0,1),20,9,4,16)
h.disc((0,0,239),(0,0,1),14,2,3,14)
for i in (-1,1):
    for j in (-1,1):h.disc((i*5,j*5,240),(0,0,1),2.6,2,4,6)
h.box((0,209,161),(148,6,36),5,2)
kit.part('Head_Brim')
rows=[]
for i in range(-10,11):
    t=i/10
    x=t*164
    y=-309+65*t*t+30*t**10
    z=115-22*t*t
    rows.append([(x,b,c) for b,c in [(-193,z+24),(y+5,z+7),(y,z+3),(y,z-4),(y+6,z-8),(-193,z+8)]])
h.loft(rows,6)

def cotton(x,y,z,d,idx,pal):
    rng=np.random.default_rng(411)
    z=z-392
    noise=rng.normal(size=len(x))
    def waves(a,b):
        return np.sin(a+np.sin(b*1.6))+.6*np.cos(1.7*b+a)+.32*np.sin(3*b-1.6*a)+.17*np.sin(6*b+3*a)
    u=x+.57*y+41*idx+9*np.sin(z/14+x/29)
    v=z-.86*y+.12*x+6*np.sin(x/17-y/26)
    fleck=waves(u/10,v/8)*.12
    field=waves(u/47,v/26)+fleck
    brown=waves(v/33,-u/52)+fleck
    rgb=np.array([[70.,78,56],[114,119,77],[86,65,44],[31,34,26]])[np.select([field<-.97,brown>.74,field>.23],[3,2,1],0)]
    rgb[idx==1]=[54,59,39]
    rgb[idx==3]=[79,79,56]
    rgb[idx==4]=[27,26,21]
    rgb[idx==5]=[38,40,29]
    # Woven reverse label, viewed from +Y.
    letters={'H':[17,17,17,31,17,17,17],'O':[14,17,17,17,17,17,14],'L':[16]*6+[31],
             'W':[17,17,17,21,21,21,10],'M':[17,27,21,21,17,17,17],'E':[31,16,16,30,16,16,31],'R':[30,17,17,30,20,18,17]}
    col=np.floor((73-x)/2.44).astype(int)
    row=np.floor((172-z)/3.2).astype(int)
    glyph=np.array([letters[c] for c in 'HOLLOWMERE'])
    mark=(idx==5)&(col>=0)&(col<60)&(row>=0)&(row<7)&(col%6<5)
    pixels=(glyph[np.clip(col//6,0,9),row%7]>>(4-col%6).clip(0))&1
    rgb[mark&(pixels==1)]=[205,191,148]
    # Diamond quilting, welt, and four concentric peak stitch lines.
    a,b=x+y,x-y
    seam=lambda t:abs((t+27)%54-27)
    q=np.where((idx==0)&(z>208),np.minimum(seam(a),seam(b)),100.)
    peak=y+309-65*(x/164)**2-30*(x/164)**10
    q=np.where((idx==6)&(peak<42),abs(peak%9-5),q)
    q=np.where((idx==2)&(abs(x)>209),np.minimum(seam(z+y),seam(z-y)),q)
    q=np.minimum(q,np.where((idx==1)&(z<150),np.minimum(abs(z-124),abs(z-112)),100))
    seam_depth=np.exp(-q/2)
    stitch=(q<1.4)&((x+y*.6+z*.7)%6<4)
    cloth=idx!=4
    weave=np.sin(x*2+y*1.3)*np.sin(z*2-y*1.6)
    rgb+=(cloth*(2*noise+4*weave+32*stitch-14*seam_depth))[:,None]
    nx=cloth*(6*noise+13*np.sin(q)*seam_depth)
    ny=cloth*(8*weave+6*rng.normal(size=len(x))-14*stitch)
    return np.c_[rgb,128+nx,128+ny,128+np.sqrt(127**2-nx**2-ny**2),
                 np.where(cloth,214+noise*4,111),215*(idx==4)]

def rounded(t,level=0):
    gap=np.maximum(t.min(1),-t.max(1))-.168
    radial=np.linalg.norm(np.maximum(gap[:,[0,2]]+.042,0),axis=1)-.042
    dist=np.hypot(np.maximum(radial,0),np.maximum(gap[:,1],0))
    bad=dist<.0224
    if level==6 or not bad.any(): return dist.min()
    a,b,c=t[bad].transpose(1,0,2)
    u,v,w=(a+b)/2,(b+c)/2,(c+a)/2
    subs=np.array([[a,u,w],[b,v,u],[c,w,v],[u,v,w]])
    return min(dist[~bad].min(initial=1),rounded(subs.transpose(0,2,1,3).reshape(-1,3,3),level+1))

kit.output('Hollowmere Fieldcap',1,(1000,2000),None,cotton,rounded)

root=Path(__file__).parent
readme=root/'README.md'
description='Woodland print on woven cotton with diamond quilting, stitched peak and woven rear label.'
header,body=readme.read_text().split('Rebuild from repository root',1)
readme.write_text(header.rstrip()+' '+description+'\n\nRebuild from repository root'+body)
checks=root/'CHECKS.md'
checks.write_text(checks.read_text().rstrip()+'\n')
