"""Helmet accessories. Geometry in mm around Head, +Y aft, +Z up."""
import json
from math import sin, cos, pi, radians
import bpy
import bmesh
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
import gearkit as g
import gearkit_helmet as h
from gearkit_helmet import box, disc, loft, part, rope
from gearkit_kit import ballistic

SLOTS = {
    'Shroud': ((0,.432,-.672), (.35,.25,.12)),
    'NVG': ((0,.57,-.75), (.6,.35,.45)),
    'Counterweight': ((0,.33,.69), (.45,.35,.2)),
}
BODY, EDGE, RUBBER, ALLOY, PIN, DARK, GLASS, COAT, CLOTH, BIND, LOOP, THREAD = range(12)
COLORS = ['222426','343739','121416','303438','63686a','090b0d',
          '318764','093f31','856c4d','71583d','594630','b09a73']
F = (0,-1,0)
B = (0,1,0)


def screw(x,y,z,r=4,axis=F):
    disc((x,y,z),axis,r,2.4,PIN,9)
    disc((x,y+axis[1]*1.3,z),axis,r*.51,.5,DARK,6)


def plate():
    part('Shroud')
    outline = [(-48,99),(-47,110),(-23,143),(-14,160),(14,160),(23,143),
               (47,110),(48,99),(44,96),(31,96),(23,100),(-23,100),(-31,96),(-44,96)]
    loft([[(x,y,z) for x,z in outline] for y in (-232.001,-239)], BODY, smooth=False, bev=1.3)
    box((0,-240,125),(57,5,50),EDGE,2)
    box((0,-243,125),(43,3,41),DARK,1)
    box((0,-245,124),(32,2,27),ALLOY,.8)
    for s in (-1,1):
        # Outboard seats support the yoke when the optics are stowed.
        box((s*27,-237,154.78),(26,9.998,20),BODY,1.4)
        # Undercut lips at the mouth of the receiver
        loft([[(s*x,y,z) for x,y in [(19,-241),(27,-241),(27,-256),(14,-256),(14,-252),(19,-249)]]
              for z in (105,145)],BODY,smooth=False,bev=.8)
        disc((s*37,-240,105),F,8,3,EDGE,16)
        screw(s*37,-242,105,5.6)
        for z in (111,139):
            disc((s*21,-256.4,z),F,2.4,1,DARK,6)
        box((s*10,-245.999,124),(3,4,19),PIN,.4)
    for z in (104,146):
        box((0,-247,z),(43,12,7),BODY,1)
    box((0,-252,104),(21,6,5),ALLOY,.8)
    # Vacant third fixing recess
    disc((0,-240,154),F,5,3,EDGE,16)
    disc((0,-242,154),F,3.4,1.4,DARK,16)


def barrel(x,z,angle,quad,mono):
    # Axial profile from objective to ocular. Outer objectives toe out.
    n = 12 if quad else 20 if mono else 16
    def rings(profile,mat):
        rows=[]
        for t,r in profile:
            row=[]
            for j in range(n):
                u=2*pi*j/n
                a=r*cos(u)
                row.append((x+a*cos(angle)-t*sin(angle),-272+t*cos(angle)+a*sin(angle),z+r*sin(u)))
            rows.append(row)
        loft(rows,mat,smooth=False)
    r=17 if quad else 21
    rings([(-17,r-2),(-14,r),(20,r),(24,r-3)],BODY)
    rings([(-22,r-2),(-20,r-1),(-16,r-1)],ALLOY)
    rings([(-37,r-2),(-35,r),(-23,r),(-21,r-2)],RUBBER)
    rings([(-38,r-3),(-38,r-1),(-36,r-1)],EDGE)
    rings([(-38.1,r-4),(-37,r-3)],COAT)
    part('Lens')
    rings([(-39,4),(-38.3,r-6),(-37.7,r-5)],GLASS)
    part('Tubes')
    if angle:
        return
    rings([(23,r-4),(25,r-2),(32,r-2),(34,r-4)],EDGE)
    rings([(33,r-5),(38,r-5),(45,r+1),(48,r),(48,r-3),(42,r-5)],RUBBER)
    if mono:
        for i in range(14):
            a=2*pi*i/(14)
            disc((x+r*cos(a),-301,z+r*sin(a)),B,1.25,10,EDGE,6)
        for t in (26,30):
            rings([(t,r-2.6),(t+.5,r-1),(t+2,r-1)],RUBBER)


def goggles(quad,mono):
    part('Mount')
    box((0,-258,124),(25,20,24),ALLOY,2)
    disc((0,-269,128),(1,0,0),10,78,EDGE,12)
    for s in (-1,1):
        box((s*36,-244.8,137),(6,50.4,6),ALLOY,1)
        disc((s*40,-269,128),(s,0,0),6,4,PIN,8)
    box((0,-270,109),(21,17,36),ALLOY,2,-.25)
    box((0,-278,108),(12,5,23),RUBBER,1,-.25)
    box((0,-272,95),(26,32,10),EDGE,1.5)
    part('Tubes')
    if mono:
        # Right eye, J-shaped offset yoke and transverse locking thumbwheel
        profile=[(-9,100),(9,100),(9,75),(2,57),(-17,57),(-17,70),(-9,73)]
        loft([[(x,y,z) for x,z in profile] for y in (-263,-279)],ALLOY,smooth=False,bev=2)
        disc((-4,-271,66),(1,0,0),12,19,BODY,16)
        disc((7,-271,66),(1,0,0),9,7,PIN,12)
        box((-34,-269,84),(31,38,15),BODY,3)
        disc((-51,-269,78),B,10,39,BODY,14)
        disc((-51,-290,78),F,9,6,RUBBER,12)
        screw(-34,-289,87,3)
        barrel(-34,66,0,False,True)
    elif quad:
        box((0,-271,90),(102,22,12),BODY,2)
        box((0,-275,86),(29,30,21),EDGE,3)
        for s in (-1,1):
            box((s*39,-265,78),(43,30,18),BODY,3)
            barrel(23*s,62,0,True,False)
            barrel(55*s,62,.32*s,True,False)
    else:
        box((0,-270,90),(57,24,14),BODY,2)
        disc((0,-285,87),F,9,14,RUBBER,12)
        screw(0,-293,87)
        for s in (-1,1):
            box((s*32,-269,84),(20,28,21),BODY,3)
            disc((s*24,-273,90),F,10,32,EDGE,14)
            screw(s*24,-290,90,5)
            barrel(34*s,66,0,False,False)


def pouch():
    part('Pouch')
    box((0,218.001,92),(116,8,77),LOOP,3)
    box((0,235,91),(120,35,76),CLOTH,8,seg=3)
    box((0,253,92),(104,4,50),LOOP,2)
    # Bound flap curls over the top of the filled pouch.
    loft([[(x,y,z) for y,z in [(217,117),(217,124),(221,130),(228,133),(245,133),(255,130),(260,124),(260,116),(253,116),(249,124),(226,124),(223,117)]]
          for x in (-57,57)],CLOTH,smooth=False,bev=1.4)
    box((0,256,106),(117,9,48),CLOTH,4,seg=2)
    box((0,261,106),(83,3,26),LOOP,1)
    box((0,260,78),(24,5,26),BIND,2)
    for s in (-1,1):
        box((s*56,257,106),(6,9,45),BIND,2)
        box((s*58,235,88),(6,31,62),BIND,3,seg=2)
        box((s*55,248,69),(5,8,21),BIND,2)
    for z in (85,126):
        box((0,258,z),(113,7,6),BIND,2)
    box((0,248,58),(108,8,6),BIND,2)


def battery():
    part('Battery')
    box((0,218.001,83),(111,8,59),RUBBER,3)
    box((0,234,83),(108,31,54),BODY,4)
    box((0,249,83),(98,6,46),RUBBER,2)
    box((0,253,83),(96,6,44),EDGE,2)
    for s in (-1,1):
        disc((s*53,235,83),(s,0,0),16,16,RUBBER,10)
        disc((s*60,235,83),(s,0,0),13,5,EDGE,10)
        box((s*62,235,83),(1,5,15),DARK,.3)
        for z in (68,98):
            screw(s*41,257,z,3,B)
        box((s*25,256,83),(7,4,37),BODY,1)
    box((0,256,83),(33,4,25),BODY,2)
    box((0,258,83),(23,3,10),RUBBER,1)
    disc((-7,240,113),(0,0,1),8,12,ALLOY,10)
    path=[(-7,240,118),(-7,239,121)]
    for i in range(31):
        a=i*pi/5
        path.append((-7*cos(a),235-7*sin(a),123+.75*i))
    path.extend([(-7,229,147),(-7,223,148),(-7,216,148)])
    rope(path,2.32,RUBBER,n=6,axis=(0,0,1))
    disc((-7,217,148),B,3.3,5.99,ALLOY,6)

def finish(x,y,z,d,idx,pal):
    i=idx.astype(int)
    z=z-392
    rng=np.random.default_rng(42)
    noise=rng.normal(size=len(i))
    fabric=i>=CLOTH
    glass=i==GLASS
    rough=np.array([.54,.48,.7,.36,.33,.62,.09,.26,.81,.76,.87,.79])[i]
    metal=np.isin(i,[ALLOY,PIN])
    if slot=='Shroud':
        metal |= i<=EDGE
        rough[i<=EDGE]=.38
    u=x+.71*y
    v=z+.57*y
    weave=np.sin(u*6.5)*np.cos(v*6.5)+.6*np.sin((u-v)*5)
    grain=np.where(fabric,noise*4+weave*4,noise*1.6)
    grain[glass]=0
    rgb=pal[i]+grain[:,None]
    # Slightly blue upper hemisphere on the coated objective.
    rgb[glass]+=np.clip((z[glass]-58)/22,0,1)[:,None]*[15,31,42]
    # Curved reflection in each individual lens, with a darker perimeter.
    for cx,cz,r in lens_centres:
        u=(x-cx)/r
        v=(z-cz)/r
        mask=glass & (abs(u)<1.07) & (abs(v)<1.07)
        radius=u*u+v*v
        reflection=np.exp(-((v-.52+.27*u+.22*u*u)/.08)**2-((u+.32)/.54)**2)
        rgb[mask]*=np.clip(1.05-.65*radius[mask,None],.32,1)
        rgb[mask]+=reflection[mask,None]*[95,103,112]
    if fabric.any():
        horizontal=(np.minimum(abs(z-85),abs(z-126))<.75)&(abs(x)<54)&(x%3.8<2.6)
        vertical=(abs(abs(x)-55)<.8)&(z>85)&(z<126)&(z%3.8<2.6)
        seams=((horizontal|vertical)&(y>260))|((abs(abs(x)-9)<.75)&(y>261)&(z<83)&(z%3.8<2.6))
        rgb[seams]=pal[THREAD]+noise[seams,None]*4
    bump=np.where(fabric,10,2.6)
    nx=np.where(glass,0,bump*(noise+.85*weave))
    ny=np.where(glass,0,bump*(rng.normal(size=len(i))+.8*np.cos(u*6.5)*np.sin(v*6.5)))
    return np.c_[rgb,128+nx,128+ny,128+np.sqrt(np.maximum(0,127**2-nx**2-ny**2)),
                 255*rough+grain,255*metal]


def geometry():
    obs=[]
    for name,bm in h.parts.items():
        bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.000001)
        bmesh.ops.triangulate(bm,faces=list(bm.faces))
        m=bpy.data.meshes.new(name)
        bm.to_mesh(m)
        bm.free()
        o=bpy.data.objects.new(name,m)
        bpy.context.collection.objects.link(o)
        for j in range(len(COLORS)):
            m.materials.append(bpy.data.materials.new(str(j)))
        obs.append(o)
    return obs


def tree(o,transform):
    return BVHTree.FromPolygons([transform@v.co for v in o.data.vertices],
        [f.vertices[:] for f in o.data.polygons],all_triangles=True)


def neighbours(root,obs,up,nvg):
    """Check optional neighbouring builds at the brief's default mounts."""
    defaults={
        'LightLeft': (-.648,.27,-.18), 'LightRight': (.648,.27,-.18),
        'Strobe': (0,.672,.21), 'EarPro': (0,-.03,0),
        'Goggles': (0,.372,-.648), 'PatchFront': (0,.36,-.678),
        'PatchSide': (-.66,.36,.06), 'Cover': (0,.48,0),
    }
    subjects=[tree(o,m) for o in obs for m in ([Matrix.Identity(4),up] if nvg else [Matrix.Identity(4)])]
    tested=0
    def child(node,key):
        return next(e for e in node.elems if e.id==key)
    for path in sorted(root.parent.glob('hp_*/*.fbx')):
        info=path.with_name('rig.json')
        if not info.exists():
            continue
        rig=json.loads(info.read_text())
        if rig.get('slot') not in defaults:
            continue
        data,_=g.parse_fbx.parse(str(path))
        for key,angles in {rig['slot']:[0,0,0],**rig.get('slotRotationDegrees',{})}.items():
            x,y,z=defaults[key]
            rot=Matrix.Rotation(radians(angles[1]),3,'Z')@Matrix.Rotation(radians(angles[2]),3,'Y')
            delta=Vector((-x*.28,z*.28,.392+y*.28))
            for geo in child(data,b'Objects').elems:
                if geo.id!=b'Geometry':
                    continue
                xyz=np.array(child(geo,b'Vertices').props[0]).reshape(-1,3)[:,[0,2,1]]*[.28,-.28,.28]
                ix=np.array(child(geo,b'PolygonVertexIndex').props[0]).reshape(-1,3)
                ix[:,2]=~ix[:,2]
                nearby=BVHTree.FromPolygons([rot@(Vector(p)-Vector((0,0,.392)))+delta for p in xyz],
                                           ix,all_triangles=True)
                for subject in subjects:
                    assert not nearby.overlap(subject),(path.stem,key)
            tested+=1
    return tested

def build(root):
    global slot,lens_centres
    bpy.ops.wm.read_factory_settings(use_empty=True)
    item=root.name
    nvg='nvg' in item
    mono='mono' in item
    lens_centres=[(-34,66,16)] if mono else [(s*x,62,12) for s in (-1,1) for x in (23,67)] if 'quad' in item else [(-34,66,16),(34,66,16)]
    rear='battery' in item or 'counterweight' in item
    slot='NVG' if nvg else 'Counterweight' if rear else 'Shroud'
    mount,limit=SLOTS[slot]
    budget,N=(3000,1024) if nvg else (1500,512)
    h.parts={}
    colors=COLORS.copy()
    if nvg:
        goggles('quad' in item,mono)
        if mono:
            colors[BODY]='545a3e'
            colors[EDGE]='464b33'
    elif rear:
        (battery if 'battery' in item else pouch)()
    else:
        plate()
        if 'tn' in item:
            colors[:2]=['af956a','877150']
    obs=geometry()
    counts={o.name:len(o.data.polygons) for o in obs}
    total=sum(counts.values())
    print(item,counts,total,flush=True)
    assert total<=budget and len(obs)<=12
    # Separate any folded projections, then repack and retest every pair.
    for attempt in range(5):
        try:
            uv=g.unwrap(obs)
            break
        except AssertionError as err:
            frame=err.__traceback__.tb_next.tb_frame.f_locals
            if 'bad' not in frame or attempt==4:
                raise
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
    assert abs(np.linalg.det(uv[:,1:]-uv[:,:1])).min()>1e-12
    pal=np.array([list(bytes.fromhex(c)) for c in colors],float)
    g.bake(root,obs,uv,pal,finish,N)
    if nvg:
        h.alpha=.57
        h.alpha_map(root,obs)
    # Like the other modular parts, use the reference Head as the slot origin.
    offset=Vector((0,mount[2]*.28,mount[1]*.28))
    for o in obs:
        o.data.transform(Matrix.Translation(-offset))
    tris=g.export(root,obs)
    for o in obs:
        o.data.transform(Matrix.Translation(offset))
    rig=json.loads((root/'rig.json').read_text())
    pivot=np.array(mount)*.28
    rig.update(slot=slot,pivot=[0,0,0])
    (root/'rig.json').write_text(json.dumps(rig,indent=2)+'\n')
    xyz=np.concatenate(list(tris.values())).reshape(-1,3)/.28+mount
    size=np.ptp(xyz,axis=0)
    print('Size',size,flush=True)
    assert (size<=limit).all()
    gap=(xyz[:,2]*(1 if rear else -1)).min()-.6
    assert gap>0 and abs(xyz[:,0]).max()<1 and xyz[:,1].min()>-.6
    maps=json.loads((root/'pbr.json').read_text())
    assert set(maps)==set(counts)==set(rig['meshes'])
    for name,m in maps.items():
        assert name.startswith('Head_') and len(m)==4
        for path in m.values():
            assert (root/path).read_bytes()[16:24]==N.to_bytes(4,'big')*2
    helmet=ballistic(root,[])
    origin=Vector((0,pivot[2],.392+pivot[1]))
    up=Matrix.Translation(origin)@Matrix.Rotation(radians(-80),4,'X')@Matrix.Translation(-origin)
    if nvg:
        h.parts={}
        plate()
        adapter=geometry()
    else:
        adapter=[]
    seats=[]
    for angle,M in [(0,Matrix.Identity(4))]+([(80,up)] if nvg else []):
        for o in obs:
            t=tree(o,M)
            for shell in helmet+adapter:
                hits=t.overlap(tree(shell,Matrix.Identity(4)))
                if hits:
                    print('Contact',angle,o.name,shell.name,len(hits),flush=True)
                assert not hits
        # Measure contact in both directions, including flat bearing faces.
        nearest=1.
        for shell in adapter or helmet:
            fixed=tree(shell,Matrix.Identity(4))
            for o in obs:
                moving=tree(o,M)
                nearest=min(nearest,min(fixed.find_nearest(M@v.co)[3] for v in o.data.vertices),
                            min(moving.find_nearest(v.co)[3] for v in shell.data.vertices))
        print("seat mm",angle,nearest*1000,flush=True)
        assert nearest<.0001
        seats.append(f'{angle} degrees {nearest*1000:.3f} mm')
    for o in adapter:
        o.hide_render=True
        for j,mat in enumerate(o.data.materials):
            mat.use_nodes=True
            mat.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*((np.array(list(bytes.fromhex(COLORS[j])))/255)**2.2),1)
    tested=neighbours(root,obs,up,nvg)
    if nvg:
        lenses=tree(next(o for o in obs if o.name=='Head_Lens'),Matrix.Identity(4))
        for side in ([-1] if mono else [-1,1]):
            assert lenses.ray_cast((side*.032,-.4,.457),B)[0] is not None
    render(root,obs,helmet+adapter,up,rear,nvg)
    report(root,slot,counts,total,budget,size,limit,mount,gap,uv,N,mono,seats,tested)

def render(root,obs,helmet,up,rear,nvg):
    sc=bpy.context.scene
    sc.render.engine='CYCLES'
    sc.cycles.samples=4
    sc.cycles.use_denoising=True
    sc.cycles.max_bounces=4
    sc.render.resolution_x=sc.render.resolution_y=800
    sc.render.resolution_percentage=100
    sc.view_settings.exposure=-.65
    sc.world=bpy.data.worlds.new('Studio')
    sc.world.color=(.20,.225,.26)
    def aim(o,target):
        o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
    for pos,power,r in [((-.58,-.8,1.3),42,.72),((.8,-.4,.8),18,.55),((.2,1,1.3),52,.65)]:
        bpy.ops.object.light_add(type='AREA',location=pos)
        light=bpy.context.object
        light.data.energy=power
        light.data.shape='DISK'
        light.data.size=r
        aim(light,(0,0,.43))
    bpy.ops.object.camera_add()
    cam=sc.camera=bpy.context.object
    cam.data.type='ORTHO'
    (root/'previews').mkdir(exist_ok=True)
    def shot(name,direction,target=(0,0,.44),scale=.59):
        cam.location=Vector(target)+Vector(direction)*2
        aim(cam,target)
        cam.data.ortho_scale=scale
        sc.render.filepath=str(root/'previews'/f'preview_{name}.png')
        bpy.ops.render.render(write_still=True)
    sign=1 if rear else -1
    pts=np.array([v.co[:] for o in obs for v in o.data.vertices])
    center=(pts.min(0)+pts.max(0))/2
    shot('closeup',(.54,sign,.31),center,np.linalg.norm(np.ptp(pts,axis=0))*1.07)
    g.dummy()
    for o in helmet:
        o.hide_render=False
    shot('34',(.78,sign,.31),scale=.68)
    shot('front',F)
    shot('back',B)
    shot('left',(1,0,0),target=(0,-.045,.44),scale=.62)
    shot('helmet_ballistic',(.58,sign,.19),center,.36 if nvg else .29)
    if nvg:
        for o in obs:
            o.matrix_world=up
        shot('up',(.84,-1,.38),(0,-.08,.54),.58)

def report(root,slot,counts,total,budget,size,limit,mount,gap,uv,N,mono,seats,tested):
    item=root.name
    nvg=slot=='NVG'
    titles={
        'hp_shroud_bk':'Black anodised three-point receiver',
        'hp_shroud_tn':'Tan anodised three-point receiver',
        'hp_nvg_quad_bk':'Black panoramic goggles with outward-canted objectives',
        'hp_nvg_dual_bk':'Black binocular goggles with twin articulation pivots',
        'hp_nvg_mono_od':'Olive monocular with a right-eye J-arm',
        'hp_counterweight_cy':'Coyote hook-and-loop counterweight pouch',
        'hp_battery_bk':'Black battery box with coiled lead',
    }
    rows='\n'.join(f'| {name} | {count} |' for name,count in counts.items())
    lens=' Set Head_Lens to Transparency (alpha 0.57). Exported down. Rotate 80 degrees about local X to stow.' if nvg else ''
    (root/'README.md').write_text(f"""# {titles[item]}

From the repository root in PowerShell

```powershell
& "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/{item}/build_{item}.py
```

| Mesh | Triangles |
| --- | ---: |
{rows}
| Total | {total} |

Use the Head centre as the Model pivot (rig.pivot is zero).
Place that pivot on `{slot}` at {mount} studs. The default datum lies inside the existing
mount assembly. The contact face is offset to its exposed surface.
The preview uses the default mount on helmet_ballistic.
Use the four shared maps in pbr.json.{lens}
""")
    views=['34','front','back','left','closeup','helmet_ballistic']+(['up'] if nvg else [])
    for view in views:
        assert (root/'previews'/f'preview_{view}.png').stat().st_size>10000
    def fmt(a):
        return ' x '.join(f'{v:.4f}' for v in a)
    checks=[
        f'FBX readback matches rig.json Head entries and bounds ({len(counts)} total). Identity transforms, triangular faces.',
        'Front camera at Roblox -Z, left camera at -X. FBX positions verified against Blender vertices within 0.001 mm.',
        f'Entire mesh clears the Head box by at least {gap:.4f} studs along depth. Above the torso and inside the arm limits.',
        'No torso roles or armour layers. Torso centre thresholds and helmet shell thickness do not apply.',
        f'{total}/{budget} triangles, {len(counts)}/12 meshes, largest {max(counts.values())}/10000 triangles.',
        f'One shared UV set, range {uv.min():.6f} to {uv.max():.6f}. Zero overlapping pairs. Four {N} x {N} PNGs for every mesh in pbr.json.',
        f'{titles[item]}. Factory finish, no markings or insignia.',
        f'{len(views)} previews including grey R15 with helmet_ballistic, four directions, isolated finish and fitted detail. No armour class.',
        f'{slot} pivot {mount} studs relative to Head. FBX size {fmt(size)} studs within {fmt(limit)}.',
        f'{tested} available placements from run 2 tested at default mounts with zero triangle intersections.',
        f'Fitted at default mounts on helmet_ballistic. Seat distance to {"shroud" if nvg else "helmet"} within 0.1 mm ({", ".join(seats)}). No triangle intersections with the helmet or adjacent run 1 parts.',
    ]
    if nvg:
        checks.append(('Right eye only by monocular design.' if mono else 'Both eye positions covered in front projection.')+
                      ' Grey dummy eye targets assumed at +/-32 mm across and 65 mm above Head centre. Down pose seated on the receiver. At 80 degrees, zero triangle intersections with helmet or shroud.')
    (root/'CHECKS.md').write_text('# '+item+'\n\n'+''.join('- [x] '+c+'\n' for c in checks))

