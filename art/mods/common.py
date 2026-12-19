"""Shared millimetre mesh tools and Greyline export studio."""
import bpy, bmesh, json, math
from mathutils import Vector
from math import sin, cos, pi, tau
from pathlib import Path

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'
groups = {}
points = {'Mount': (0,0,0)}

def finish(name, rgb, metal, rough):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = (*rgb,1)
    bs = m.node_tree.nodes.get('Principled BSDF')
    bs.inputs['Base Color'].default_value = m.diffuse_color
    bs.inputs['Metallic'].default_value = metal
    bs.inputs['Roughness'].default_value = rough
    return m

A = finish('Metal_Black', (.043,.049,.056), .78,.39)
P = finish('Polymer', (.048,.052,.054), .05,.61)
S = finish('Steel', (.075,.083,.092), .86,.48)
R = finish('Rubber', (.018,.021,.024), .02,.74)
G = finish('Glass', (.009,.065,.091), .42,.14)
G.node_tree.nodes.get('Principled BSDF').inputs['Coat Weight'].default_value = .7

def mesh(name, mat, verts, faces, bevel=0):
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts, [], faces)
    bm = bmesh.new()
    bm.from_mesh(data)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    if bevel:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1, clamp_overlap=True)
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    bm.normal_update()
    for e in bm.edges:
        e.smooth = e.calc_face_angle() < .61
    for f in bm.faces:
        f.smooth = True
    bm.to_mesh(data)
    bm.free()
    data.materials.append(mat)
    obj = bpy.data.objects.new(name, data)
    scene.collection.objects.link(obj)
    groups.setdefault(name, []).append(obj)
    return obj

def orient(x,y,z,axis):
    return (x,y,z) if axis=='X' else ((y,x,z) if axis=='Y' else (y,z,x))

def loft(name, mat, rows, closed=False, bevel=0):
    n = len(rows[0])
    count = len(rows)*n
    faces = []
    for j in range(len(rows) if closed else len(rows)-1):
        for i in range(n):
            a,b = j*n+i,j*n+(i+1)%n
            faces.append((a,b,(b+n)%count,(a+n)%count))
    if not closed:
        faces.extend([tuple(range(n)),tuple(range(count-n,count))])
    return mesh(name,mat,sum(rows,[]),faces,bevel)

def turn(name, mat, profile, z=0, n=24, axis='X', x=0, y=0, hole=0, loop=False):
    # Axial stations and radii, with optional continuous inner wall.
    if hole:
        profile = profile + [(profile[-1][0],hole),(profile[0][0],hole)]
    rows = []
    for t,r in profile:
        rows.append([Vector((x,y,z))+Vector(orient(t,r*cos(tau*i/n),r*sin(tau*i/n),axis)) for i in range(n)])
    return loft(name,mat,rows,bool(hole) or loop)

def drum(name,m,a,b,r,z=0,n=20,**kw):
    return turn(name,m,[(a,r),(b,r)],z,n,**kw)

def slab(name,m,outline,width,bevel=.5,y=0,axis='Y'):
    return loft(name,m,[[orient(t,u,v,axis) for u,v in outline]
                         for t in (y-width/2,y+width/2)],bevel=bevel)

def box(name,m,x,y,z,l,w,h,b=.5):
    return slab(name,m,[(x+i*l/2,z+j*h/2) for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]],w,b,y)

def screw(x,y,z,r=3):
    s = 1 if y>0 else -1
    turn('Hardware',S,[(y-s,r),(y+s*.7,r),(y+s*1.1,r*.8)],z,12,'Y',x,hole=r*.46)
    drum('Hardware',R,y,y+s*.5,r*.5,z,6,axis='Y',x=x)

def clamp(length,down=False,w=23):
    s = -1 if down else 1
    box('Clamp',A,0,0,4*s,length,w,8,1.3)
    for side in (-1,1):
        box('Clamp',S,0,side*w/2,4*s,length-2,3,6,.75)
        for t in ([-.31,.31] if length>34 else [0]):
            screw(length*t,side*(w/2+1.5),4*s,2.5)

def ribs(name,m,a,b,r,count,z=0,axis='X',x=0,depth=.9,width=2):
    for i in range(count):
        theta = tau*i/count
        def row(t,d):
            return [Vector((x,0,z))+Vector(orient(t,u*cos(theta)-v*sin(theta),u*sin(theta)+v*cos(theta),axis))
                    for u,v in [(r-.4,-width/2),(r+d,-width*.36),(r+d,width*.36),(r-.4,width/2)]]
        loft(name,m,[row(a,0),row(a+.7,depth),row(b-.7,depth),row(b,0)])

def build(file):
    d = Path(file).resolve().parent
    counts, coords = {}, []
    for name,objs in groups.items():
        bpy.ops.object.select_all(action='DESELECT')
        for o in objs:
            o.select_set(True)
        obj = bpy.context.view_layer.objects.active = objs[0]
        if len(objs)>1:
            bpy.ops.object.join()
        obj.name = obj.data.name = name
        for v in obj.data.vertices:
            v.co *= .001
            coords.append(v.co.copy())
        obj.data.update()
        counts[name] = len(obj.data.polygons)
    print('TRIS',d.name,sum(counts.values()),json.dumps(counts),flush=True)
    assert 1000 <= sum(counts.values()) <= 4000
    lo,hi = [Vector(list(map(fn,zip(*coords)))) for fn in (min,max)]
    rig = dict(bboxMin=[round(c,7) for c in lo], bboxMax=[round(c,7) for c in hi],
               points={k:[round(c*.001,7) for c in p] for k,p in points.items()})
    (d/'rig.json').write_text(json.dumps(rig,indent=2)+'\n')
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.fbx(filepath=str(d/(d.name+'.fbx')),use_selection=True,
        global_scale=3.57,apply_unit_scale=False,bake_space_transform=True,
        axis_forward='-Z',axis_up='Y',use_triangles=True,bake_anim=False,add_leaf_bones=False)
    scene.render.engine='CYCLES'
    scene.cycles.samples=6
    scene.cycles.use_denoising=True
    scene.render.resolution_x,scene.render.resolution_y=1280,800
    scene.render.resolution_percentage=100
    scene.world=bpy.data.worlds.new('Studio')
    scene.world.color=(.24,)*3
    scene.view_settings.view_transform='AgX'
    scene.view_settings.look='AgX - Medium High Contrast'
    center=(lo+hi)/2
    for pos,power,size in [((.2,-.55,.8),12,.75),((-.5,-.4,-.23),3,.55),((.3,.4,.45),19,.55)]:
        bpy.ops.object.light_add(type='AREA',location=center+Vector(pos))
        light=bpy.context.object
        light.data.energy=power
        light.data.size=size
        light.rotation_euler=(-Vector(pos)).to_track_quat('-Z','Y').to_euler()
    bpy.ops.object.camera_add()
    cam=scene.camera=bpy.context.object
    cam.data.clip_start=.001
    cam.data.type='ORTHO'
    rot=Vector((.76 if hi.x-lo.x<.14 else .55,-1,.37)).to_track_quat('Z','Y')
    cam.rotation_euler=rot.to_euler()
    uv=[rot.inverted()@(v-center) for v in coords]
    a,b=[Vector(list(map(fn,zip(*uv)))) for fn in (min,max)]
    cam.location=center+rot@Vector(((a.x+b.x)/2,(a.y+b.y)/2,1))
    cam.data.ortho_scale=max(b.x-a.x,1.6*(b.y-a.y))*1.18
    scene.render.filepath=str(d/'preview_34.png')
    bpy.ops.render.render(write_still=True)
