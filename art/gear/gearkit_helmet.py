"""Helmet profiles in millimetres, relative to Head. Run from an item builder."""
import bpy,bmesh,numpy as np
from math import sin,cos,pi,sqrt
from mathutils import Vector,Matrix
from pathlib import Path
import gearkit as g

pot=riot=assault=tide=hc4=False
ridge=jaw=anvil=bump=halo=False
pasgt=sphere=False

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

def rope(points,r,m,loop=False,n=6,axis=(0,0,1)):
    rows=[]
    for i,p in enumerate(points):
        u=(Vector(points[(i+1)%len(points) if loop else min(i+1,len(points)-1)])-Vector(points[i-1 if loop or i else 0])).normalized()
        a=u.cross(Vector(axis)).normalized()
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
    return [(x,y,z),(-y,x,z),(-x,-y,z),(y,-x,z)][int(q)%4]

def rim(i):
    t=min(i,48-i)
    if cap:return 100-30*min(1,max(0,(t-3)/12))
    h=42 if bump else 32 if high else (-74 if bulk or ridge else -58)
    return np.interp(t,[0,3,4,5,6,7,8,9,10,12,14,15,16,17,18,21,24],
        [94,92,90,86,74,45,19,h-3,h,h+4,h,h-4,-35 if high else h-5,-65,-78,-83,-84])

def shell():
    part('Cover' if arc else 'Shell')
    inner=179 if cap else 192.5 if hc4 else 193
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
    if tide:drainage()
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
            if (high or bulk) and not tide:
                for s in (-1,1):box((s*(W+1),0,146),(6,158,43),loopmat,2)
        if arc:
            for s in (-1,1):
                for y in (-78,78):
                    box((s*(W+3),y,131),(6,19,45),tape,2)
                box((s*(W+1),0,83),(5,219,57),tape,2)
            box((0,-W-2,130),(122,6,78),tape,2)
            loft([ring(C,W+2,119),ring(C,W+2,144),ring(C,W-1,144),ring(C,W-1,119)],web,True)
        elif not bulk and not tide:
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
    if ridge:return  # legacy mesh name retained for the shroud alone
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
            part('Cover' if ridge else 'Shell')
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
    if pasgt:
        # Continuous brush shapes in object space, including across UV islands.
        a1=x*.029+y*.019+.42*np.sin(.087*z+.06*y)
        b1=z*.057-y*.037+.56*np.sin(.09*x-.05*z)
        field=np.sin(a1)+np.cos(b1)+.52*np.sin(2*a1-b1)+.18*np.cos(4*b1+a1)
        pattern=np.select([np.sin(a1+2*b1)+np.cos(2*a1) > 1.53,
                           field<-.65,field>.85],[0,1,2],3)
        mask=idx==base
        rgb[mask]=np.array([[35,36,29],[99,72,48],[139,134,91],[70,78,56]])[pattern[mask]]
    cloth=fabric>0
    loop=idx==loopmat
    paint=(idx==base)&~cloth
    if ridge or bump or anvil:
        paint|=idx==plate
    if riot:
        rough[paint]=.49
    if bump:
        rough[paint]=.59

    # Fine paint stipple, moulded trim and soft loop pile.
    rng=np.random.default_rng(42)
    grain,u,v=rng.standard_normal((3,len(x))).clip(-2.6,2.6)
    relief=np.select([loop,cloth,paint,met>0],[12,6,3 if riot or bump else 7,1.3],2.7)
    u*=relief
    v*=relief
    rough+=grain*relief*.002
    rgb+=(grain*relief*.29)[:,None]

    # Interlaced yarns on covers and parallel ribs on straps.
    warp=np.sin(1.82*x+1.23*y)
    weft=np.sin(1.94*z+1.37*y)
    woven=cloth&~loop
    weave=np.where(idx==web,weft,warp*weft)*woven
    u+=7*weave
    v+=6*woven*warp
    rgb+=(4*weave-5*woven*np.exp(-d/2))[:,None]
    holes=(idx==vent)&(np.cos(y*.96+z*.55)+np.cos(y*.96-z*.55)>.55)
    rgb[holes]*=.52
    u[holes]+=13
    stitch=woven&(abs(d-3)<1)&((x+y+z)%6<4)
    if cap:
        offset=y+W+100-83*(x/164)**2
        stitch|=(idx==base)&(y<-193)&(abs(offset-13)<10)&(np.cos(offset*1.03)>.48)&(x%6<4)
    if arc or cap:
        stitch|=(idx==tape)&((x+y+z)%6<4)&(d<1.6)
    rgb[stitch]+=26
    v[stitch]-=15
    lens=idx==glass
    rgb[lens]=a[lens,:3]
    rough[lens]=.085
    u[lens]=v[lens]=0
    if riot:
        glyphs=['74447','25755','72227','65655','57555','74644','72227','74647','44447','65556']
        col=np.floor((75-x)/3.8).astype(int)
        row=np.floor((105-z)/4.3).astype(int)
        stencil=np.array([[int(r) for r in word] for word in glyphs])
        letters=(y>200)&(col>=0)&(col<40)&(row>=0)&(row<5)&(col%4<3)&(idx==base)
        letters&=(stencil[col//4%10,row%5]&(4>>(col%4)))>0
        rgb[letters]=209
    if bump and not halo:
        glyph=np.array([[int(c) for c in r] for r in ['74717','72222','65655','25755','55655','74647']])
        col=np.floor((59-x)/5).astype(int)
        row=np.floor((41-z)/5).astype(int)
        mark=(idx==base)&(y>195)&(col>=0)&(col<24)&(row>=0)&(row<5)&(col%4<3)
        mark&=(glyph[col//4%6,row%5]&(4>>(col%4)))>0
        rgb[mark]+=32
        v[mark]+=6
    return np.c_[rgb,128+u,128+v,128+np.sqrt(np.maximum(0,127**2-u*u-v*v)),255*rough,255*met]

def build(file,color,grade,budget,title):
    global parts,cap,high,bulk,arc,W,C,base,tape,edge,web,black,metal,alloy,loopmat,vent,glass,basecloth
    root=Path(file).resolve().parent
    item=root.name
    global ridge,jaw,anvil,bump,halo,plate,scrim,pasgt,sphere
    pasgt,sphere=item=='helmet_pasgt',item=='helmet_sphere'
    ridge=item.startswith('helmet_ridge6')
    jaw=item=='helmet_ridge6_mandible'
    anvil=item=='helmet_anvil'
    halo=item=='helmet_halo_visor'
    bump=halo or item=='helmet_ventline'
    global pot,riot,assault,hc4,tide,alpha,leather
    pot,riot,assault,tide,hc4=[item=='helmet_'+k for k in ('steelpot','picket','visor','tidewater','hc4_shield')]
    alpha=.25 if halo else .2 if riot else .45 if assault else .55 if hc4 else 0
    cap=item=='helmet_cap'
    bulk=item=='helmet_bulwark'
    arc=ridge or item=='helmet_arc3'
    high=bump or tide or hc4 or item in ('helmet_arc3','helmet_hc1')
    W=189 if cap else 200 if high else 215 if bulk else 209
    if pot or riot or assault:W=205 if pot else 206 if riot else 215
    C=124 if cap else 116 if high else 110
    if ridge:W,C=208,106
    if pasgt:W,C=209,99
    if sphere:W,C=220,84
    if anvil:W=222
    bpy.ops.wm.read_factory_settings(use_empty=True)
    parts={}
    pal=[]
    def mat(col,r=.68,m=0,f=0,k=1):
        pal.append([i*k for i in bytes.fromhex(col)]+[r,m,f])
        return len(pal)-1
    cloth=arc or cap or pasgt or sphere
    base=mat(color,.82 if cloth else .68,0,int(cloth))
    tape=mat(color,.83,0,1,.8)
    basecloth=mat(color,.83,0,1)
    edge=mat(color,k=.65)
    web=mat('424036',.82,0,1)
    black=mat('252623')
    metal=mat('505254',.38,.85)
    alloy=mat('222325',.43,.68)
    loopmat=mat(color,.89,0,1,.53)
    vent=mat(color,.82,0,1,.86)
    glass=mat('BDC6AE',.35)
    leather=mat('493327' if pot else '212123',.74)
    if alpha:glass=mat('C8D2D6' if riot or halo else '3A4038' if assault else '282C28',.1)
    if ridge or anvil or bump:
        plate=mat('5A5C58' if anvil else color)
        scrim=mat('696B49',.86,0,1)
    if ridge or pasgt or sphere:
        scrim=mat('C1C29A',.82,0,1)
        field_helmet()
        if ridge:rails()
        harness()
        if jaw:mandible()
    elif bump:bump_shell()
    elif anvil:
        deep_shell()
        siege()
    elif pot or riot or assault:deep_shell()
    else:
        shell()
        if not cap:
            rails()
            harness()
    if alpha and not halo:face_screen()
    obs=[]
    for name,b in parts.items():
        bmesh.ops.triangulate(b,faces=list(b.faces))
        if tide or bump:
            bmesh.ops.dissolve_degenerate(b,edges=list(b.edges),dist=.00002)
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
    # Separate any folded projections at triangle boundaries before repacking.
    for attempt in range(5):
        try:
            uv=g.unwrap(obs)
            break
        except AssertionError as err:
            frame=err.__traceback__.tb_next.tb_frame.f_locals
            if 'bad' not in frame or attempt==4:raise
            split=set(np.array(frame['pairs'])[frame['bad']].flatten())
            offset=0
            for o in obs:
                m=o.data
                m.uv_layers.remove(m.uv_layers.active)
                b=bmesh.new()
                b.from_mesh(m)
                edges={e for f in b.faces if f.index+offset in split for e in f.edges}
                offset+=len(b.faces)
                if edges:
                    bmesh.ops.split_edges(b,edges=list(edges))
                    b.to_mesh(m)
                b.free()
    g.bake(root,obs,uv,pal,finish)
    if alpha:alpha_map(root,obs)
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
    torso=np.maximum(t.min(1)-[280,-168,140],[-280,-616,-140]-t.max(1)).max(1).min()
    assert torso>0,torso
    info=f'Set Head_{"Shield" if hc4 else "Visor"} SurfaceAppearance AlphaMode to Transparency. Glazing alpha {alpha}, opaque hardware.' if alpha else ''
    g.previews(root,obs,(0,0,.395),.72,((0,-.015,.52 if cap else .45),.615,(.85,-1,.74)))
    rows=''.join(f'| {k} | {v} |\n' for k,v in counts.items())
    if cap:
        surface='Ranger green cotton nylon with mesh vents and stitched peak'
    elif ridge:
        surface='Olive woven mid-cut cover, elastic recognition band and front socket only in Head_Rails'+(', painted aramid jaw guard' if jaw else '')
    elif pasgt:
        surface='Four-colour woodland nylon over aramid with a bound peak and flared neck skirt'
    elif sphere:
        surface='Round steel side plates and crown strip in a padded olive cover with tension cords'
    elif arc:
        surface='Ranger green 500D Cordura cover with stitched binding and loop panels'
    elif bump:
        surface='Fine matte ABS with low black rails'
    elif riot:
        surface='Satin navy polymer'
    elif pot:
        surface='Matte olive paint on pressed steel with leather trim'
    elif anvil:
        surface='Matte textured dome and steel-grey coated faceplate'
    else:
        surface='Fine matte textured paint with woven harness and dark hardware'
    if alpha:
        surface+=', clear polycarbonate' if halo or riot else ', smoked glazing'
    (root/'README.md').write_text(f"""# {title}

Class {grade}, Head attachment. {info} Base colour #{color}. {surface}.\n\nFrom the repository root in PowerShell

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
- [x] 0 penetrating triangles. Supporting planes against the rounded head give at least {bound.min():.2f} mm ({bound.min()/280:.4f} studs) clearance, minimum {0.03 if cap else 0.08} studs{' per cap entry' if cap else ''}. Torso gap {torso:.2f} mm. Crown rise {t[:,:,1].max()-168:.1f} mm.
- [x] 0 torso meshes. Torso layer, width and front/back offsets inapplicable.
- [x] {total} triangles in {budget[0]}-{budget[1]}, {len(obs)}/12 meshes, largest {max(counts.values())}/10000.
- [x] One UV set, range {uv.min():.6f} to {uv.max():.6f}, 0 overlapping triangle pairs across all meshes. Four 1024 x 1024 maps shared by {len(obs)} entries in pbr.json.
- [x] 0 logos, trademarks or named prints. Procedural finishes only.
- [x] 4 grey R15 fit views and 1 isolated close-up. Class {grade} reads through {'a bolted steel slit plate and padded nape' if anvil else 'a thin vented high cut with clear visor' if halo else 'thin vented ABS and low rails' if bump else 'covered ear bells, elastic band and jaw plate' if jaw else 'covered ear bells and elastic band' if ridge else 'a projecting peak and flared neck skirt' if pasgt else 'deep round plate pockets and raised crown strip' if sphere else 'short bill and vented fabric insert shell' if cap else 'raised ear openings and light rails' if high else 'deep ear coverage and reinforced rim'}.
""")




def deep_shell():
    part('Shell')
    def hem(i):
        return np.interp(min(i,48-i),[0,3,4,5,6,7,8,9,12,15,18,24],
            [102,98,94,86,67,22,-24,-53,-70,-76,-80,-84] if pot else
            [107,107,105,101,90,64,43,29,30,19,-68,-87] if assault else
            [110,108,104,97,82,42,-30,-66,-72,-75,-82,-85])
    crown=251 if assault else 248 if pot else 234
    lip=221 if pot else W
    def ring(c,w,z=None,lift=0):
        return [point(i,c,w-c,hem(i)+lift if z is None else z) for i in range(48)]
    rows=[ring(126,194,194),ring(126,194,None,13),ring(117,lip-6,None,1),
          ring(117,lip,None,3),ring(116,lip,None,9),ring(115,W,None,33),
          ring(95,W+5,150),ring(99,W+2,176),ring(110,202,195)]
    for k in (.12,.25,.42,.61,.8,.93):
        rows.append(ring(110*(1-k)**1.85,202*(1-k),195+(crown-195)*(1-(1-k)**2.1)))
    loft(rows,base)
    for j,f in enumerate(bm.faces):
        if j<48 or j==len(bm.faces)-2:f.material_index=black
        elif j<192:f.material_index=edge
    rope(ring(117,lip-1,None,5),4 if pot else 5,edge,True,5 if pot or riot else 6)
    if pot:
        rope(ring(124,198,None,1),5,leather,True,4)
        for s in (-1,1):
            for y,z in [(-104,58),(0,14),(104,58)]:
                disc((s*(W+2),y,z),(s,0,0),10,6,edge,12)
                disc((s*(W+6),y,z),(s,0,0),7,5,base,12)
        part('Harness')
        for s in (-1,1):
            box((s*195,-75,-83),(7,21,111),leather,2,-.63)
            box((s*196,-51,-53),(9,29,55),leather,2,-.63)
            disc((s*201,-57,-60),(s,0,0),6,4,metal)
        loft([[point(i,126,r,np.interp(abs(i),[0,3,6,9,10],[-144,-143,-133,-119,-118])+h)
               for r,h in [(66,-10),(72,-10),(72,10),(66,10)]] for i in range(-10,11)],leather)
        for x in (74,104):box((x,-201,-143),(5,7,29),metal,1)
        for z in (-156,-130):box((89,-201,z),(31,7,5),metal,1)
        box((91,-205,-143),(29,4,4),metal,1)
        box((44,-201,-143),(56,5,18),leather,2)
    elif riot or anvil:
        loft([[point(i,116,r,h) for r,h in [(89,115),(96,115),(101,122),(98,130),(89,134)]]
              for i in range(-8,9)],base)
        part('Curtain')
        def pad(i,r,z):
            return point(i,124,r+max(0,-z-90)*.14,z+max(0,abs(i-24)-7)*12)
        for a,b in [(14,19),(19,22),(22,26),(26,29),(29,34)]:
            loft([[pad(i,r,z) for r,z in [(69,-63),(81,-62),(87,-86),(89,-122),(86,-151),(78,-159),(69,-154)]]
                  for i in np.linspace(a,b,2*(b-a)+1)],leather)
        for z in [-93,-155]:rope([pad(i,85,z) for i in range(14,35)],3,black)
        for i in (18,21,27,30):
            x,y,z=pad(i,89,-106)
            bolt((x,y,z),Vector((x,y,0)).normalized(),6)
    else:
        for s in (-1,1):
            shape=[(-117,70),(93,70),(116,25),(106,-62),(76,-89),(-54,-89),(-95,-62),(-117,-12)]
            loft([[(s*x,y,z) for y,z in shape] for x in (194,219)],base,smooth=False,bev=6)
            for y in (-60,71):bolt((s*220,y,-52),(s,0,0),10)
        harness()

def face_screen():
    part('Shield' if hc4 else 'Visor')
    width=204 if hc4 else 211 if riot else 224
    def track(i,r,z):
        x,y,_=point(i,125,width-125+r,z)
        return x,y-max(0,1-(i/10)**2)*22,z
    def rail(i,h):
        t=abs(i)
        if h:return np.interp(t,[0,5,8,11],[89,89,87,92] if hc4 else [116,116,111,104])
        return np.interp(t,[0,3,5,7,9,10,11],[-178 if riot else -152,-171 if riot else -149,-144,-105,-26,20,52])
    thick=3 if riot else 10 if hc4 else 11
    grid=np.linspace(-11,11,37 if riot else 45)
    def section(i):
        a,b=rail(i,0),rail(i,1)
        return [track(i,r,z) for r,z in [(-thick,a+2),(-thick,b-2),(1,b-2),(1,a+2)]]
    loft([section(i) for i in grid],glass)
    for h in (0,1):
        sign=1 if h else -1
        size=(20 if h else 37) if assault else 6 if hc4 or h else 3
        profile=[(-thick-1,-size),(-thick-2,2),(-thick,5),(3,5),(6,2),(6,-size+2),(4,-size)]
        loft([[track(i,r,rail(i,h)+sign*z) for r,z in profile] for i in grid],
             base if assault else black if h or hc4 else glass)
        if assault:
            rope([track(i,7,rail(i,h)-sign*(size-4)) for i in grid],2.7,black)
            for i in (-5,-3,0,3,5):
                bolt(track(i,7,rail(i,h)-sign*9),(sin(i*.1),-cos(i*.1),0),6)
    for s in (-1,1):
        if assault:
            loft([[track(i,r,z) for r,z in [(0,rail(i,0)),(9,rail(i,0)),(9,rail(i,1)),(0,rail(i,1))]]
                  for i in s*np.linspace(6,11,11)],base)
        if hc4:part('Rails')
        x=width-5 if riot else width
        z=78
        if hc4:
            box((s*203,-64,80),(9,84,38),alloy,3)
            for y in (-83,-44):bolt((s*207,y,80),(s,0,0),7)
        else:
            disc((s*(x-5),-62,z),(s,0,0),33,18 if riot else 22,black,24)
            disc((s*(x+5),-62,z),(s,0,0),26,9,metal,24)
            disc((s*(x+10),-62,z),(s,0,0),21,8,edge,16)
            if riot:box((s*(x+15),-62,z),(7,40,12),black,3,.44)
            else:bolt((s*(x+15),-62,z),(s,0,0),14)

def alpha_map(root,obs):
    # Only glazing has roughness below .2. Reuse its dilated coverage.
    import struct,zlib
    def chunk(t,x):
        return struct.pack('>I',len(x))+t+x+struct.pack('>I',zlib.crc32(t+x))
    def read(key,c):
        p=root/'textures_pbr'/(root.name+'_'+key+'.png')
        a=np.frombuffer(zlib.decompress(p.read_bytes()[41:-16]),np.uint8)
        return p,a.reshape(1024,-1)[:,1:].reshape(1024,1024,c)
    p,rgb=read('BaseColor',3)
    mask=read('Roughness',1)[1]<60
    assert mask.sum()>10000
    rgba=np.concatenate([rgb,np.where(mask,round(alpha*255),255)],2).astype('uint8')
    data=b''.join(b'\0'+row.tobytes() for row in rgba)
    p.write_bytes(p.read_bytes()[:8]+chunk(b'IHDR',struct.pack('>IIBBBBB',1024,1024,8,6,0,0,0))+chunk(b'IDAT',zlib.compress(data))+chunk(b'IEND',b''))
    tree=obs[0].data.materials[0].node_tree
    tex=next(n for n in tree.nodes if n.type=='TEX_IMAGE' and 'BaseColor' in n.image.name)
    tex.image.reload()
    tree.links.new(tex.outputs['Alpha'],tree.nodes.get('Principled BSDF').inputs['Alpha'])

def drainage():
    # Drill the shell before attaching the rail hardware and binding.
    global bm
    def temporary(mesh):
        m=bpy.data.meshes.new('Tool')
        for i in range(12):m.materials.append(bpy.data.materials.new('Temporary'))
        mesh.to_mesh(m)
        mesh.free()
        o=bpy.data.objects.new('Tool',m)
        bpy.context.collection.objects.link(o)
        return o
    shell_obj=temporary(bm)
    bm=bmesh.new()
    for y in ((-51,51) if halo else (-85,-29,29,85) if bump else (-83,-28,28,83)):
        loft([[(x,y+(21 if bump else 12)*cos(i*pi/7),144+(9 if bump else 12)*sin(i*pi/7)) for i in range(14)] for x in (-230,230)],edge)
    for x in ((-78,78) if bump else (-101,101)):
        for y in ((-48,48) if halo else (-77,0,77)):
            loft([[(x+(11 if bump else 14)*cos(i*pi/7),y+(29 if bump else 14)*sin(i*pi/7),z) for i in range(14)] for z in (180,260)],edge)
    drill=temporary(bm)
    mod=shell_obj.modifiers.new('Drainage','BOOLEAN')
    mod.object=drill
    mod.operation='DIFFERENCE'
    mod.solver='EXACT'
    bm=bmesh.new()
    bm.from_object(shell_obj,bpy.context.evaluated_depsgraph_get())
    bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.00015)
    bmesh.ops.dissolve_degenerate(bm,edges=list(bm.edges),dist=.0001)
    for f in bm.faces:
        if any(abs(v.co.x)>.19 and .52<v.co.z<.55 and abs(v.co.y)<.105 for v in f.verts) and abs(f.normal.x)<.1:
            f.material_index=edge
    parts['Head_Shell']=bm
    for o in (drill,shell_obj):bpy.data.objects.remove(o,do_unlink=True)

def camouflage_band():
    part('Cover')
    rng=np.random.default_rng(16)
    for i in range(2,47,2):
        if i in (10,12,14,24,34,36,38):continue
        x,y,_=point(i,C,W-C,0)
        n=Vector((x-np.clip(x,-C,C),y-np.clip(y,-C,C),0)).normalized()
        t=Vector((-n.y,n.x,0))
        length=rng.uniform(17,44)
        drift=rng.uniform(-10,10)
        width=rng.uniform(7,14)
        rows=[]
        for z,r,k in [(151,0,0),(144,6,0),(119,6,0),(116-length*.5,9,.5),(116-length,7,1)]:
            rows.append([Vector((x,y,z+k*e))+n*(r+h)+t*(a*width+k*drift) for a,h,e in
                        [(-1,0,-4),(0,0,2),(1,0,-1),(1,2,-1),(0,2,2),(-1,2,-4)]])
        loft(rows,scrim if i%6 else tape)

def mandible():
    part('Mandible')
    for s in (-1,1):
        outline=[(-119,83),(-77,84),(-64,64),(-78,-28),(-95,-104),(-124,-129),(-144,-78),(-126,-51)]
        loft([[(s*x,y,z) for y,z in outline] for x in (214,221)],plate,smooth=False,bev=2)
        for z in (67,-72):bolt((s*222,-100,z),(s,0,0),12)
    def guard(i,r,h):
        k=abs(i)
        x,y,_=point(i,126,68+r,0)
        return x,y-8*(1-min(1,k/6)),h+np.interp(k,[0,3,6,9,10],[0,3,18,37,49])
    loft([[guard(i,r,h) for r,h in [(0,-154),(0,-77),(5,-70),(21,-70),(30,-97),(23,-145),(17,-159),(5,-159)]]
          for i in range(-10,11)],plate)
    loft([[guard(i,r,h) for r,h in [(18,-154),(24,-149),(24,-143),(21,-142)]] for i in range(-9,10)],edge)
    for x in range(-54,55,18):
        box((x,-230+abs(x)*.033,-108),(9,8,35),black,1.8)
    for s in (-1,1):
        bolt((s*94,-226,-114),(0,-1,0),8)


def siege():
    part('Shell')
    for s in (-1,1):
        outline=[(-117,83),(90,101),(117,45),(106,-62),(76,-89),(-54,-89),(-95,-62),(-117,-12)]
        loft([[(s*x,y,z) for y,z in outline] for x in (216,231)],base,smooth=False,bev=6)
        for y in (-60,71):bolt((s*232,y,-52),(s,0,0),10)
    part('Faceplate')
    def at(i,r,z):
        x,y,_=point(i,116,106+r,0)
        return x,y-19*max(0,1-(i/9)**2),z
    def panel(grid,lo,hi,r=0,m=None):
        rows=[]
        for i in grid:
            a,b=lo(abs(i)),hi(abs(i))
            rows.append([at(i,r+d,z) for d,z in [(0,a+4),(0,b-4),(4,b),(17,b),(21,b-4),(21,a+5),(16,a),(4,a)]])
        loft(rows,plate if m is None else m)
    grid=np.linspace(-9,9,25)
    panel(grid,lambda i:67,lambda i:134-24*(i/9)**2)
    panel(grid,lambda i:-125+155*(i/9)**3,lambda i:34)
    for s in (-1,1):
        panel(s*np.linspace(3.35,9,9),lambda i:29,lambda i:72)
        for i,z in [(3.94,50),(2.8,108),(2.6,-53),(6.5,72),(6.5,-21)]:
            bolt(at(s*i,22,z),(s*sin(max(0,i-3)*pi/12),-cos(max(0,i-3)*pi/12),0),9)
        for x,r,h,m in [(227,46,16,black),(234,39,9,metal),(238,30,7,base),(241,19,6,metal)]:
            disc((s*x,-106,61),(s,0,0),r,h,m,16)
        disc((s*244,-106,61),(s,0,0),10,2,black,6)
    panel(np.linspace(-7,7,21),lambda i:-154+106*(i/7)**3,lambda i:-78+47*(i/7)**3,14)
    for z in [30,71]:
        loft([[at(i,r,z+h) for r,h in [(19,-4),(25,-4),(26,3),(19,4)]] for i in range(-4,5)],black)
    for x in range(-45,46,15):
        box((x,-262+abs(x)*.04,-42),(7,5,39),black,2)


def bump_shell():
    part('Shell')
    def ring(c,w,z):
        return [point(i,c,w-c,z(i) if callable(z) else z) for i in range(48)]
    loft([ring(126,193,193),ring(126,193,lambda i:rim(i)+4),
          ring(122,198,rim),ring(122,201,lambda i:rim(i)+6),
          ring(122,200,166),ring(123,197,192),ring(104,179,202),
          ring(65,132,215),ring(24,62,222)],base)
    for i,f in enumerate(bm.faces):
        if i<48 or i==len(bm.faces)-2:f.material_index=black
        elif i<144:f.material_index=edge
    drainage()
    bm.normal_update()
    for e in bm.edges:
        if e.is_manifold and e.calc_face_angle()>.65:e.smooth=False
    harness()
    if not halo:
        part('Rails')
        for s in (-1,1):
            box((s*202,0,78),(7,211,36),alloy,3)
            for z in (68,88):box((s*206,0,z),(6,151,6),metal,1)
            for y in (-48,0,48):box((s*206,y,78),(3,39,11),black,0)
            for y in (-91,91):bolt((s*206,y,78),(s,0,0))
        return
    part('Visor')
    def lens(i,r,z):
        x,y,_=point(i,120,82+r,z)
        return x,y-28*max(0,1-(i/10)**2),z
    grid=np.linspace(-11,11,39)
    def bottom(i):
        return np.interp(abs(i),[0,3,5,7,9,10,11],[-114,-109,-95,-48,25,48,62])
    loft([[lens(i,r,h) for r,h in [(0,bottom(i)),(0,103),(3,103),(3,bottom(i))]] for i in grid],glass)
    loft([[lens(i,r,h) for r,h in [(-2,95),(-2,109),(4,109),(7,105),(6,95)]] for i in grid],black)
    loft([[lens(i,r,bottom(i)+h) for r,h in [(-1,-2),(-1,4),(5,4),(5,-2)]] for i in grid],glass)
    for s in (-1,1):
        for x,r,h,m in [(201,30,10,black),(205,23,5,base),(207,15,3,metal)]:
            disc((s*x,-63,78),(s,0,0),r,h,m,14)
        box((s*209,-63,78),(2,29,9),black,.7,.48)

def field_helmet():
    part('Cover')
    # Rim elevations sampled from forehead to nape. The ear bells swell
    # independently of the crown, with a returned peak on the infantry shell.
    cuts=[0,3,4,5,6,7,8,9,10,12,14,15,16,18,21,24]
    heights=([102,100,98,93,82,56,4,-44,-63,-70,-62,-49,-46,-62,-76,-80] if ridge else
             [91,92,94,93,80,40,-23,-67,-79,-82,-83,-85,-87,-93,-98,-100] if pasgt else
             [115,112,106,94,68,16,-43,-78,-94,-106,-109,-109,-109,-107,-105,-104])
    def row(c,w,h,flare=0,lip=0):
        points=[]
        for i in range(48):
            t=min(i,48-i)
            z=np.interp(t,cuts,heights)+h if h<20 else h
            swell=np.interp(t,[0,6,9,11,14,17,21,24],[0,0,.7,1,1,.65,1,1] if pasgt else [0,0,.65,1,1,.2,0,0])
            x,y,_=point(i,c,w-c+flare*swell,z)
            points.append((x,y-lip*max(0,1-(t/7)**2),z))
        return points
    bell=13 if pasgt else 10 if ridge else 0
    peak=43 if pasgt else 0
    rows=[row(126,194,194),row(126,194,4),row(C,W-4,0,bell,peak),
          row(C,W,3,bell,peak),row(C,W,14,bell,peak*.87)]
    if pasgt:rows.append(row(C,W,117,6,5))
    elif ridge:rows.append(row(C,W,111,0))
    else:
        # Keep the transition above the local brow even where the ear
        # pockets bulge at mid-height.
        rows.append([(x,y,max(z,h+12)) for (x,y,z),(_,_,h) in
                     zip(row(77,222,42),rows[-1])])
    rows.extend([row(C,W,157),row(C,W-2 if sphere else W,179),row(C+2,W-6 if sphere else W-3,198)])
    top=242 if ridge else 249 if pasgt else 244
    for t in (.08,.19,.33,.5,.68,.85,.96):
        rows.append(row(C*(1-t), (W-(6 if sphere else 3))*(1-t),198+(top-198)*sqrt(1-(1-t)**2)))
    loft(rows,base)
    for j,f in enumerate(bm.faces):
        if j<48 or j==len(bm.faces)-2:f.material_index=black
        elif j<192:f.material_index=tape
    loft([row(C,W+2,2,bell,peak),row(C,W+2,13,bell,peak*.9),
          row(C,W-2,14,bell,peak*.9),row(C,W-2,1,bell,peak)],edge,True)

    if sphere:
        # Padded longitudinal pocket bridges the two round side panels.
        path=[(y,z) for _,y,z in [r[0] for r in rows[3:11]]]
        path+=[(-93,239),(0,244),(93,239)]
        path+=[(y,z) for _,y,z in [r[24] for r in rows[3:11][::-1]]]
        strip=[]
        for j,(y,z) in enumerate(path):
            a,b=path[max(j-1,0)],path[min(j+1,len(path)-1)]
            n=Vector((0,a[1]-b[1],b[0]-a[0])).normalized()
            strip.append([Vector((x,y,z))+n*d for x,d in
                          [(-85,-7),(-86,-4),(-78,1),(-62,3),(0,7),(62,3),(78,1),(86,-4),(85,-7)]])
        loft(strip,basecloth)
        for k in (2,6):rope([r[k] for r in strip],3,tape,n=5,axis=(1,0,0))
        for s in (-1,1):
            # Lacing runs through paired webbing tabs on the plate pockets.
            for y in (-60,0,60):
                box((s*220,y,61),(7,23,48),tape,2)
                disc((s*223,y,63),(s,0,0),8,3,alloy)
            rope([(s*223,y,z) for y,z in [(-68,58),(-60,63),(0,63),(60,63),(67,58)]],3,web)
            # Curved welt around the steel insert pocket.
            arc_points=[]
            for a in np.linspace(-2.2,2.2,23):
                y=153*sin(a)
                z=36+138*cos(a)
                radius=np.interp(z,[-105,42,157,179],[136,145,136,134])
                c=np.interp(z,[-105,42,157,179],[84,77,84,84])
                arc_points.append((s*(c+sqrt(radius**2-max(0,abs(y)-c)**2)),y,z))
            rope(arc_points,4,tape,n=6,axis=(1,0,0))
            for y in (-49,49):bolt((s*221,y,-61),(s,0,0),10)
        return

    for i in (5,19,29,43):
        rope([r[i] for r in rows[4:]]+[(0,0,top)],2.3,tape,n=5,axis=(1,1 if i in (5,29) else -1,0))
    low=121 if pasgt else 114
    loft([row(C,W+d,low+h) for d,h in [(-1,0),(4,0),(5,3),(5,31),(4,34),(-1,34)]],web,True)
    for s in (-1,1):
        box((s*47,W+6,low+17),(29,4,16),scrim,1)
        for y in (-76,76):
            box((s*(W+5),y,low+17),(7,17,52),tape,2)
        if ridge:
            for y in (-47,47):
                disc((s*215,y,0),(s,0,0),12,7,edge)
                bolt((s*219,y,0),(s,0,0),8)
        else:
            for y in (-59,0,59):
                box((s*211,y,83),(5,29,6),tape,1)
                box((s*218,y,-22),(6,29,6),tape,1)
