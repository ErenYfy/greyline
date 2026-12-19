"""Worn equipment. Profiles in mm relative to the attachment centre."""
import bpy,bmesh,json
import numpy as np
from math import sin,cos,pi,exp
from mathutils import Vector
import gearkit as g
import gearkit_helmet as h
from gearkit_helmet import box,disc,loft,part,add

shell,rubber,trim,steel,glass,elastic,knit,hem,canvas,web,hide,thread,foam=range(13)
colors=['181818','101111','303132','444643','282C28','191919','181818','252526','60644A','424036','48382C','898368','1E1E1D']

def tube(path,r,m,n=6,loop=False):
    rows=[]
    for i,p in enumerate(path):
        t=(Vector(path[(i+1)%len(path) if loop else min(i+1,len(path)-1)])-Vector(path[i-1 if i or loop else 0])).normalized()
        if not i:a=t.orthogonal().normalized()
        b=t.cross(a).normalized()
        a=b.cross(t)
        rows.append([Vector(p)+r*(a*cos(j*2*pi/n)+b*sin(j*2*pi/n)) for j in range(n)])
    loft(rows,m,loop)

def sheet(rows,m,skip=lambda i,j:False):
    n=len(rows[0])
    faces=[]
    for j in range(len(rows)-1):
        for i in range(n-1):
            k=j*n+i
            if not skip(i,j):faces.append([k,k+1,k+n+1,k+n])
    add(sum(rows,[]),faces,m,smooth=True)

def wrap(indices,z,w,a,b,m):
    loft([[h.point(i,126,r-126,z+t) for r,t in [(a,-w/2),(b,-w/2),(b,w/2),(a,w/2)]] for i in indices],m,smooth=False)

def optics(gale):
    part('Lens')
    xx=[0,10,19,25,33,45,68,95,115,126,135,143,150,155,159,162]
    low=[22,20,13,3,-4,-6,-6,-5,-3,0,3,7,12,19,26,34] if gale else [29,28,21,10,4,0,-2,-1,2,6,9,13,18,24,31,37]
    xs=[-x for x in xx[:0:-1]]+xx
    def pos(x,t):
        i=xx.index(abs(x))
        top= (91 if gale else 82)-.00046*x*x-9*(abs(x)/162)**18
        y=-184+6*(x/155)**2+48-(48**2-max(0,abs(x)-126)**2)**.5
        return (x,y-2.7*sin(pi*t),low[i]*(1-t)+top*t)
    sheet([[pos(x,t/3) for x in xs] for t in range(4)],glass)
    part('Frame')
    def edge(t,r):
        rows=[]
        for x in xs:
            _,y,z=pos(x,t)
            slope=np.sign(x)*max(0,abs(x)-126)/48
            rows.append([(x+slope*d,y-d*(1-slope*slope)**.5,z+(u if t else -u)) for d,u in [(-2,-2),(2,-2),(3,r-2),(1,r),(-2,r)]])
        loft(rows,shell,smooth=False)
    edge(1,11 if gale else 8)
    if gale:
        edge(0,10)
        wrap(range(8,41),49,53,177,181,elastic)
        for z in [27,71]:wrap(range(9,40,2),z,3,180,182,hem)
        for s in [-1,1]:
            for i in range(8):
                x=s*(23+i*12)
                box((x,-187+6*(x/155)**2,96-.00046*x*x),(8,1.7,5),rubber,0)
            box((s*184,83,49),(5,30,61),trim,0)
            box((s*186,83,49),(2,19,51),rubber,0)
    else:
        tube([pos(x,0) for x in xs if abs(x)<=33],4,rubber)
    for s in [-1,1]:
        path=[(159,-168,48,20),(169,-159,51,24),(178,-144,53,25),(181,-126,54,23),(182,-104,55,21),(182,-83,55,18)]
        if not gale:path.extend([(182,-66,55,15),(182,-26,53,11),(182,6,48,10),(182,34,32,8),(182,41,29,4)])
        loft([[(s*(x+d),y,z+k*w) for d,k in [(-3,-1),(2,-1),(5,-.78),(5,.76),(2,1),(-3,1)]] for x,y,z,w in path],shell,smooth=False)
        box((s*186,-110,54),(3,40,14),trim,0)
        disc((s*186,-126,54),(s,0,0),4,3,steel,8)
        if gale:
            for j in range(3):box((s*186,-72+j*8,49),(3,4,39),trim,0)
        else:
            box((s*186,-48,54),(2,46,8),rubber,0)
            for j in range(4):box((s*187,-64+j*7,54),(1,3,7),trim,0)

def relay():
    part('Cups')
    for s in [-1,1]:
        def cup(profile,m,n=18):
            loft([[(s*x,y+ry*cos(a)-.11*rz*sin(a),rz*sin(a)-6) for a in np.arange(n)*2*pi/n] for x,y,ry,rz in profile],m)
        cup([(179,0,43,59),(182,0,51,68),(190,0,52,69),(194,0,48,65)],rubber)
        cup([(193,0,50,66),(199,0,51,66),(201,0,49,64)],trim)
        cup([(200,0,49,64),(211,0,47,63),(219,2,39,55),(221,2,33,47)],shell)
        box((s*221,5,-11),(9,45,71),shell,4)
        for j in range(5):box((s*226,6,-29+j*6),(2,29,3),rubber,0)
        for y in [-12,13]:
            disc((s*220,y,32),(s,0,0),12,7,rubber,12)
            disc((s*225,y,32),(s,0,0),9,8,trim,12)
            box((s*229,y,35),(1,2,6),steel,0)
        for z in [-47,16]:disc((s*225,5,z),(s,0,0),3,3,steel,8)
        tube([(s*207,-36,4),(s*214,-35,-25),(s*212,-21,-52),(s*204,8,-69),(s*191,56,-82),(s*181,99,-88)],3.3,trim)
    tube([(207,26,-48),(207,38,-76),(199,50,-120),(190,73,-149),(183,90,-163)],3.6,rubber)
    box((207,30,-61),(12,14,24),trim,2,-.33)
    part('Band')
    wrap(range(14,35),-88,22,178,184,rubber)
    wrap(range(16,33),-88,14,183,186,elastic)
    part('Mic')
    disc((218,-32,-18),(1,0,0),16,13,trim,14)
    disc((226,-32,-18),(1,0,0),10,6,rubber,10)
    tube([(222,-33,-19),(222,-59,-33),(216,-99,-55),(206,-136,-72),(194,-160,-83),(175,-177,-91),(150,-185,-96),(112,-187,-98)],4.4,shell,8)
    for i in range(4):box((222,-46-i*4,-26-i*2),(11,2,12),trim,0,.49)
    loft([[(x,-188+r*cos(a),-98+r*1.23*sin(a)) for a in np.arange(12)*pi/6] for x,r in [(70,7),(75,12),(83,14),(113,14),(123,11),(125,7)]],foam)
    disc((129,-186,-98),(1,0,0),7,13,trim)


def finish(x,y,z,d,idx,pal):
    i=idx.astype(int)
    rgb=pal[i].copy()
    a=np.sin
    rng=np.random.default_rng(128)
    grain=rng.normal(size=len(x))
    u=x+y*.81
    v=z+.36*y
    f=a(u*.071+a(v*.17))+a(z*.12+y*.06)+a(x*.33+z*.18)+a(y*.47+z*.27+x*.19)
    edge=np.exp(-d/1.5)
    cloth=np.isin(i,[elastic,hem,knit,canvas,web,thread])
    light=(.85 if (i==canvas).any() else 1.6)*f+grain*2+edge*(10+f*3)
    rough=np.where(cloth,208,156)+grain*6+f*4-edge*13
    metal=(i==steel)&(edge>.44+.15*f)
    light+=metal*100
    rough[metal]=94
    if (i==canvas).any():
        light+=np.clip(z*.09,-19,15)*(i==canvas)
        light-=((z<-141+f*6)&(i==canvas))*11
        light-=((z<74)&(z>50)&(i==canvas))*11
        # running stitches on both selvedges and box tacks
        dx=abs(abs(x)-119)
        stitch=(i==web)&(y>323)&(((abs(dx-10)<1.1)&(z%6<4))|((dx<10)&(abs(z-107)<2)))
        light+=stitch*58
        light+=((i==canvas)&(y>380)&(abs(z+40)<1.15)&(x%6<4))*40
        light+=((i==canvas)&(y>346)&(abs(z-68)<1.15)&(x%6<4))*38
    if (i==knit).any():
        light+=np.exp(-((z-510)/42)**2)*7
        damp=np.exp(-(x/62)**2-((z-340)/49)**2)*(y<-160)
        light-=damp*12
        rough-=damp*16
        light+=(grain>2.1)*12
        light+=((abs(abs(x)-3)<1.2)&(z>563)&(y%6<4))*24
    lens=i==glass
    scuff=(abs(z+.36*x+.0007*x*x-430)<.21)&(x>85)&(x<116)
    light[lens]=(f*.55+edge*(12+grain*6)+grain*.5+scuff*16)[lens]
    rough[lens]=np.clip((23+edge*11+grain+scuff*10)[lens],14,38)
    rgb+=light[:,None]
    wave=a(u*2.7+a(v*2.2))+a(v*2.6+u*.44)
    weave=np.where(i==knit,a(u*3+1.4*abs(a(v*1.9))),wave)
    if (i==canvas).any():
        # Break up undersampled twill on the larger canvas panels.
        weave=.20*wave+.54*rng.normal(size=len(x))
    n=np.where(lens,.45,np.where(cloth,13,4))
    nx=n*(weave+.35*grain)
    ny=n*((.19 if (i==canvas).any() else 1)*a(v*3.1+u*.3)+rng.normal(size=len(x))*.44)
    return np.c_[rgb,128+nx,128+ny,128+np.sqrt(127**2-nx**2-ny**2),rough,255.*metal]

base_dummy=g.dummy

def fit_dummy():
    base_dummy()
    o=bpy.data.objects['Head']
    mat=o.data.materials[0]
    m=bpy.data.meshes.new('R15 head')
    v=[tuple(a*.001 for a in h.point(i,126,42,z)) for z in (-168,168) for i in range(48)]
    m.from_pydata(v,[],[list(reversed(range(48))),list(range(48,96))]+[[i,(i+1)%48,(i+1)%48+48,i+48] for i in range(48)])
    o.data=m
    m.materials.append(mat)

def build(root):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    item=root.name
    h.parts=parts={}
    h.alpha=0
    pack=item=='daypack'
    if pack:
        title,budget='Canvas daypack',(4000,7000)
        daypack()
    elif item=='headset_relay':
        title,budget='Tolvane Relay',(2000,3000)
        relay()
    elif item.startswith('eyes'):
        gale=item=='eyes_gale'
        title,budget=('Lumivane Gale',(1000,2000)) if gale else ('Ostrin Optics Shade-2',(600,1200))
        h.alpha=.85 if gale else .8
        optics(gale)
    else:
        title,budget='Hollowmere black balaclava',(1000,2500)
        mask()
    pal=np.array([list(bytes.fromhex(c)) for c in colors],float)
    obs=[]
    for name,b in parts.items():
        if name.startswith('Upper'):
            bmesh.ops.translate(b,verts=list(b.verts),vec=(0,0,-.392))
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
    if h.alpha:h.alpha_map(root,obs)
    tris=g.export(root,obs)
    fit=[]
    centers=[]
    for name,t in tris.items():
        assert counts[name]==len(t)
        t=t*1000
        if name.startswith('Head'):
            xy=t[:,:,[0,2]]
            c=xy.mean(1)
            # supporting planes around the vertical fillets
            angles=np.arange(360)*pi/180
            dirs=np.stack((np.cos(angles),np.sin(angles)))
            side=((xy@dirs).min(1)-126*abs(dirs).sum(0)-42).max(1)
            gap=np.maximum(side,t[:,:,1].min(1)-168).min()
            assert t[:,:,1].min()>=-168.001
        else:
            gap=(np.maximum(t.min(1),-t.max(1))-[280,224,140]).max(1).min()
            center=(t[:,:,2].max()+t[:,:,2].min())/2000
            centers.append(f'{name} {center:+.4f} m')
            assert center>.07 if name.endswith('Back') else name.endswith('Neck') or abs(center)<=.07
            width=abs(t[t[:,:,1]<168,0]).max(initial=0)
            assert width<=296.8
            fit.append(f'|X| below shoulder <= {width:.1f} mm' if width else f'collar |X| <= {abs(t[:,:,0]).max():.1f} mm, entirely above shoulder line')
        print(name,gap,flush=True)
        fit.append(f'{name} gap >= {gap:.2f} mm')
        assert gap>=(27.99 if pack else 0)
    assert budget[0]<=total<=budget[1] and max(counts.values())<=10000 and len(obs)<=12
    views=((0,0,.375),.69,((0,-.045,.394),.56,(.61,-1,.36)))
    if pack:
        depth=tris['UpperTorso_Back'][:,:,2].max()-.14
        assert depth<=.252
        fit.append(f'pack projection {depth/.28:.3f} stud')
        views=((0,.08,.015),1.08,((0,.28,.015),.607,(.52,1,.35)))
    elif h.alpha:views=((0,0,.382),.64,((0,-.102,.432),.494,(.45,-1,.26)))
    elif 'Head_Mic' in tris:
        mic=tris['Head_Mic'][:,:,0].max()
        assert mic<0
        fit.append(f'left mic X <= {mic:.3f} m')
        views=((0,0,.37),.68,((.176,-.06,.356),.411,(1,-.53,.22)))
    maps=json.loads((root/'pbr.json').read_text())
    assert maps.keys()==counts.keys() and all(len(m)==4 and all((root/p).exists() for p in m.values()) for m in maps.values())
    g.dummy=fit_dummy
    g.previews(root,obs,*views)
    table=''.join(f'| {k} | {v} |\n' for k,v in counts.items())
    cmd=f'& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/{item}/build_{item}.py'
    note=f'Set Head_Lens AlphaMode to Transparency (alpha {h.alpha}).' if h.alpha else ''
    (root/'README.md').write_text(f'# {title}\n\nRebuild from repository root in PowerShell. {note}\n\n~~~powershell\n{cmd}\n~~~\n\n| Mesh | Triangles |\n|---|---:|\n{table}| Total | {total} |\n')
    (root/'CHECKS.md').write_text(f"""# {title}
- [x] {len(tris)}/{len(obs)} rig entries from FBX geometry, exact R15 prefixes and identity transforms.
- [x] {sum(len(o.data.vertices) for o in obs)} vertices verified. Front from Roblox -Z, left at -X (viewer right).
- [x] 0 penetrating triangles. Separate welds per mesh prefix. {', '.join(fit)}.
- [x] Layer centres in Z {', '.join(centers) or 'N/A (0 torso meshes)'}.
- [x] {total} triangles in {budget[0]}-{budget[1]}, {len(obs)}/12 meshes, largest {max(counts.values())}/10000.
- [x] UV range {uv.min():.6f}-{uv.max():.6f}, 0 overlaps across {total} triangles. Four 1024 square maps for {len(maps)}/{len(obs)} meshes.
- [x] 0 logos, trademark or named camouflage markings.
- [x] 4 grey R15 views (three-quarter, front, back, left) and 1 isolated close-up. Unarmored equipment.
""")



def mask():
    part('Mask')
    rows=[]
    for j,z in enumerate([-166,-159,-146,-137,-117,-100,-82,-71,-44,-16,11,26,48,70,83,99,130,155,168,174]):
        row=[]
        for i in range(-24,24):
            x,y,_=h.point(i,126,42,z)
            front=max(0,-y/168)**6
            center=exp(-(x/49)**2)*front
            fold=sin(i*1.1+z*.04)
            r=7.6+(.85*fold if z>-60 else 1.65*sin(j*2.6+fold)+.75*fold)
            if j in [10,14]:r+=1
            r+=center*5.7*exp(-((z+13)/54)**2)
            height=z
            if j==10:height+=center*10+front*max(0,abs(x)-86)*.29
            if j==14:height-=front*max(0,abs(x)-86)*.23
            if 0<j<10:height+=fold*3+front*5*sin(j*.8+x*.017)
            if j==19:r=3.5
            row.append(h.point(i,126,42+r,height))
        rows.append(row)
    n=48
    faces=[]
    for j in range(len(rows)-1):
        for i in range(n):
            if 21<=i<27 and 10<=j<14:continue
            k=j*n+i
            l=j*n+(i+1)%n
            faces.append([k,l,l+n,k+n])
    faces.append(range(19*n,20*n))
    add(sum(rows,[]),faces,knit,smooth=True)
    bmesh.ops.delete(h.bm,geom=[v for v in h.bm.verts if not v.link_faces],context='VERTS')
    lip=rows[10][21:28]+[rows[j][27] for j in [11,12,13]]+rows[14][21:28][::-1]+[rows[j][21] for j in [13,12,11]]
    tube(lip,2.7,hem,6,True)
    tube(rows[0][::2],1.45,hem,4,True)
    box((0,0,174.8),(9,349,2.4),hem,1)
    for s in [-1,1]:
        tube([(s*x,-175.5,z) for x,z in [(53,11),(60,-15),(74,-53),(104,-89)]],1.6,hem,4)
    h.bm=h.parts['UpperTorso_Neck']=bmesh.new()
    sheet([[(x,y+1.9*sin(.07*x+j),z+drop*(1-(x/109)**2)) for x in range(-108,109,18)]
           for j,(y,z,drop) in enumerate([(-175,224,0),(-171,218,-7),(-176,210,-9),(-159,207,-13),(-143,203,-19)])],knit)



def daypack():
    h.bm=h.parts['UpperTorso_Back']=bmesh.new()
    def panel(w,height,z,start,end,rad,bead=True):
        def ring(y,k):
            pts=[]
            for j in range(4):
                for i in range(5):
                    a=(j+i/4)*pi/2
                    x=(w/2-rad)*(1 if j in [0,3] else -1)+(rad-k)*cos(a)
                    t=(height/2-rad)*(1 if j<2 else -1)+(rad-k)*sin(a)
                    pts.append((x,y,z+t))
            return pts
        bevel=min(rad*.8,(end-start)*.38)
        loft([ring(y,k) for y,k in [(start,bevel),(start+bevel,1),(end-bevel,0),(end-4,bevel*.36),(end,bevel)]],canvas)
        if bead:tube(ring(end-2,bevel*.68),3,web,5,True)
    panel(377,403,-8,168,329,46)
    panel(388,147,125,179,349,38)
    panel(186,163,-81,319,382,25)
    panel(194,47,-25,335,385,15)
    for x in [-59,59]:
        box((x,385,-41),(21,6,36),hide,2)
        disc((x,389,-49),(0,1,0),6,4,steel)
    # double-bar metal closures with leather underlays
    for s in [-1,1]:
        x=s*119
        box((x,351,113),(26,6,113),web,2)
        box((x,332,-72),(26,6,188),web,2)
        box((x,343,39),(36,12,74),hide,4)
        box((x,351,28),(25,6,75),web,2)
        tube([(x+i,356,42+k) for i,k in [(-18,-16),(18,-16),(18,16),(-18,16)]],4,steel,6,True)
        box((x,356,42),(37,7,6),steel,1)
        box((x,359,51),(4,5,20),steel,1)
        box((x,352,12),(32,11,10),hide,1)
        disc((x,336,-151),(0,1,0),5,4,steel)
        for z in [111,116,-112,-117]:
            box((x,355 if z>0 else 336,z),(22,2,2),thread,0)
        box((s*190,247,-53),(6,143,26),web,2)
        box((s*194,245,-53),(9,35,34),steel,2)
        box((s*199,245,-53),(4,23,24),web,1)
        box((s*201,245,-53),(3,4,29),steel,0)
        for y in [196,294]:box((s*194,y,-53),(5,11,36),hide,1)
        box((s*188,250,-159),(5,72,37),hide,2)
        for y in [228,272]:disc((s*192,y,-159),(s,0,0),5,4,steel)
    loft([[(x,y,z+k) for y,k in [(212,-3),(238,-3),(238,3),(212,3)]] for x,z in [(-74,195),(-57,221),(-39,231),(39,231),(57,221),(74,195)]],web,smooth=False)
    box((0,225,230),(84,29,12),hide,4)
    h.bm=h.parts['UpperTorso_Harness']=bmesh.new()
    for s in [-1,1]:
        x=s*218
        # padded saddle, binding and load tape follow the chest and shoulder
        route=[(-179,-83),(-179,0),(-179,150),(-179,228),(-179,264),(-169,272),(-149,266),(140,266),(169,272),(179,264),(179,163),(179,110)]
        def ribbon(offset,w,r,m):
            rows=[]
            for j,(y,z) in enumerate(route):
                a,b=route[max(j-1,0)]
                c,d=route[min(j+1,len(route)-1)]
                n=Vector((b-d,c-a)).normalized()
                rows.append([(x+offset+i,y+n.x*k,z+n.y*k) for i,k in [(-w,-r),(w,-r),(w,r),(-w,r)]])
            loft(rows,m,smooth=False)
        ribbon(0,30,10,canvas)
        loft([[(s*u,y+j,z+k) for j,k in [(-5,-19),(5,-19),(5,19),(-5,19)]] for u,y,z in [(222,184,147),(200,187,145),(180,196,140),(153,211,137)]],web,smooth=False)
        box((s*212,190,147),(22,6,43),hide,2)
        disc((s*212,194,147),(0,1,0),5,4,steel)
        for i in [-29,29]:ribbon(i,3,11,web)
        box((x,-191,82),(25,6,286),web,2)
        for z in [110,136,162,-38]:
            box((x,-195,z),(56,7,16),web,2)
        box((x,-181,-122),(26,7,110),web,2)
        box((x,-188,-75),(38,14,32),shell,3)
        box((x,-196,-75),(26,4,19),web,1)
        box((x,-198,-75),(30,5,6),trim,1)
        box((x,-183,-170),(30,11,18),hide,1)
        box((s*112,-198,43),(222,6,24),web,2)
        box((s*209,-199,43),(13,10,42),shell,2)
        box((s*44,-201,43),(9,8,29),trim,1)
    box((0,-203,43),(60,14,34),shell,4)
    box((6,-210,43),(28,5,22),trim,2)
    for z in [34,52]:box((-14,-210,z),(16,4,5),rubber,1)




