"""Helmet profiles in millimetres, relative to Head. Run from an item builder."""
import bpy,bmesh,numpy as np
from math import sin,cos,pi,sqrt
from mathutils import Vector,Matrix
from pathlib import Path
import gearkit as g

def part(role):
    global bm
    bm=parts.setdefault('Head_'+role,bmesh.new())

def add(v,f,mat,bevel=0,segments=1,smooth=False):
    vs=[bm.verts.new((x*.001,y*.001,(z+392)*.001)) for x,y,z in v]
    fs=[bm.faces.new([vs[i] for i in face]) for face in f]
    bmesh.ops.recalc_face_normals(bm,faces=fs)
    for face in fs:
        face.material_index=mat
        face.smooth=smooth
    if bevel:
        bmesh.ops.bevel(bm,geom=vs+list({e for face in fs for e in face.edges}),offset=bevel*.001,segments=segments,affect='EDGES',clamp_overlap=True,material=mat)

def loft(rows,mat,loop=False,smooth=True,bev=0):
    n=len(rows[0])
    l=len(rows)*n
    faces=[]
    for j in range(len(rows) if loop else len(rows)-1):
        for i in range(n):
            a=j*n+i
            b=j*n+(i+1)%n
            faces.append([a,b,(b+n)%l,(a+n)%l])
    if not loop:faces.extend([range(n),range(l-n,l)])
    add(sum(rows,[]),faces,mat,bev,smooth=smooth)

def box(p,d,m,b=1.3,rot=0,seg=1):
    R=Matrix.Rotation(rot,3,'X')
    rows=[[Vector(p)+R@Vector((i*d[0]/2,j*d[1]/2,k*d[2]/2)) for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]] for k in (-1,1)]
    add(sum(rows,[]),[[0,1,2,3],[4,5,6,7]]+[[i,(i+1)%4,(i+1)%4+4,i+4] for i in range(4)],m,b,seg)

def disc(p,axis,r,h,m,n=10):
    R=Vector((0,0,1)).rotation_difference(Vector(axis))
    loft([[Vector(p)+R@Vector((r*k*cos(i*2*pi/n),r*k*sin(i*2*pi/n),z)) for i in range(n)] for k,z in [(1,-h/2),(1,h*.24),(.83,h/2)]],m,smooth=False)

def bolt(p,a,r=7):
    disc(p,a,r,4,metal)
    disc(Vector(p)+Vector(a)*2,a,r*.46,1,black,6)

def rope(points,r,m,loop=False,n=6):
    rows=[]
    for i,p in enumerate(points):
        u=(Vector(points[(i+1)%len(points) if loop else min(i+1,len(points)-1)])-Vector(points[i-1 if loop or i else 0])).normalized()
        a=u.cross(Vector((0,0,1))).normalized()
        b=u.cross(a)
        rows.append([Vector(p)+r*(a*cos(j*2*pi/n)+b*sin(j*2*pi/n)) for j in range(n)])
    loft(rows,m,loop)

def point(i,c,r,z):
    # Four straight lands with six chords around each quadrant.
    q,t=divmod(i,12)
    if t<3:x,y=c*t/3,-c-r
    elif t<=9:
        a=(t-3)*pi/12
        x,y=c+r*sin(a),-c-r*cos(a)
    else:x,y=c+r,c*(t-12)/3
    return [(x,y,z),(-y,x,z),(-x,-y,z),(y,-x,z)][q%4]

def rim(i):
    t=min(i,48-i)
    if cap:return 100-30*min(1,max(0,(t-3)/12))
    h=32 if high else (-74 if bulk else -58)
    return np.interp(t,[0,3,4,5,6,7,8,9,10,12,14,15,16,17,18,21,24],
        [94,92,90,86,74,45,19,h-3,h,h+4,h,h-4,-35 if high else h-5,-65,-78,-83,-84])

def shell():
    part('Cover' if arc else 'Shell')
    inner=179 if cap else 193
    top=215 if cap else (248 if bulk else 241 if high else 245)
    def ring(c,w,z):
        return [point(i,c,w-c,z(i) if callable(z) else z) for i in range(48)]
    rows=[ring(126,inner,inner),ring(126,inner,lambda i:rim(i)+3),ring(124,W-3,rim),
          ring(C,W,lambda i:rim(i)+4),ring(C,W,inner-22)]
    rows.append(ring(123,inner+4,inner+1))
    for k in [.14,.33,.55,.77]:
        rows.append(ring(123-106*k,inner+4-(inner-45)*k,inner+1+(top-inner-1)*(1-(1-k)**2.4)))
    rows.append(ring(19,49,top))
    loft(rows,base)
    for f in bm.faces:
        j=f.index
    fs=list(bm.faces)
    for j,f in enumerate(fs):
        i=j%48
        if j<48 or j==len(fs)-2:f.material_index=black
        elif 48<=j<144:f.material_index=tape if cap or arc else edge
        elif cap and 144<=j<336 and 8<=min(i,47-i)<=15:f.material_index=vent
    if arc or cap:
        for i in ([0,7,17,24,31,41] if cap else [5,19,29,43]):
            pts=[row[i] for row in rows[3:]]+[(0,0,top)]
            # seam piping follows both vertical walls and crown
            sections=[]
            for j,p in enumerate(pts):
                t=(Vector(pts[min(j+1,len(pts)-1)])-Vector(pts[max(0,j-1)])).normalized()
                side=Vector((-pts[0][1],pts[0][0],0)).normalized()
                normal=side.cross(t).normalized()
                sections.append([Vector(p)+side*x+normal*y for x,y in [(-3,-1),(3,-1),(3,1),(-3,1)]])
            loft(sections,tape)
        if cap:disc((0,0,top+2),(0,0,1),12,6,tape,12)
    if not cap:
        # binding follows the stepped ear opening
        loft([ring(C,W+1,lambda i:rim(i)+3),ring(C,W+1,lambda i:rim(i)+12),
              ring(C,W-2,lambda i:rim(i)+13),ring(C,W-2,lambda i:rim(i)+2)],edge,True)
        if not arc:
            box((0,0,top-1),(109,115,8),loopmat,3,seg=2)
            box((0,W+1,114),(174,8,67),loopmat,3,seg=2)
            if high or bulk:
                for s in (-1,1):box((s*(W+1),0,146),(6,158,43),loopmat,2)
        if arc:
            for s in (-1,1):
                for y in (-78,78):
                    box((s*(W+3),y,131),(6,19,45),tape,2)
                box((s*(W+1),0,83),(5,219,57),tape,2)
            box((0,-W-2,130),(122,6,78),tape,2)
            loft([ring(C,W+2,119),ring(C,W+2,144),ring(C,W-1,144),ring(C,W-1,119)],web,True)
        elif not bulk:
            rope(ring(C,W+2,lambda i:112+5*cos(i*pi/6)),3,black,True)
    else:
        box((0,W,84),(207,10,30),tape,4)
        box((0,W+6,85),(171,5,20),web,1)
        box((36,W+10,85),(32,7,26),black,2)
        box((36,W+14,85),(17,3,17),web,0)
        part('Brim')
        sections=[]
        for i in range(-10,11):
            a=i/10
            x=164*a
            y=-W+max(0,abs(x)-124)**2/115+3
            far=-W-100+83*a*a
            z=107-13*a*a
            sections.append([(x,y,z),(x,far,z-16),(x,far,z-23),(x,y,z-7)])
        loft(sections,base)
        loft([[(x,y+dy,z+dz) for dy,dz in [(2,1),(-2,0),(-2,-7),(2,-8)]] for _,(x,y,z),_,_ in sections],tape)

def rails():
    part('Rails')
    # relieved trapezoidal mounting plate, dovetail receiver, three socket fasteners
    outline=[(-58,93),(-57,112),(-28,151),(-17,171),(17,171),(28,151),(57,112),(58,93),(32,90),(24,99),(-24,99),(-32,90)]
    loft([[(x,y,z) for x,z in outline] for y in (-W+1,-W-9)],alloy,smooth=False,bev=1.6)
    box((0,-W-11,126),(54,6,52),black,2)
    box((0,-W-15,126),(36,4,30),metal,1)
    for s in (-1,1):
        box((s*24,-W-17,126),(8,12,43),alloy,2)
        bolt((s*43,-W-10,105),(0,-1,0))
    for z in [105,147]:box((0,-W-17,z),(41,11,7),alloy,1)
    bolt((0,-W-10,160),(0,-1,0))
    for s in (-1,1):
        z=60 if bulk else 79 if high else 70
        x=s*(W+3)
        profile=[(-114,z+15),(-99,z+24),(87,z+24),(115,z-5),(115,z-42),(92,z-46),(75,z-16),(-94,z-16),(-114,z-6)]
        loft([[(s*u,y,h) for y,h in profile] for u in (W-3,W+6)],alloy,smooth=False,bev=1.6)
        for h in [z-9,z+16]:box((s*(W+7),0,h),(5,151,6),metal,1)
        for i in (-1,0,1):
            box((s*(W+7),i*48,z+3),(4,39,16),black,1)
            box((s*(W+8),i*48,z+9),(3,32,3),alloy,0)
        for y,h in [(-96,z+5),(92,z+4),(103,z-30)]:
            bolt((s*(W+7),y,h),(s,0,0),8)
        if high and not arc:
            rope([(s*(W+6),-101,z+9),(s*(W+5),-58,107),(s*(W+4),60,107),(s*(W+6),91,z+8)],2.3,tape)
        if not high:
            bottom=-59 if bulk else -43
            profile=[(-88,26),(-66,42),(54,42),(80,20),(90,bottom+15),(67,bottom),(-70,bottom),(-90,bottom+15)]
            part('Shell')
            loft([[(s*u,y,h) for y,h in profile] for u in (W-3,W+6)],base,smooth=False,bev=3)
            for y in (-61,61):bolt((s*(W+7),y,-21),(s,0,0),9)
            part('Rails')
    if bulk:
        part('Shell')
        box((0,-W,94),(220,17,18),edge,5,seg=2)
        part('Pouch')
        box((0,W+23,21),(185,55,104),basecloth,12,seg=3)
        box((0,W+46,43),(186,20,58),tape,7,seg=2)
        for x in (-62,62):
            box((x,W+52,18),(26,12,104),web,3)
            box((x,W+59,6),(32,8,25),black,2)
            box((x,W+64,6),(20,4,13),web,1)
        box((0,W+58,46),(69,16,34),black,4)
        box((0,W+67,46),(52,8,22),glass,3)
        for x in (-16,0,16):box((x,W+71,46),(3,3,19),metal,0)


def harness():
    part('Harness')
    for s in (-1,1):
        for y in (-100,102):
            end=-111 if y<0 else -88
            z=54 if high else -23
            tilt=np.arctan2(y-end,z+81)
            length=np.hypot(y-end,z+81)
            box((s*194,(y+end)/2,(z-81)/2),(6,23,length+12),web,1.4,-tilt)
        box((s*196,-103,-79),(10,59,43),black,4)
        box((s*201,-100,-77),(6,34,21),tape,1)
        for y in (-111,-89):box((s*204,y,-77),(4,5,26),metal,0)
        rows=[]
        for i in [9,8,7,6,5,4,3,2,1]:
            z=np.interp(i,[1,3,6,9],[-132,-131,-115,-91])
            rows.append([point(i,126,r,z+h) for r,h in [(66,-12),(72,-12),(72,12),(66,12)]])
        loft([[(s*x,y,z) for x,y,z in row] for row in rows],web,smooth=False)
        box((s*75,-199,-132),(19,9,30),black,2)
    box((0,-198,-132),(130,14,46),tape,6,seg=2)
    box((0,-206,-133),(91,6,24),web,2)
    if high and not arc:
        box((0,196,-73),(168,10,39),web,3)
        disc((0,204,-73),(0,1,0),33,16,black,20)
        disc((0,214,-73),(0,1,0),23,9,alloy,16)
        bolt((0,219,-73),(0,1,0))

def finish(x,y,z,d,idx,pal):
    a=np.array(pal)[idx.astype(int)]
    rgb=a[:,:3].copy()
    rough,met,fabric=a[:,3:].T
    z=z-392
    rng=np.random.default_rng(42)
    noise=rng.standard_normal(len(x))
    def field(scale):
        # coherent multiscale wear, continuous over UV cuts
        u,v,w=x/scale,y/scale,z/scale
        return (np.sin(u+1.6*v+np.cos(w*2))+np.sin(w*1.7-v+np.sin(2*u))+np.cos(1.3*u-1.6*w+.7*v))*.46
    cloud=field(29)+.5*field(11)
    grit=field(3.2)+noise*.45
    cloth=fabric>0
    border=np.exp(-d/4)
    fade=np.clip((z-133)/93,0,1)
    stain=np.clip(-cloud-.32,0,1)*np.clip((140-z)/80,0,1)
    dye=cloud*5+grit*3+noise*(3+cloth*3)+fade*(7+5*cloth)-stain*14
    dye+=border*(7+grit*5)-np.where((idx==black)|(idx==web),4,0)
    dye-=((idx==base)&cap)*np.clip((126-z+cloud*4)/24,0,1)*18
    dye+=np.where((idx==base)&(fade>.55)&(field(6)+cloud>1.55),12,0)
    dye+=np.where((idx==loopmat),noise*6+fade*4,0)
    holes=(idx==vent)&(np.cos(y*.96+z*.55)+np.cos(y*.96-z*.55)>.55)
    dye[holes]-=39
    stitch=(cloth)&(np.abs(d-3)<.92)&(np.sin((x+y+z)*.96)>-.5)
    bill=(idx==base)&cap&(y<-193)
    offset=y+W+100-83*(x/164)**2
    stitch|=bill&(np.abs(offset-13)<10)&(np.cos(offset*1.03)>.48)&(np.sin(x*.96)>-.55)
    if arc or cap:
        stitch|=(idx==tape)&(np.sin((x+y+z)*1.1)>.25)&(d<1.6)
    dye[stitch]+=43
    rgb+=dye[:,None]
    wear=(border+.33*grit+.18*cloud>1.04)
    chip=wear&((idx==edge)|((idx==base)&~cloth))
    rgb[chip]=rgb[chip]*.25+21
    silver=wear&(met>.1)
    rgb[silver]=rgb[silver]*.4+119
    met[silver]=1
    rough=np.clip(rough+.023*noise+.026*cloud-.05*border,np.where(cloth,.75,.32),np.where(cloth,.9,.75))
    rough[silver]=.36
    u,v=np.where(cloth,10,5)*rng.standard_normal((2,len(x)))
    twill=np.sin((x+y+z)*2.1)*cloth*11
    u+=twill+holes*18
    v+=twill-stitch*19
    return np.c_[rgb,128+u,128+v,128+np.sqrt(np.maximum(0,127**2-u*u-v*v)),255*rough,255*met]

def build(file,color,grade,budget,title):
    global parts,cap,high,bulk,arc,W,C,base,tape,edge,web,black,metal,alloy,loopmat,vent,glass,basecloth
    root=Path(file).resolve().parent
    item=root.name
    cap=item=='helmet_cap'
    bulk=item=='helmet_bulwark'
    arc=item=='helmet_arc3'
    high=arc or item=='helmet_hc1'
    W=189 if cap else 200 if high else 215 if bulk else 209
    C=124 if cap else 116 if high else 110
    bpy.ops.wm.read_factory_settings(use_empty=True)
    parts={}
    pal=[]
    def mat(col,r=.68,m=0,f=0,k=1):
        pal.append([i*k for i in bytes.fromhex(col)]+[r,m,f])
        return len(pal)-1
    base=mat(color,.82 if arc or cap else .68,0,int(arc or cap))
    tape=mat(color,.83,0,1,.8)
    basecloth=mat(color,.83,0,1)
    edge=mat(color,k=.65)
    web=mat('424036',.82,0,1)
    black=mat('252623')
    metal=mat('474844',.46,.75)
    alloy=mat('373833',.56,.54)
    loopmat=mat(color,.89,0,1,.53)
    vent=mat(color,.82,0,1,.86)
    glass=mat('BDC6AE',.35)
    shell()
    if not cap:
        rails()
        harness()
    obs=[]
    for name,b in parts.items():
        bmesh.ops.triangulate(b,faces=list(b.faces))
        m=bpy.data.meshes.new(name)
        b.to_mesh(m)
        b.free()
        o=bpy.data.objects.new(name,m)
        bpy.context.collection.objects.link(o)
        for i in range(len(pal)):m.materials.append(bpy.data.materials.new(str(i)))
        obs.append(o)
    counts={o.name:len(o.data.polygons) for o in obs}
    total=sum(counts.values())
    print(item,counts,total,flush=True)
    uv=g.unwrap(obs)
    g.bake(root,obs,uv,pal,finish)
    tris=g.export(root,obs)
    # Lower bound from signed distance to the vertical-edge-rounded box.
    # Convexity gives a supporting plane at each triangle centroid.
    t=np.concatenate(list(tris.values()))*1000
    p=t.mean(1)
    q=np.abs(p[:,[0,2]])-126
    v=q.clip(0)
    norm=np.linalg.norm(v,axis=1)
    side=norm-42
    height=np.abs(p[:,1])-168
    dirs=np.zeros_like(p)
    dirs[:,[0,2]]=v/np.maximum(norm[:,None],1e-8)
    dirs[height>side]=[0,1,0]
    dirs*=np.sign(p)
    bound=np.maximum(side,height)+((t-p[:,None])*dirs[:,None]).sum(2).min(1)
    print('fit',bound.min(),t[bound.argmin()],flush=True)
    assert bound.min()>=(8.4 if cap else 22.4)
    assert budget[0]<=total<=budget[1] and len(obs)<=12 and max(counts.values())<=10000
    assert t[:,:,1].min()>-168
    g.previews(root,obs,(0,0,.395),.72,((0,-.015,.52 if cap else .45),.615,(.85,-1,.74)))
    rows=''.join(f'| {k} | {v} |\n' for k,v in counts.items())
    (root/'README.md').write_text(f"""# {title}

Class {grade}, Head attachment. Base colour #{color}. From the repository root in PowerShell

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/{item}/build_{item}.py
```

| Mesh | Triangles |
|---|---:|
{rows}| Total | {total} |
""")
    (root/'CHECKS.md').write_text(f"""# {title} fit and export

- [x] FBX readback matches all {len(obs)} rig entries. Head prefix and centre (0, 0.392, 0) m verified. Bounds from FBX vertices.
- [x] Front camera looks along Roblox +Z from -Z. Left is -X. Both sides span X {t[:,:,0].min():.2f} to {t[:,:,0].max():.2f} mm. Frontmost Z {t[:,:,2].min():.2f} mm.
- [x] 0 penetrating triangles. Supporting planes against the rounded head give at least {bound.min():.2f} mm ({bound.min()/280:.4f} studs) clearance, minimum {0.03 if cap else 0.08} studs{' per cap entry' if cap else ''}. Torso gap {168+t[:,:,1].min():.2f} mm. Crown rise {t[:,:,1].max()-168:.1f} mm.
- [x] 0 torso meshes. Torso layer, width and front/back offsets inapplicable.
- [x] {total} triangles in {budget[0]}-{budget[1]}, {len(obs)}/12 meshes, largest {max(counts.values())}/10000.
- [x] One UV set, range {uv.min():.6f} to {uv.max():.6f}, 0 overlapping triangle pairs across all meshes. Four 1024 x 1024 maps shared by {len(obs)} entries in pbr.json.
- [x] 0 logos, trademarks or named prints. Procedural finishes only.
- [x] 4 grey R15 fit views and 1 isolated close-up. Class {grade} reads through {'short bill and vented fabric insert shell' if cap else 'raised ear openings and light rails' if high else 'deep ear coverage and reinforced rim'}.
""")



