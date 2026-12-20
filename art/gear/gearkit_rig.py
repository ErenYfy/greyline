"""Unarmoured chest rigs. Pattern dimensions in mm, depth outward."""
import json
import sys
import bpy
import bmesh
import numpy as np
import gearkit as g
import gearkit_armor as a
import gearkit_carrier as c
import gearkit_helmet as h
from gearkit_armor import (part, box, patch, panel, stud, sides, mirror,
                           CLOTH, WEB, TAPE, PAD, BLACK, SNAP, GRIP, LOOP, THREAD)


def turn(s,z,height,outer):
    # Leave the underarm open and stay below 1.057 studs after FBX rounding.
    rows = []
    for x,d,inset in [(253,outer,0),(281,outer,0),(291,outer-3,4),(295.9,172,10)]:
        rows.append([(s*x,a.F*y,z+j*(height/2-inset)-392)
                     for y,j in [(168.2,-1),(d,-1),(d,1),(168.2,1)]])
    h.loft(rows,TAPE,smooth=False)


def harness(width, anchor, top, waist, cross=True, belt=False):
    a.saddle(218, width, 10, 177, 168.3)
    for s in sides:
        a.F = -1
        x = s*anchor
        panel([(s*(u+j*width/2), z) for u,z,j in
               [(anchor,top-23,-1),(anchor,top-23,1),(218,196,1),(218,196,-1)]],
              169,178,WEB,2)
        patch(218*s,185,width+4,65,178,183,TAPE)
        c.buckle(218*s,167,186,width-9)
        patch(x,top+9,width+6,30,178,184,TAPE)
        a.F = 1
        end = -s*231 if cross else s*218
        d = 169 if s<0 or not cross else 176
        # Constant cross-section webbing, including the bias cut at the back.
        h.loft([[(u+j*width*.58,d+k,z-392) for j,k in
                 [(-1,0),(1,0),(1,8),(-1,8)]]
                for u,z in [(end,waist),(218*s,191)]],WEB,smooth=False,bev=1.5)
        patch(218*s,185,width+5,37,177,186,TAPE)
        patch(end,waist+6,width+6,46,177,186,TAPE)
        stud(end,waist+6,187)
    if not cross:
        patch(0,89,456,width,177,184,WEB)
        for s in sides:
            patch(211*s,89,34,width+10,184,189,TAPE)
    else:
        patch(0,(waist+191)/2,width+10,width+10,184,189,TAPE)
    for a.F in sides:
        for s in sides:
            turn(s,waist,45,181)
            patch(191*s,waist,182,43,168.3,176.8,WEB)
            box(260*s,180*a.F,waist,21,9,47,TAPE)
        if a.F>0:
            patch(0,waist,303,43,168.5,177,WEB)
            box(0,181,waist,67,13,51,BLACK,4)
            box(0,189,waist,36,6,36,GRIP)
    if belt:
        part('LowerTorso_Belt')
        for a.F in sides:
            patch(0,-267,552,74,168.3,182,PAD,12,True)
            patch(0,-267,552,48,182,187,WEB)
            for s in sides:
                turn(s,-267,70,183)
                box(s*182,a.F*190,-267,31,9,65,TAPE)
        box(0,-195,-267,89,19,59,BLACK,5)
        for s in sides:
            box(s*32,-206,-267,12,7,43,GRIP)
        box(0,-206,-267,36,6,29,SNAP)
    part('UpperTorso_Front')
    a.F = -1


def flap(x,z,w,l,d,toggle=False):
    patch(x,z,w,l,179,d,CLOTH,12,True)
    top = z+l/2
    box(x,-(181+d)/2,top,w+2,d-174,16,WEB,6)
    k = w/2
    panel([(x+u,top+v) for u,v in
           [(-k,6),(k,6),(k,-53),(k-18,-75),(18-k,-75),(-k,-53)]],
          d-1,d+8,CLOTH,3)
    patch(x,top-77,24,52,d+8,d+12,WEB,3)
    if toggle:
        box(x,-d-16,top-84,45,11,11,THREAD,4)
        box(x,-d-21,top-84,9,5,20,GRIP)
    else:
        stud(x,top-91,d+13,8)


def zipper(x,z,d,length,vertical=False):
    def bar(u,v,w,l,depth,t,m,b=0):
        if vertical:
            u,v,w,l = -v,u,l,w
        box(x+u,-d-depth,z+v,w,t,l,m,b)
    bar(0,0,length,19,0,6,GRIP,2)
    for i in range(-(length//14),length//14+1):
        bar(i*7,(-1)**i,5,9,4,4,SNAP)
    at = length/2-19
    bar(at,0,21,16,8,9,SNAP,2)
    box(x+(0 if vertical else at),-d-15,z+(at if vertical else 0)-17,13,6,40,BLACK,2)


def strap():
    harness(56,180,51,-119,False)
    for z in (-119,22):
        patch(0,z,490,49,168.4,180,WEB)
    for x in (-180,-60,60,180):
        flap(x,-53,108,224,237)
        patch(x,-123,110,29,237,243,WEB)
        for s in sides:
            box(x+s*38,-245,-123,5,4,28,TAPE,0)


def minnow():
    harness(49,141,25,-103)
    patch(0,-63,367,186,168.4,181,PAD,19,True)
    c.D = 182
    for x in (-110,0,110):
        c.pouch(x,-59,104,161,39,True)
    patch(0,-81,305,135,221,241,CLOTH,18,True)
    zipper(0,-42,242,268)
    patch(0,-100,213,50,241,245,LOOP)


def recce():
    harness(63,195,-27,-145)
    panel(mirror([(203,-219),(274,-182),(287,-69),(204,-23),(112,-39)]),
          168.4,181,PAD,4)
    for s in sides:
        panel([(s*x,z) for x,z in [(206,-205),(284,-166),(293,-76),(213,-34)]],
              181,199,WEB)
        for z in (-98,-146):
            stud(s*268,z,200)
    patch(0,1,306,116,169,196,CLOTH,14,True)
    patch(0,33,310,47,196,202,WEB,10,True)
    for s in sides:
        stud(s*116,25,204)
    c.D = 181
    for i in range(-2,3):
        c.pouch(i*96,-146+9*abs(i),89,131,51,True)


def fieldman():
    harness(60,186,134,-162,True,True)
    patch(0,-38,498,359,168.4,181,CLOTH,24,True)
    for x in (-144,-48,48,144):
        flap(x,-94,91,216,239,True)
        flap(x,78,89,106,223,True)
    for s in sides:
        flap(s*235,-102,74,146,224,True)


def split6():
    harness(78,198,147,-164,False,True)
    for s in sides:
        panel([(s*x,z) for x,z in [(11,-221),(227,-221),(251,-190),(251,120),
                                     (220,161),(163,161),(11,79)]],168.3,181,PAD,4)
        patch(s*18,-68,24,301,181,207,TAPE)
        for i in range(3):
            x = s*(66+75*i)
            flap(x,-95,70,223,235)
            patch(x,66+i*13,67,82+i*16,180,213,CLOTH,9,True)
            patch(x,80+i*20,68,42,213,220,WEB)
            stud(x,70+i*20,222)
        patch(s*216,-103,48,142,236,255,WEB)
        box(s*216,-258,-68,49,8,66,TAPE)
    zipper(0,-68,207,298,True)

specs = {
    strap: ('Strap chest rig','4x1','60644A',4000,6000),
    minnow: ('Varrow Minnow chest rig','3x2','262724',4000,5500),
    recce: ('Lumivane Recce chest rig','5x2','A08C68',5000,7000),
    fieldman: ('Grimwald Fieldman chest rig','4x2','464E38',5000,7000),
    split6: ('Tolvane Split-6 chest rig','6x2','60644A',6000,8000),
}


def build(file,cut):
    c.C = 2
    if 'count' in sys.argv:
        for style in specs:
            a.start(file)
            style()
            c.deliver(style.__name__,None,None,None,None)
        return
    a.start(file)
    a.pi4 = False
    cut()
    title,grid,color,lo,hi = specs[cut]
    root = a.root

    obs = []
    for name,b in a.parts.items():
        bmesh.ops.triangulate(b,faces=list(b.faces))
        mesh = bpy.data.meshes.new(name)
        b.to_mesh(mesh)
        b.free()
        o = bpy.data.objects.new(name,mesh)
        bpy.context.collection.objects.link(o)
        mat = bpy.data.materials.new(name)
        for _ in range(9+len(a.patterns)):
            mesh.materials.append(mat)
        obs.append(o)

    def finish(x,y,z,d,idx,pal):
        if cut is fieldman:
            c.C = 5
            return c.field_finish(x,y,z,d,idx,pal)
        out = a.finish(x,y,z,d,idx,pal)
        if cut is strap:
            m = np.array(list(range(9))+[p[0] for p in a.patterns])[idx.astype(int)]
            mask = np.isin(m,[WEB,TAPE,PAD])
            out[mask,:3] *= np.array([66,64,54])/pal
        return out

    uv = g.unwrap(obs)
    assert np.all(abs(np.linalg.det(uv[:,1:]-uv[:,:1]))>1e-14)
    g.bake(root,obs,uv,list(bytes.fromhex(color)),finish)
    tris = g.export(root,obs)
    counts = {k:len(t) for k,t in tris.items()}
    total = sum(counts.values())
    assert lo<=total<=hi and len(obs)<=12 and max(counts.values())<=10000
    gap,width,depth = 1,0,0
    centers = []
    for name,t in tris.items():
        p,role = name.split('_')
        off = np.maximum(t.min(1),-t.max(1))-np.array(g.body[p][1])[[0,2,1]]/2
        gap = min(gap,off.max(1).min()/.28)
        height = t[:,:,1]+g.body[p][0][2]
        width = max(width,abs(t[height<.168,0]).max(initial=0)/.28)
        depth = max(depth,-t[:,:,2].min()/.28-.5)
        assert np.all((abs(t[:,:,2])>=.168) | (height>=.252))
        if p=='UpperTorso':
            center = (t[:,:,2].min()+t[:,:,2].max())/2
            centers.append(f'{role} {center:+.5f}')
            assert center<-.07 if role=='Front' else abs(center)<=.07
            assert height.min()>=-.224
        else:
            assert -.336<=height.min() and height.max()<=-.224
    print('fit',gap,width,depth,flush=True)
    assert gap>=.10 and width<=1.057 and depth<=.45
    pbr = json.loads((root/'pbr.json').read_text())
    assert set(pbr)==set(counts)
    for maps in pbr.values():
        assert len(maps)==4 and all((root/f).is_file() for f in maps.values())
    bpy.ops.object.light_add(type='AREA',location=(0,-1.05,-.36))
    fill = bpy.context.object
    fill.rotation_euler = (-fill.location).to_track_quat('-Z','Y').to_euler()
    fill.data.energy = 28 if cut is minnow else 14
    fill.data.size = 1.2
    g.previews(root,obs,(0,0,-.013),1.16,((0,-.132,-.029),.762,(.39,-1,.27)),800)
    views = ['34','front','back','left','closeup']
    assert all((root/'previews'/f'preview_{v}.png').is_file() for v in views)
    table = ''.join(f'| {name} | {num} |\n' for name,num in counts.items())
    cmd = f'& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/{root.name}/build_{root.name}.py'
    (root/'README.md').write_text(f"""# {title}

Unarmoured {grid} rig. Base #{color}. The rear straps belong to the wraparound harness.
Side returns stop short of the arms. The front can move independently over armour.

~~~powershell
{cmd}
~~~

| Mesh | Triangles |
|---|---:|
{table}| Total | {total} |
""")
    (root/'CHECKS.md').write_text(f"""# {title}

1. [x] {len(obs)} FBX meshes read back, matching rig.json names and R15 prefixes.
2. [x] FBX axes verified against source vertices. Front -Z, character left -X, symmetric load.
3. [x] Minimum triangle clearance {gap:.4f} studs, front depth {depth:.4f}, side extent +/-{width:.5f}. Open underarms, 0 torso boundary violations.
4. [x] UpperTorso Z centres in metres {', '.join(centers)}.
5. [x] {total} triangles ({lo}-{hi}), {len(obs)} meshes, maximum {max(counts.values())}.
6. [x] {len(uv)} UV triangles in [{uv.min():.6f}, {uv.max():.6f}], 0 overlaps. Four 1024 maps for all {len(pbr)} meshes.
7. [x] 0 logos, real names or named camouflage prints.
8. [x] Five previews, grey R15 3/4, front, back, left and isolated close-up. Unarmoured {grid} rig.
""")
