"""Personal equipment. Profiles in mm relative to the attachment centre."""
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

# Developed lens profiles in mm. Each station gives the lower and upper cut.
EYES={
    'rimline':('Full dark brown acetate rims, pinned temples and clear lenses','41251C','C8D2D6',.25),
    'clearline':('Clear continuous shooting shield with black brow rail and arms','18191B','C8D2D6',.25),
    'shade2':('Black swept half rims and curved dark smoke lenses','181818','222830',.6),
    'amberline':('Slim grey half rims with straight amber orange lenses','626462','F59117',.48),
    'pilot':('Gold wire rims, double bridge and dark green-grey teardrops','B0965C','142E24',.59),
    'gale':('Black vented surround, clear shield and olive elastic','181818','C8D2D6',.25),
    'dustguard':('Tan moulded frame, foam seal, dark smoke shield and tan elastic','A08C68','252932',.6),
}
CUTS={
    'rimline':[(17,45,65),(19,29,71),(23,19,74),(30,14,75),(45,12,76),(92,12,76),(129,13,75),(140,15,74),(147,20,73),(151,29,71),(155,54,68)],
    'pilot':[(14,49,61),(16,42,69),(21,34,76),(30,23,81),(46,10,84),(66,-2,85),(84,-10,85),(101,-13,84),(115,-12,82),(129,-8,79),(140,0,74),(148,11,67),(153,25,57),(155,36,49)],
    'clearline':[(0,39,81),(10,37,81),(17,31,81),(24,16,81),(32,6,81),(43,2,81),(70,1,80),(109,5,78),(129,9,76),(144,14,74),(158,20,72),(172,29,70),(182,40,67),(188,55,64)],
    'shade2':[(12,58,68),(17,45,70),(24,28,73),(31,17,75),(41,10,77),(56,6,79),(77,5,80),(98,7,80),(119,12,79),(136,19,77),(151,28,74),(166,42,71),(178,59,68)],
    'amberline':[(13,52,75),(20,38,76),(32,18,77),(39,13,77),(48,12,77),(112,15,76),(128,17,76),(140,22,75),(156,38,74),(173,57,72),(175,62,70)],
    'gale':[(0,37,78),(12,34,78),(20,26,78),(30,9,78),(39,3,78),(57,0,78),(100,1,78),(126,4,77),(141,8,75),(155,14,71),(167,24,66),(175,36,60)],
    'dustguard':[(0,41,70),(14,38,71),(29,12,74),(39,2,76),(58,-1,77),(116,-1,77),(130,0,77),(146,4,74),(162,17,71),(173,32,61)],
}

def optics(gale):
    """Keep the original two-style entry point for callers outside build()."""
    eyewear('gale' if gale else 'shade2')

def eyewear(kind):
    goggles=kind in ('gale','dustguard')
    dust=kind=='dustguard'
    wire=kind=='pilot'
    full=wire or kind=='rimline'
    single=goggles or kind=='clearline'
    cut=CUTS[kind]
    if single:cut=[(-x,a,b) for x,a,b in cut[:0:-1]]+cut
    # Bend the developed surface around the rounded temples.
    def pos(x,z,d=0):
        a=max(0,abs(x)-126)/56
        depth=(183 if goggles else 184.8)-min(1,(x/126)**2)*(1 if goggles else 2)+d
        if not goggles and abs(x)<55 and z<35:
            depth=185.8+d*.53
        if goggles and abs(x)<70 and z<52:
            depth=184.46+.2*d
        if kind=='rimline':depth=min(187.5,depth)
        return (np.sign(x)*(min(abs(x),126)+(depth-126)*sin(a)), -126-(depth-126)*cos(a),z)

    def edging(path,section,material,closed=False):
        rows=[]
        for i,(x,z) in enumerate(path):
            before=path[i-1] if i or closed else path[0]
            after=path[(i+1)%len(path)] if closed else path[min(i+1,len(path)-1)]
            tangent=(Vector(after)-Vector(before)).normalized()
            rows.append([pos(x-tangent.y*w,z+tangent.x*w,d) for w,d in section])
        loft(rows,material,closed,smooth=wire)

    part('Lens')
    for s in ([1] if single else [1,-1]):
        loft([[pos(s*x,z,d) for z,d in [(a,-.65),(a,.65),(b,.65),(b,-.65)]] for x,a,b in cut],glass,smooth=False)
    part('Frame')
    top=[(x,b) for x,a,b in cut]
    bottom=[(x,a) for x,a,b in cut]
    if full or goggles:
        profile=top+bottom[::-1]
        w=2.2 if wire else 9 if not dust else 12
        if wire:section=[(w*cos(i*2*pi/5),w*sin(i*2*pi/5)) for i in range(5)]
        elif goggles:section=[(-2,-1.6),(-2,.7),(0,1.8),(w-2,1.8),(w,.6),(w,-1.6)]
        else:section=[(-2,-2.8),(-2,1.5),(0,3),(w-2,3),(w,1),(w,-2.8)]
        edging(profile,section,shell,True)
        if full:edging([(-x,z) for x,z in profile[::-1]],section,shell,True)
        if dust:edging(profile,[(2,-2.3),(14,-2.3),(14,-1),(2,-1)],foam,True)
    else:
        w={'shade2':11,'clearline':6,'amberline':7}[kind]
        if not single:top=[(-x,z) for x,z in top[::-1]]+[(0,top[0][1]-1)]+top
        edging(top,[(-2,-2.6),(-2,1.8),(0,2.7),(w-2,2.7),(w,1),(w,-2.6)],shell)
        nose=[p for p in bottom if 0<p[0]<=32]
        nose=[(-x,z) for x,z in nose[::-1]]+[(0,39 if single else 62)]+nose
        edging(nose,[(-4,-2),(-4,1),(0,2),(4,1),(4,-2)],rubber)
        if not single:box((0,-184,65),(20,5,15),shell,1)
    if goggles:
        goggle_band(dust,pos)
        return
    if wire:
        for path in [[(-38,83),(0,84),(38,83)],[(-15,55),(-9,62),(0,64),(9,62),(15,55)]]:
            tube([pos(x,z) for x,z in path],2,shell,5)
    elif full:
        edging([(-19,56),(-12,60),(0,62),(12,60),(19,56)],[(-6,-2),(-6,2),(4,2),(4,-2)],shell)
    for s in [-1,1]:
        if wire:
            tube([pos(s*x,z) for x,z in [(151,56),(164,56),(180,55),(196,54),(213,53)]]+[(s*182,-78,52),(s*182,-16,48)],2.3,shell,5)
            tube([(s*182,y,z) for y,z in [(-20,48),(9,45),(34,31),(49,25)]],4,hide,5)
            loft([[pos(s*(16+4*r*cos(j*pi/5)),43+10*r*sin(j*pi/5),d)
                   for j in range(10)] for r,d in [(.75,-3),(1,-1),(.8,1)]],trim)
            continue
        z={'rimline':63,'shade2':65,'amberline':67,'clearline':62}[kind]
        w={'rimline':9,'shade2':14,'amberline':8,'clearline':10}[kind]
        start={'rimline':151,'clearline':182,'shade2':169,'amberline':168}[kind]
        rows=[]
        for x,y,height,r in [(x,None,z,w) for x in range(start,214,11)]+[
                (182,-115,z,w),(182,-88,z-1,w*.92),(182,-53,z-3,6),
                (182,-4,z-6,5),(182,14,z-12,6),(182,37,z-28,6),(182,45,z-29,3)]:
            rows.append([pos(s*x,height+r*k,d) if y is None else (s*(x+d),y,height+r*k)
                         for d,k in [(-3,-1),(2,-1),(4,-.76),(4,.76),(2,1),(-3,1)]])
        loft(rows,shell,smooth=False)
        disc((s*186,-111,z),(s,0,0),3.7,1.5,steel,7)
        if full:
            for j in [-1,1]:disc(pos(s*158,z+j*4,4),(s*.54,-.84,0),1.85,1.4,steel,4)
        else:
            box((s*186,-79,z-2),(2,39,8),rubber, .8)
            for i in range(3):box((s*187,-91+i*7,z-2),(1,3,7),trim,0,-.3)

def goggle_band(dust,pos):
    width=48 if dust else 56
    # Narrow the elastic at the back to keep the wrap within 1.30 studs.
    loft([[h.point(i,126,(52.15 if 15<=i<=33 else 54)+d,42+z)
           for d,z in [(0,-width/2),(.85,-width/2),(.85,width/2),(0,width/2)]]
          for i in [9,12,14,*range(15,22),27,*range(28,34),34,36,39]],elastic,smooth=False)
    for s in [-1,1]:
        rows=[]
        for x,r in [(169,17),(181,23),(195,30),(207,32),(214,32)]:
            rows.append([pos(s*x,43+k*r,d) for d,k in [(-2,-1),(2,-1),(4,-.78),(4,.78),(2,1),(-2,1)]])
        loft(rows,shell,smooth=False)
        box((s*182,-109,42),(6,46,64),shell,2)
        box((s*185,-107,42),(2,31,width),elastic,0)
        for y in [-121,-96]:box((s*186,y,42),(3,6,60),trim,0)
        disc((s*186,-131,43),(s,0,0),5,2,steel,8)
        for y in [40,57,74]:box((s*182,y,42),(5,5,width+8),trim,0)
        for z in [40-width/2,44+width/2]:box((s*182,57,z),(5,37,4),trim,0)
        if not dust:
            # Raised charcoal grille following the brow, with a dark return
            # across the crown of each inlet.
            loft([[pos(s*x,z,d) for z,d in [(81,-1),(81,1.8),(87,1.8),(89,.7),(89,-1.7)]]
                  for x in [13,41,69,97,119]],trim,smooth=False)
            for i in range(8):
                x=21+13*i
                box(pos(s*x,84,1.8),(9,.24,4.7),rubber,0)
                box(pos(s*x,89,-.5),(9,1.9,.26),rubber,0)
        else:
            for i in range(4):
                x=57+18*i
                box(pos(s*x,83,1.8),(12,.24,3),trim,0)

def lens_finish(x,y,z,d,idx,pal,kind):
    out=finish(x,y,z,d,idx,pal)
    if kind=='pilot':
        out[idx==shell,7]=249
        out[idx==shell,6]=66
    if kind=='rimline':out[idx==shell,6]=79
    if kind in ('gale','dustguard'):
        t=np.where(y>126,x,y)
        border=abs(z-434)-(24 if kind=='gale' else 20)
        yarn=(idx==elastic)&(abs(border)<1.25)&(t%7<4.8)
        out[yarn,:3]+=33
        out[yarn,4]+=16
        out[(idx==elastic)&(border>1.5),:3]*=.72
        out[idx==foam,:3]+=(out[idx==foam,3:4]-128)*.32
    return out

HEADSETS={
    'tap1':('181818','Right ear insert, clear acoustic coil and black push-to-talk spring clip'),
    'shell':('545A3E','Olive round passive cups, wire stirrups and a wide padded crown'),
    'hush3':('181818','Slim black electronic cups, twin gain knobs and sprung wire rails'),
    'relay':('212224','Black squared radio cups, stitched padding, left boom and down-lead'),
    'sentinel':('A08C68','Tan tapered cups, coyote nape strap, volume wheel and left boom'),
    'ridgeline':('60644A','Ranger green oval hunting muffs, raised ribs and right antenna'),
}

def acoustic():
    h.alpha=.53
    part('Cups')
    for x,r,d,m in [(182,29,5,glass),(185,24,3,trim),(188,20,4,shell),(190,11,1,steel)]:
        disc((-x,38,-62),(-1,0,0),r,d,m,10)
    part('Band')
    path=[(-185,38,-62),(-185,19,-28),(-185,15,-9),(-185,29,9),
          (-185,68,13),(-185,89,6),(-185,98,-9),(-185,98,-31)]
    path.extend([(-185+3.6*sin(a),92+6*cos(a),-38-i*2.1)
                 for i,a in enumerate(np.arange(19)*pi/3)])
    path.extend([(-185,92,-80),(-185,89,-91),(-186,70,-94),(-186,65,-102)])
    tube(path,2.55,glass,5)
    part('Mic')
    disc((-186,65,-104),(0,0,1),7,14,trim,8)
    box((-191,65,-132),(19,39,55),shell,5)
    box((-202,65,-132),(7,29,39),trim,3)
    box((-181,65,-132),(4,21,62),steel,1)
    for z in range(-144,-119,6):box((-206,65,z),(2,19,3),rubber,0)

def crown(kind):
    part('Band')
    wire=kind=='hush3'
    wide=kind=='shell'
    w=34 if wide else 25
    half=[(184,69,1,0),(184,145,1,0),(184,166,1,0),
          (181,179,.71,.71),(169,182,0,1),(143,182,0,1)]
    arc=half+[(-x,z,-u,v) for x,z,u,v in reversed(half)]
    if not wire:
        profile=[(-w+4,-5),(w-4,-5),(w,-3),(w,3),(w-4,6),(-w+4,6),(-w,3),(-w,-3)]
        loft([[(x+u*r,y,z+v*r) for y,r in profile] for x,z,u,v in arc],canvas)
        for t in (-1,1):
            tube([(x+u*3,t*(w-1),z+v*3) for x,z,u,v in arc],2,hem,4)
    for t in (-1,1):
        if wire:tube([(x,14*t,z) for x,z,u,v in arc],3,steel)
        for s in (-1,1):
            y=(60 if wide else 49)*t+14
            tube([(s*184,t*14,81),(s*184,t*14,59),(s*185,y*.9,37),
                  (s*186,y,16),(s*186,y,-24)],3,steel,5)
            disc((s*186,y,-24),(s,0,0),7,7,trim,6)
    for s in (-1,1):
        box((184*s,0,77),(11,36 if wire else 2*w+2,24),shell,2)
        box((189*s,0,77),(2,25,11),trim,0)
        if wide:
            for z in (102,142):
                box((184*s,0,z),(12,70,8),hem,1)

def neck():
    part('Band')
    for z,w,a,b,m in [(-77,34,179,187,web),(-92,4,180,188,hem),(-62,4,180,188,hem)]:
        wrap(range(15,34),z,w,a,b,m)
    for s in (-1,1):
        for z in (-85,-69):
            tube([(s*184,131,z),(s*184,93,z),(s*185,66,z+4),(s*185,40,z+16)],3,steel)
        box((s*184,117,-77),(10,24,30),shell,3)

def boom(tan):
    part('Mic')
    disc((242,-30,-66),(1,0,0),16,10,trim,12)
    disc((248,-30,-66),(1,0,0),9,5,steel,8)
    tube([(249,-30,-66),(248,-58,-77),(233,-96,-85),(213,-143,-90),
          (193,-169,-95),(168,-181,-98),(146,-191,-98),(112,-197,-98)],4,rubber,7)
    disc((120,-197,-98),(1,0,0),7,14,trim,8)
    loft([[(x,-197+r*cos(a),-98+r*(.8 if tan else 1.18)*sin(a)) for a in np.arange(10)*pi/5]
          for x,r in [(71,6),(76,10),(84,11),(110,11),(117,8),(118,5)]],foam)

def relay():
    headset('relay')

def headset(kind):
    if kind=='tap1':
        acoustic()
        return
    passive,slim,radio,tan,hunt=[kind==k for k in ('shell','hush3','relay','sentinel','ridgeline')]
    ry,rz,power,face=dict(shell=(83,96,1,251),hush3=(71,85,.76,238),
        relay=(80,94,.46,241),sentinel=(75,91,.78,241),ridgeline=(77,92,.94,242))[kind]
    part('Cups')
    for s in (-1,1):
        def ring(x,w,l,z=-28,n=12 if radio or tan else 16):
            def curve(v):return np.sign(v)*abs(v)**power
            return [(s*x,14+w*curve(cos(a))*(1-.23*sin(a)*tan),z+l*curve(sin(a)))
                    for a in np.arange(n)*2*pi/n]
        # Split cushion with a diagonal passage for helmet webbing.
        loft([ring(x,ry-k,rz-k) for x,k in [(189,3),(185,0),(179,5),(179,21),(188,26)]],rubber,True)
        loft([ring(187,ry-21,rz-21,n=8),ring(189,ry-21,rz-21,n=8)],foam)
        loft([ring(188,ry-2,rz-2),ring(190,ry-2,rz-2)],trim,smooth=False)
        # A low saddle connects the two halves below the shell rim.
        def saddle(x):
            low=-28-rz+7
            w=ry-15
            profile=[(-w,-91),(-.70*w,low+6),(0,low),(.70*w,low+6),
                     (w,-85),(w,-64),(.55*w,-61),(20,-61),(-14,-72),(-w,-86)]
            return [(s*x,14+y,z) for y,z in profile]
        loft([saddle(188),saddle(223)],rubber)
        loft([ring(219,ry-5,rz-5),
              ring(221,ry-2,rz-2),
              ring(224,ry-4,rz-4)],rubber)

        loft([ring(223,ry-5,rz-6),ring(227,ry-4,rz-5),
              ring(face-5,ry-12,rz-13),ring(face,ry-22,rz-23)],shell)
        axis=(s,0,0)
        if passive:
            tube([(s*248,-40,-28),(s*242,-41,8),(s*236,-29,32),
                  (s*232,-9,45),(s*232,37,45),(s*236,57,32),
                  (s*242,69,8),(s*248,68,-28)],3.3,steel,5)
            for y in (-40,68):
                disc((s*246,y,-28),axis,11,10,trim,8)
                disc((s*251,y,-28),axis,6,2,steel,6)
        if radio or slim:
            box((s*face,14,4),(4,61,36),trim,1)
            for j in range(4):box((s*(face+2),14,-7+j*7),(2,46,3.5),rubber,0)
            if s<0 or slim:
                for y in (-7,35):
                    disc((s*(face+1),y,-60),axis,16,5,rubber,10)
                    disc((s*(face+6),y,-60),axis,12,7,trim,10)
                    box((s*(face+10),y,-55),(2,2,8),thread,0)
        if radio and s>0:
            part('Mic')
            tube([(225,31,-106),(223,43,-138),(207,72,-153),(184,125,-145)],4,rubber)
            box((225,34,-122),(13,15,26),trim,2,.43)
        if tan:
            disc((s*241,23,-23),axis,30,5,web,16)
            disc((s*246,23,-23),axis,24,8,trim,16)
            box((s*250,23,-23),(3,6,30),shell,1,.51)
        if hunt:
            for j in range(-2,3):
                box((s*243,14,-28+17*j),(8,86-9*j*j,9),shell,2)
            if s<0:
                disc((-229,37,52),(0,0,1),9,26,trim)
                tube([(-229,37,62),(-229,42,96),(-229,48,127)],5,rubber,8)
    if tan:neck()
    else:crown(kind)
    if radio or tan:boom(tan)


def ballistic(root,obs,item='helmet_ballistic'):
    """Read the actual exported faces and UVs, keeping the helmet out of the gear FBX."""
    from mathutils.bvhtree import BVHTree
    folder=root.parent/item
    data,_=g.parse_fbx.parse(str(folder/(item+'.fbx')))
    def child(node,key):return next(e for e in node.elems if e.id==key)
    def array(node,key):return np.array(child(node,key).props[0])
    mat=bpy.data.materials.new('Fit helmet')
    mat.use_nodes=True
    tree=mat.node_tree
    bs=tree.nodes.get('Principled BSDF')
    tex=tree.nodes.new('ShaderNodeTexImage')
    tex.image=bpy.data.images.load(str(folder/'textures_pbr'/(item+'_BaseColor.png')))
    tree.links.new(tex.outputs[0],bs.inputs['Base Color'])
    bs.inputs['Roughness'].default_value=.68
    helmet=[]
    def tree_for(m):
        return BVHTree.FromPolygons([v.co for v in m.vertices],[p.vertices[:] for p in m.polygons],all_triangles=True)
    for geo in child(data,b'Objects').elems:
        if geo.id!=b'Geometry':continue
        xyz=array(geo,b'Vertices').reshape(-1,3)[:,[0,2,1]]*[.28,-.28,.28]
        ix=array(geo,b'PolygonVertexIndex').reshape(-1,3)
        ix[:,2]=~ix[:,2]
        m=bpy.data.meshes.new('Ballistic')
        m.from_pydata(xyz,[],ix)
        uv=child(geo,b'LayerElementUV')
        coords=array(uv,b'UV').reshape(-1,2)[array(uv,b'UVIndex')]
        m.uv_layers.new().data.foreach_set('uv',coords.astype('f').ravel())
        m.materials.append(mat)
        o=bpy.data.objects.new('Fit shell',m)
        bpy.context.collection.objects.link(o)
        helmet.append(o)
        o.hide_render=True
        ht=tree_for(m)
        for obj in obs:
            hits=ht.overlap(tree_for(obj.data))
            if hits:
                p=np.array([obj.data.polygons[j].center[:] for i,j in hits])*1000-[0,0,392]
                print('CLIP',len(ix),obj.name,len(hits),p.min(0).round(),p.max(0).round(),flush=True)
                assert not hits
    assert len(helmet)==(3 if item=='helmet_ballistic' else 2)
    return helmet

def helmet_preview(root,helmet,right):
    for o in helmet:o.hide_render=False
    scene=bpy.context.scene
    cam=scene.camera
    direction=Vector((-1 if right else 1,-.38,.08))
    cam.location=Vector((0,0,.4))+direction*2
    cam.rotation_euler=(-direction).to_track_quat('-Z','Y').to_euler()
    cam.data.ortho_scale=.62
    scene.render.filepath=str(root/'previews/preview_helmet_ballistic.png')
    bpy.ops.render.render(write_still=True)

def headset_finish(x,y,z,d,idx,pal,stitch_offset):
    out=finish(x,y,z,d,idx,pal)
    # Continuous rows of lockstitch along the padded borders.
    seam=((idx==canvas)&(abs(abs(y)-stitch_offset)<1.1)&
          (np.where(z>564,x,z)%6<4))|((idx==web)&(y>115)&(abs(abs(z-315)-8)<1)&(x%6<4))
    out[seam,:3]+=32
    out[seam,4]+=14
    out[idx==shell,6]+=20
    return out

def finish(x,y,z,d,idx,pal):
    i=idx.astype(int)
    rgb=pal[i].copy()
    rng=np.random.default_rng(128)
    grain,nx,ny=rng.normal(size=(3,len(x))).clip(-2.6,2.6)
    cloth=np.isin(i,[elastic,hem,knit,canvas,web,thread])
    lens=i==glass
    metal=i==steel
    relief=np.select([lens,metal,i==foam,cloth,i==rubber],[0,1,10,6,3],2)
    rough=np.select([lens,metal,i==foam,cloth,i==rubber,i==hide],
                    [22,96,226,210,183,164],139)+grain*relief*.65
    nx*=relief
    ny*=relief
    light=grain*relief*.29

    # Basket weave, ribbed elastic and small linked knit loops.
    u=x+.81*y
    v=z+.36*y
    warp=np.sin(u*2.15)
    weft=np.sin(v*2.04)
    weave=np.select([i==knit,i==elastic,i==web],
                    [np.sin(2.6*u+1.35*abs(weft)),np.sin(z*2.8),warp],warp*weft)
    light+=cloth*(np.where(i==canvas,4,2)*weave-4*np.exp(-d/1.7))
    nx+=cloth*weave*8
    ny+=cloth*weft*6
    dx=abs(abs(x)-119)
    stitch=(i==web)&(y>323)&(((abs(dx-10)<1.1)&(z%6<4))|((dx<10)&(abs(z-107)<2)))
    stitch|=(i==canvas)&(x%6<4)&(((y>380)&(abs(z+40)<1.15))|((y>346)&(abs(z-68)<1.15)))
    stitch|=(i==knit)&(abs(abs(x)-3)<1.2)&(z>563)&(y%6<4)
    light[stitch]+=np.where(i[stitch]==knit,10,28)
    ny[stitch]-=14
    rgb+=light[:,None]
    return np.c_[rgb,128+nx,128+ny,128+np.sqrt(127**2-nx**2-ny**2),rough,215.*metal]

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
    audio=item.startswith('headset_')
    eyes=item.startswith('eyes_')
    tap=item=='headset_tap1'
    pack=item=='daypack'
    if pack:
        title,budget='Canvas daypack',(4000,7000)
        daypack()
    elif audio:
        kind=item[8:]
        title=kind.title()
        budget=(400,800) if tap else (2000 if kind in ('relay','sentinel','ridgeline') else 1500,2500)
        headset(kind)
    elif eyes:
        kind=item[5:]
        goggles=kind in ('gale','dustguard')
        title,budget=kind.title(),(1000,2000) if goggles else (600,1200)
        surface,frame_color,tint,h.alpha=EYES[kind]
        eyewear(kind)
    else:
        title,budget='Hollowmere black balaclava',(1000,2500)
        mask()
    pal=np.array([list(bytes.fromhex(c)) for c in colors],float)
    if eyes:
        for i,c in [(shell,frame_color),(glass,tint),(steel,'888A88'),
                    (elastic,'97805D' if kind=='dustguard' else '545A3E'),
                    (trim,{'dustguard':'69553D','pilot':'CDAF7F','amberline':'949894'}.get(kind,'343739'))]:
            pal[i]=list(bytes.fromhex(c))
    if audio:
        pal[shell]=list(bytes.fromhex(HEADSETS[kind][0]))
        pal[glass]=[144,182,193]
        pal[canvas]=[28,29,28] if kind=='shell' else [22,24,23]
        pal[web]=[118,98,72]
        pal[steel]=[90,95,96]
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
    if eyes:
        helmet=ballistic(root,obs)
        cover=ballistic(root,obs,'face_balaclava_bk')
        assert budget[0]<=total<=budget[1]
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
    shader=finish
    if eyes:
        from functools import partial
        shader=partial(lens_finish,kind=kind)
    if audio:
        from functools import partial
        shader=partial(headset_finish,stitch_offset=29 if kind=='shell' else 20)
    g.bake(root,obs,uv,pal,shader)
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
        assert gap>=(27.99 if pack else 5.59 if audio or eyes else 0)
    assert budget[0]<=total<=budget[1] and max(counts.values())<=10000 and len(obs)<=12
    views=((0,0,.375),.69,((0,-.045,.394),.56,(.61,-1,.36)))
    if pack:
        depth=tris['UpperTorso_Back'][:,:,2].max()-.14
        assert depth<=.252
        fit.append(f'pack projection {depth/.28:.3f} stud')
        views=((0,.08,.015),1.08,((0,.28,.015),.607,(.52,1,.35)))
    elif eyes:
        points=np.concatenate(list(tris.values())).reshape(-1,3)/.28
        size=np.ptp(points,axis=0)
        assert (size<=[1.4,.45,1.3]).all(),size
        assert abs(points[:,[0,2]]).max()<=.67 and points[:,1].min()>-.6
        detail=((0,0,.434),.507,(.38,-1,.38)) if goggles else ((0,-.081,.434),.456,(.41,-1,.31))
        views=((0,0,.407),.545,detail)
    elif 'Head_Mic' in tris and not tap:
        mic=tris['Head_Mic'][:,:,0].max()
        assert mic<0
        fit.append(f'left mic X <= {mic:.3f} m')
        views=((0,0,.37),.68,((.176,-.06,.356),.411,(1,-.53,.22)))
    if audio:
        allpoints=np.concatenate(list(tris.values())).reshape(-1,3)
        cups=tris['Head_Cups'].reshape(-1,3)
        size=np.ptp(allpoints,axis=0)/.28
        limit=np.array([1.85,1.3,1.45])
        assert (size<=limit+.00001).all(),size
        # Ridgeline's antenna is on the right. Measure its matching left muff.
        cup=cups if tap else cups[cups[:,0]<0]
        height,depth=np.ptp(cup[:,1:],axis=0)/.28
        projection=abs(cups[:,0]).max()/.28-.6
        if not tap:
            assert .59999<=height<=.70001 and .49999<=depth<=.60001
            assert .24999<=projection<=.30001
        cover=ballistic(root,obs,'face_balaclava_bk')
        assert abs(allpoints[:,0]).max()<.297
        if tap:assert allpoints[:,0].min()>0
        helmet=ballistic(root,obs)
        right=tap or kind in ('hush3','ridgeline')
        detail=((-.183,.040,.317),.253,(-1,-.38,.13)) if tap else (
            (0,0,.345 if kind=='sentinel' else .406),.602,(-1 if right else 1,-.82,.38))
        views=((0,0,.385),.62,detail)
    maps=json.loads((root/'pbr.json').read_text())
    assert maps.keys()==counts.keys() and all(len(m)==4 and all((root/p).exists() for p in m.values()) for m in maps.values())
    g.dummy=fit_dummy
    g.previews(root,obs,*views)
    if eyes:
        scene=bpy.context.scene
        cam=scene.camera
        for name,group,angle in [('helmet_ballistic',helmet,.55),('face_balaclava_bk',cover,-.36)]:
            for o in group:o.hide_render=False
            direction=Vector((angle,-1,.11))
            cam.location=Vector((0,0,.417))+direction*2
            cam.rotation_euler=(-direction).to_track_quat('-Z','Y').to_euler()
            cam.data.ortho_scale=.63 if group is helmet else .54
            scene.render.filepath=str(root/'previews'/f'preview_{name}.png')
            bpy.ops.render.render(write_still=True)
            for o in group:o.hide_render=True
    if audio:
        if right:
            scene=bpy.context.scene
            cam=scene.camera
            direction=Vector((-1,-.72,.24))
            cam.location=Vector(views[0])+direction*2
            cam.rotation_euler=(-direction).to_track_quat('-Z','Y').to_euler()
            scene.render.filepath=str(root/'previews/preview_34.png')
            bpy.ops.render.render(write_still=True)
        helmet_preview(root,helmet,right)
        for o in helmet:o.hide_render=True
        for o in cover:o.hide_render=False
        scene=bpy.context.scene
        scene.render.filepath=str(root/'previews/preview_face_balaclava_bk.png')
        bpy.ops.render.render(write_still=True)
    table=''.join(f'| {k} | {v} |\n' for k,v in counts.items())
    cmd=f'& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/{item}/build_{item}.py'
    note=f' Set Head_Lens AlphaMode to Transparency (alpha {h.alpha}).' if h.alpha else ''
    if tap:note=' Set Head_Band and Head_Cups SurfaceAppearance AlphaMode to Transparency for the clear tubing and insert.'
    surface=surface if eyes else HEADSETS[kind][1] if audio else {
        'daypack':'Ranger green woven canvas with dark webbing, stitched strap edges and matte buckles',

        'face_balaclava_bk':'Black knit with a flat stitched crown seam',
    }[item]
    (root/'README.md').write_text(f'# {title}\n\n{surface}.{note}\n\nRebuild from repository root in PowerShell.\n\n~~~powershell\n{cmd}\n~~~\n\n| Mesh | Triangles |\n|---|---:|\n{table}| Total | {total} |\n')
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



    if eyes:
        assert set(counts)=={'Head_Frame','Head_Lens'}
        for path in maps['Head_Lens'].values():
            assert g.struct.unpack('>II',(root/path).read_bytes()[16:24])==(1024,1024)
        for view in ('front','back','left','34','closeup','helmet_ballistic','face_balaclava_bk'):
            assert (root/'previews'/f'preview_{view}.png').is_file()
        with (root/'CHECKS.md').open('a') as report:
            report.write(f"""
## Modular eyewear fit

- [x] Head centre pivot (0, 0.392, 0) m. Width x height x depth {' x '.join(f'{v:.5f}' for v in size)} studs within 1.4 x 0.45 x 1.3.
- [x] Maximum absolute X {abs(points[:,0]).max():.4f} studs inside 1.06. Lowest Y {points[:,1].min():.4f} studs above the torso plane at -0.6 (Head space).
- [x] Bare head and two fitted previews. Zero triangle intersections with helmet_ballistic (3 meshes) and face_balaclava_bk (2 meshes).
- [x] Factory-new finish. {surface}. Head_Lens BaseColor alpha {round(255*h.alpha)}/255, roughness 22/255. Use SurfaceAppearance AlphaMode Transparency.
- Standalone eyewear has no shell mount, bolt-on slot or rotating NVG hinge.
""")
    if audio:
        def dimensions(a):return ' x '.join(f'{v:.4f}' for v in a)
        for file in maps['Head_Cups'].values():
            assert g.struct.unpack('>II',(root/file).read_bytes()[16:24])==(1024,1024)
        for suffix in ('34','front','back','left','closeup','helmet_ballistic','face_balaclava_bk'):
            assert (root/'previews'/f'preview_{suffix}.png').is_file()
        side='Right earpiece and clip' if tap else 'Paired cups'
        with (root/'CHECKS.md').open('a') as report:
            report.write(f"""
## Modular fit (studs, width x height x depth)

- [x] {side}. Standalone headset pivot at Head centre (0, 0.392, 0) m. No shell weld.
- [x] Measured cup height {height:.4f}, depth {depth:.4f}, cup stick-out {projection:.4f} beyond |X| = 0.6000 (outermost cup hardware included). {'Single insert exception.' if tap else 'Left muff measured without antenna.'}
- [x] Zero intersections with face_balaclava_bk (2 meshes). See preview_face_balaclava_bk.png.
- [x] Full assembly {dimensions(size)} against 1.85 x 1.3 x 1.45. Measurements include all bands, wiring and controls.
- [x] Lowest point {allpoints[:,1].min()/.28:.4f} above the torso boundary at -0.6000 in Head coordinates. Maximum absolute X {abs(allpoints[:,0]).max()/.28:.4f} inside 1.06.
- [x] Zero triangle intersections with the three meshes of helmet_ballistic, including rails and harness. See preview_helmet_ballistic.png and bare preview_34.png.
- [x] Factory-new finish. {surface}.
- Shell contact, accessory mounts and NVG rotation are inapplicable to the standalone headset slot.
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




