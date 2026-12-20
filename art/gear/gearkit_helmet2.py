"""Second helmet set. Coordinates in mm from the Head centre."""
from pathlib import Path
from math import sin, cos, pi
import bpy
import bmesh
import numpy as np
import gearkit as g
import gearkit_helmet as h
from gearkit_helmet import box, loft, rope, bolt, disc, part, point


def ring(c, w, z, step=1):
    return [point(i,c,w-c,z) for i in range(0,48,step)]


def watch():
    part('Shell')
    # Turned cuff, gathered four-way crown
    loft([ring(c,w,z) for c,w,z in [
        (124,196,194),(124,196,92),(124,202,86),(122,209,90),
        (120,210,157),(119,205,163),(119,204,182),(117,201,198),
        (107,188,213),(84,164,225),(50,125,236),(16,69,244),(4,18,240)]],0)
    loft([ring(122,w,z) for w,z in [(206,90),(214,94),(216,101),
          (215,150),(212,157),(206,160)]],1,True)


def boonie():
    part('Shell')
    def band(w,z):
        return ring(125,w,z,2)
    loft([band(w,z) for w,z in [(199,194),(198,102),(207,100),(206,148),
        (202,185),(204,202),(198,210),(175,211)]],0)
    loft([band(w,z) for w,z in [(204,110),(211,111),(210,144),(204,144)]],1,True)
    for s in (-1,1):
        for y in (-70,70):
            disc((203*s,y,174),(s,0,0),12,6,5,8)
            disc((207*s,y,174),(s,0,0),8,2,4,8)
        for k in (-95,0,95):
            box((212*s,k,128),(6,11,35),2,0)
            box((k,212*s,128),(11,6,35),2,0)
        rope([(s*x,y,z) for x,y,z in [(209,-36,105),(205,-61,18),
              (207,-131,-64),(190,-186,-93),(137,-211,-119),
              (11,-210,-143),(4,-210,-146)]],4,3,n=5)
    box((0,-210,-143),(36,20,23),4,3)
    part('Brim')
    def hem(t,d):
        row=[]
        for i,(x,y,z) in enumerate(ring(125-87*t,201+108*t,110,2)):
            a=i*pi/12
            row.append((x,y,z+d+t*(-24-11*cos(2*a)+21*cos(a)+11*sin(3*a+.7)+7*sin(5*a))))
        return row
    loft([hem(t,d) for t,d in [(0,0),(.6,-3),(1,0),(1,7),(.6,5),(0,9)]],0,True)
    loft([hem(t,d) for t,d in [(.96,-1),(1.01,-1),(1.01,8),(.96,8)]],2,True)


def finish(x,y,z,d,idx,pal):
    out=h.finish(x,y,z,d,idx,pal)
    z=z-392
    if item=='helmet_beanie':
        a=np.arctan2(x,-y)
        # Follow the rounded square around the cuff, taper to the gather.
        phase=104*a
        rib=np.cos(phase)
        yarn=np.sin(1.05*z+2.6*abs(np.sin(phase/2)))
        seam=np.exp(-180*np.sin(2*a+.72)**2)*(z>161)
        out[:,:3]+=(10*rib+5*yarn-16*seam)[:,None]
        out[:,3]+=20*np.sin(phase)
        out[:,4]+=11*yarn
    if item=='helmet_fieldcap':
        fabric=idx==0
        def waves(a,b):
            return np.sin(a+np.sin(b*1.6))+.6*np.cos(1.7*b+a)+.32*np.sin(3*b-1.6*a)+.17*np.sin(6*b+3*a)
        u=x+.57*y+9*np.sin(z/14+x/29)
        v=z-.86*y+.12*x+6*np.sin(x/17-y/26)
        field=waves(u/47,v/26)+.12*waves(u/10,v/8)
        brown=waves(v/33,-u/52)
        dye=np.array([[70,78,56],[114,119,77],[86,65,44],[31,34,26]])[np.select([field<-.97,brown>.74,field>.23],[3,2,1],0)]
        out[fabric,:3]+=dye[fabric]-[70,78,56]
        radius=np.hypot(np.maximum(abs(x)-116,0),np.maximum(abs(y)-116,0))
        stitches=fabric&(radius>100)&(radius%13<2)&((x+y)%8<6)
        out[stitches,:3]+=25
        out[stitches,4]-=18
    return out


def slots():
    def temporary(mesh):
        m=bpy.data.meshes.new('Tool')
        for i in range(12):m.materials.append(bpy.data.materials.new('Temporary'))
        mesh.to_mesh(m)
        mesh.free()
        o=bpy.data.objects.new('Tool',m)
        bpy.context.collection.objects.link(o)
        return o
    shell_obj=temporary(h.bm)
    h.bm=bmesh.new()
    for y in (-83,0,83):
        loft([[(x,y+34*cos(j*pi/6),144+17*sin(j*pi/6))
               for j in range(12)] for x in (-235,235)],2)
    for x in (-98,-36,36,98):
        for y in (-72,72):
            loft([[(x+18*cos(j*pi/6),y+53*sin(j*pi/6),z)
                   for j in range(12)] for z in (175,265)],2)
    for x in (-99,99):
        loft([[(x+32*cos(j*pi/6),y,139+13*sin(j*pi/6))
               for j in range(12)] for y in (-235,235)],2)
    drill=temporary(h.bm)
    mod=shell_obj.modifiers.new('Drainage','BOOLEAN')
    mod.object=drill
    mod.operation='DIFFERENCE'
    mod.solver='EXACT'
    h.bm=bmesh.new()
    h.bm.from_object(shell_obj,bpy.context.evaluated_depsgraph_get())
    bmesh.ops.remove_doubles(h.bm,verts=list(h.bm.verts),dist=.00015)
    bmesh.ops.dissolve_degenerate(h.bm,edges=list(h.bm.edges),dist=.0001)
    # Keep slot wall normals out of the surrounding long shell triangles.
    for face in h.bm.faces:
        if face.material_index==2:
            face.smooth=False
    h.parts['Head_Shell']=h.bm
    for o in (drill,shell_obj):
        bpy.data.objects.remove(o,do_unlink=True)


def helmet(tide,hc4,halo):
    part('Shell')
    w=h.W
    def rim(c,width,d):
        row=[]
        for i in range(48):
            k=min(i,48-i)
            levels=([98,96,44,40,30,-61,-78] if tide else
                    [112,112,71,-48,-72,-83,-84] if hc4 else
                    [117,110,86,24,-65,-92,-99])
            z=np.interp(k,[0,4,8,10,14,18,24],levels)
            row.append(point(i,c,width-c,z+d))
        return row
    crown=([(119,199,168),(118,197,192),(110,186,202),(83,148,210),(24,75,215)] if tide else
           [(110,218,156),(101,215,194),(92,207,206),(80,189,220),
            (61,156,233),(34,113,244),(10,56,250)] if halo else
           [(123,218,170),(120,216,198),(110,205,217),(100,181,231),(50,120,239)])
    loft([ring(126,193,194),rim(126,193,4),rim(124 if tide else 111,w,3),
          rim(124 if tide else 111,w,19)]
         +[ring(*p) for p in crown],0)
    if tide:
        slots()
    loft([rim(126,192,0),rim(124 if tide else 111,w+2,0),
          rim(124 if tide else 111,w+2,12),rim(126,192,12)],4,True,False)
    if not halo:
        h.rails()
    h.high=True
    h.harness()
    if not tide:
        mask(hc4)


def mask(armour):
    part('Shield' if armour else 'Visor')
    # Sweep the section from temple to temple. The lower corners rise
    # toward the pivots so the plate can swing past the shoulder.
    def sweep(section,mat,smooth=True):
        rows=[]
        for i in range(-12,13):
            row=[]
            for z,w in section:
                x,y,_=point(i,112 if armour else 92,w-(112 if armour else 92),0)
                k=abs(i)/12
                y*=1.11 if armour else 1.08
                lift=(max(0,k-.56)/.44)**2
                row.append((x,y,z+(56-z)*lift*.80-(0 if armour else .22*z*k*k)))
            rows.append(row)
        loft(rows,mat,smooth=smooth)
    if armour:
        sweep([(91,226),(91,238),(-22,238),(-22,226)],7)
        sweep([(88,223),(88,242),(99,245),(114,240),(114,224)],6,False)
        sweep([(-12,222),(-12,243),(-24,244),(-133,234),
               (-150,226),(-150,214),(-125,218)],0,False)
        sweep([(-10,241),(-10,246),(-24,246),(-24,241)],4,False)
        sweep([(-137,218),(-137,235),(-153,230),(-153,214)],4,False)
        for s in (-1,1):
            for x in (74,104):
                bolt((s*x,-269,-34),(0,-1,0),6)
            # Forged cheek arm and concentric pivot boss
            profile=[(-157,109),(-61,105),(-23,84),(-21,45),
                     (-67,-12),(-154,-97)]
            loft([[(s*x,y,z) for y,z in profile] for x in (222,239)],6,False,False,3)
            for x,r,d,m in [(228,47,12,4),(237,39,9,5),(242,29,5,6)]:
                disc((s*x,-65,60),(s,0,0),r,d,m,20)
            bolt((s*244,-65,60),(s,0,0),15)
            for z in (80,-40):
                bolt((s*240,-129,z),(s,0,0),9)
    else:
        section=[(119,224),(96,234),(57,244),(15,249),(-36,248),
                 (-83,241),(-124,231),(-152,219)]
        sweep(section+[(z,w-7) for z,w in reversed(section)],7)
        sweep([(112,213),(124,217),(125,228),(113,232),(108,223)],4)
        sweep([(-143,209),(-143,226),(-155,224),(-162,216),(-160,205)],4)
        for s in (-1,1):
            disc((s*224,9,33),(s,0,0),43,23,2,20)
            disc((s*238,9,33),(s,0,0),30,11,6,16)
            bolt((s*244,9,33),(s,0,0),12)


def build(file,color,grade,budget,title,surface):
    global item
    root=Path(file).resolve().parent
    item=root.name
    soft=item in ('helmet_fieldcap','helmet_beanie')
    hc4=item=='helmet_hc4_shield'
    halo=item=='helmet_halo_visor'
    tide=item=='helmet_tidewater'
    bpy.ops.wm.read_factory_settings(use_empty=True)
    h.parts=parts={}
    h.base,h.tape,h.edge,h.web,h.black,h.metal,h.alloy,h.glass=range(8)
    h.vent=h.loopmat=-1
    h.alpha=alpha=.55 if hc4 else .60 if halo else 0
    h.high=tide
    h.cap=h.bulk=False
    h.arc=True
    h.W=199 if tide else 218
    pal=[]
    def mat(col,r=.68,m=0,f=0,k=1):
        pal.append([i*k for i in bytes.fromhex(col)]+[r,m,f])
    mat(color,.85 if soft else .63,0,int(soft))
    mat(color,.84,0,1,.8 if item=='helmet_fieldcap' else 1.12)
    mat(color,.82 if soft else .64,0,int(soft),.69)
    mat('424036',.82,0,1)
    mat('18191B')
    mat('646769',.38,.85)
    mat('282B30',.43,.68)
    mat('101721' if halo else '282C28',.1)
    if soft:
        (boonie if item=='helmet_fieldcap' else watch)()
    else:
        helmet(tide,hc4,halo)
    obs=[]
    for name,b in parts.items():
        bmesh.ops.triangulate(b,faces=list(b.faces))
        if tide:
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
    if alpha:h.alpha_map(root,obs)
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
    assert bound.min()>=22.4
    assert budget[0]<=total<=budget[1] and len(obs)<=12 and max(counts.values())<=10000
    torso=np.maximum(t.min(1)-[280,-168,140],[-280,-616,-140]-t.max(1)).max(1).min()
    assert torso>0,torso
    info=f'Set Head_{"Shield" if hc4 else "Visor"} SurfaceAppearance AlphaMode to Transparency. Glazing alpha {alpha}, opaque hardware.' if alpha else ''
    centre=.475 if item=='helmet_beanie' else .415
    scale=.91 if item=='helmet_fieldcap' else .74
    g.previews(root,obs,(0,0,centre),scale,((0,-.015,.55 if item=='helmet_beanie' else .45),scale-.065,(.85,-1,.74)))
    rows=''.join(f'| {k} | {v} |\n' for k,v in counts.items())
    (root/'README.md').write_text(f"""# {title}

Class {grade}, Head attachment. Base colour #{color}.\n\n{surface[0].upper()+surface[1:]}.{' ' + info if info else ''}\n\nFrom the repository root in PowerShell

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
- [x] 0 penetrating triangles. Supporting planes against the rounded head give at least {bound.min():.2f} mm ({bound.min()/280:.4f} studs) clearance, minimum 0.08 studs. Torso gap {torso:.2f} mm. Crown rise {t[:,:,1].max()-168:.1f} mm.
- [x] 0 torso meshes. Torso layer, width and front/back offsets inapplicable.
- [x] {total} triangles in {budget[0]}-{budget[1]}, {len(obs)}/12 meshes, largest {max(counts.values())}/10000.
- [x] One UV set, range {uv.min():.6f} to {uv.max():.6f}, 0 overlapping triangle pairs across all meshes. Four 1024 x 1024 maps shared by {len(obs)} entries in pbr.json.
- [x] 0 logos, trademarks or named prints. Procedural finishes only.
- [x] 4 grey R15 fit views and 1 isolated close-up. Class {grade} design uses {surface}.
""")
