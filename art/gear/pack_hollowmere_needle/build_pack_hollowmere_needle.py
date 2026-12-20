"""Hollowmere Needle | Blender 5.3. Design coordinates: right, aft, up in studs."""
from pathlib import Path
import bpy, bmesh, json, sys
import numpy as np
from math import sin, cos, pi
from mathutils import Vector
from io_scene_fbx import parse_fbx

bpy.ops.wm.read_factory_settings(use_empty=True)
root=Path(__file__).resolve().parent
key=root.name
maps=root/'textures_pbr'
maps.mkdir(exist_ok=True)
groups={}
charts=[]
def unit(v):
    return v/np.linalg.norm(v)

# Sweep a closed section, retaining arc-length coordinates for its cut pattern.
def loft(group,kind,rows,scale=1,smooth=True):
    if kind=='plastic':group='Buckles'
    verts,faces,uvs,soft=groups.setdefault(group,([],[],[],[]))
    P=np.array(rows,float)
    n,m=P.shape[:2]
    base=len(verts)
    verts.extend(P.reshape(-1,3))
    grid=np.arange(n*m).reshape(n,m)+base
    Q=np.concatenate([P,P[:,:1]],1)
    def arc(axis):
        return np.r_[0,np.cumsum(np.linalg.norm(np.diff(Q,axis=axis),axis=2).mean(axis=1-axis))]
    u,v=arc(1),arc(0)
    ci=len(charts)
    charts.append((u[-1]*scale,v[-1]*scale,kind,Q,u/u[-1],v/v[-1]))
    for j in range(n-1):
        for i in range(m):
            a,b,c,d=grid[j,i],grid[j,(i+1)%m],grid[j+1,(i+1)%m],grid[j+1,i]
            faces.append((a,b,c,d))
            uvs.append((ci,np.array([[u[i],v[j]],[u[i+1],v[j]],[u[i+1],v[j+1]],[u[i],v[j+1]]])/[u[-1],v[-1]]))
            soft.append(smooth)
    for j in (0,-1):
        # Caps use the local cross-section plane.
        R=P[j]-P[j].mean(0)
        A=unit(R[0])
        B=unit(np.cross(unit(np.cross(R,np.roll(R,-1,0)).sum(0)),A))
        uv=R@np.array([A,B]).T
        size=np.ptp(uv,axis=0)
        faces.append(grid[j])
        uvs.append((len(charts),(uv-uv.min(0))/size))
        charts.append((*size*scale,kind,None,None,None))
        soft.append(False)

def band(group,kind,path,w,h,axis=(1,0,0),scale=.87,rounds=0):
    rows=[]
    for i,p in enumerate(np.array(path)):
        T=unit(np.subtract(path[min(i+1,len(path)-1)],path[max(i-1,0)]))
        N=unit(np.cross(T,axis))
        U=np.cross(N,T)
        W=(w[i] if isinstance(w,list) else w)/2
        H=h/2
        r=min(W,H)*.65
        section=[(-W,-H),(W,-H),(W,H),(-W,H)]
        if rounds:
            section=[(x*W,y*H) for x,y in [(cos(a*2*pi/rounds),sin(a*2*pi/rounds)) for a in range(rounds)]]
        elif h>.013:
            section=[(x*(W-r)+r*cos(a),y*(H-r)+r*sin(a)) for k,(x,y) in enumerate([(1,1),(-1,1),(-1,-1),(1,-1)]) for a in [k*pi/2,(k+1)*pi/2]]
        rows.append([p+U*x+N*y for x,y in section])
    loft(group,kind,rows,scale,rounds>0 or h>.013)
def cord(path,r,kind='cord',axis=(1,0,0)):
    band('Zip' if kind!='metal' else 'Hardware',kind,path,r*2,r*2,axis,.72,8)
def box(group,kind,x,y,z,w,d,h,scale=.85):
    band(group,kind,[(x,y,z-h/2),(x,y,z+h/2)],w,d,scale=scale)

# Width, contact face and crown of the outward panel at each elevation.
profile=np.array([
 (-1.10,.446,.66,1.055),(-1.087,.526,.605,1.109),(-1.047,.592,.558,1.151),
 (-.975,.635,.534,1.184),(-.86,.651,.526,1.204),(-.64,.66,.524,1.215),
 (-.31,.662,.524,1.218),(.04,.662,.524,1.217),(.36,.657,.524,1.211),
 (.51,.649,.525,1.201),(.64,.629,.528,1.169),(.758,.593,.54,1.112),
 (.86,.545,.562,1.031),(.931,.493,.588,.957),(.974,.438,.625,.902),
 (.991,.384,.66,.862)])
def dims(z):
    return [np.interp(z,profile[:,0],col) for col in profile.T[1:]]
def ring(z):
    w,b,f=dims(z)
    r=min(.163,(f-b)*.31)
    half=[(0,f),(.23*w,f-.001),(.47*w,f-.005),(.68*w,f-.013),(w-r,f-.021)]
    half+= [(w-r+r*sin(a),f-.021-r*(1-cos(a))) for a in np.linspace(0,pi/2,6)[1:]]
    half+= [(w,(b+f)/2),(w,b+r)]
    half+= [(w-r+r*cos(a),b+r-r*sin(a)) for a in np.linspace(0,pi/2,5)[1:]]
    half+= [(w*.46,b),(0,b)]
    return [(x,y,z) for x,y in half]+[(-x,y,z) for x,y in half[-2:0:-1]]
loft('Shell','shell',[ring(z) for z in profile[:,0]],1.03)
def face(x,z,d=0):
    side=ring(z)[:10]
    return (x,np.interp(abs(x),[p[0] for p in side],[p[1] for p in side])+d,z)
def row(z,w,d):
    return [face(x,z,d) for x in np.linspace(-w,w,15)]
for z in [.434,-.932]:
    cord(row(z,.54,.003),.006,'edge',(0,0,1))
cord(row(.862,.426,.005),.007,'edge',(0,0,1))
# Coyote loop field, binding, and embroidered signature below it.
for w,h,d,kind in [(.424,.234,.008,'edge'),(.406,.216,.018,'pile')]:
    band('Loop',kind,[face(0,z,d) for z in np.linspace(.666-h/2,.666+h/2,7)],w,.012,scale=1.35)
# Bar-tacked, slightly lifted channels.
for j,z in enumerate([.391,.225,-.056]):
    end=.494 if j==0 else .449
    for i in range(4):
        xs=np.linspace(-end+i*end/2,-end+(i+1)*end/2,7)
        band('Webbing','web',[face(x,z,.011+.018*sin(pi*k/6)**2) for k,x in enumerate(xs)],.059,.013,(0,0,1))
for s in [-1,1]:
    def side(y,z,d=.008):
        w,b,f=dims(z)
        r=min(.163,(f-b)*.31)
        return (s*(w+d-r+max(0,r*r-max(0,b+r-y)**2)**.5),y,z)
    for z in [.39,.223,-.056]:
        for y in [.601,.789]:
            band('Webbing','web',[side(y+k*.031,z,.01+.012*sin(pi*k/6)) for k in range(7)],.059,.012,(0,0,1))
    # Twin zipper tapes, with recessed coil and raised welt lips.
    track=[face(s*x,z,.009) for z,x in [(-.939,.425),(-.86,.443),(-.64,.454),(-.31,.461),(-.056,.464),(.225,.47),(.36,.474),(.51,.491),(.64,.504),(.758,.504)]]
    track.extend([(s*.513,1.011,.819),(s*.514,.96,.854),(s*.504,.889,.887),(s*.482,.816,.909),(s*.469,.75,.926)])
    band('Zip','tape',track,.092,.017)
    for dx in [-.033,.033]:
        band('Zip','trim',[(x+dx,y+.01,z) for x,y,z in track],.027,.019)
    band('Zip','coil',[(x,y+.01,z) for x,y,z in track],.018,.012,scale=1.4)
    seam=[side(y,z,.006) for z,y in [(-.94,.945),(-.64,.966),(-.31,.971),(.04,.97),(.36,.966),(.51,.951),(.64,.92),(.758,.875),(.86,.817),(.931,.788)]]
    band('Zip','trim',seam,.046,.023,(0,1,0))
    cord([(x+s*.011,y,z) for x,y,z in seam],.006,'edge',(0,1,0))
    for z in [.225,-.484]:
        band('Webbing','web',[side(1.012,z),side(1.045,z),face(s*.64,z,.012),face(s*.60,z,.014),face(s*.56,z,.012)],.093,.012,(0,0,1))
    # Oval pull loops and cast slider bridges.
    def pull(anchor,out,lateral):
        def p(a,b,c):
            return np.array(anchor)+np.array(out)*b+np.array(lateral)*a+[0,0,c]
        for w,h,b,d,kind in [(.052,.086,.01,.027,'oxide'),(.036,.054,.03,.021,'metal'),(.019,.032,.043,.008,'oxide')]:
            band('Hardware',kind,[p(0,b,-h/2),p(0,b,h/2)],w,d,lateral)
        path=[p(a,b,c) for a,b,c in [(0,.048,.013),(.044,.067,.017),(.091,.077,.009),(.112,.079,-.014),(.109,.079,-.052),(.087,.077,-.071),(.062,.073,-.069),(.035,.06,-.041),(0,.048,-.008)]]
        cord(path,.008,'cord',out)
        band('Hardware','plastic',[p(.016,.054,0),p(.052,.069,.004)],.027,.024,(0,0,1))
    pull(face(.47*s,.225,.03),(0,1,0),(s,0,0))
    if s<0:pull(side(.947,.478,.02),(-1,0,0),(0,-1,0))
    # Padded yoke tapers to adjustment webbing, returning below the torso.
    path=[(.451,.728,.756),(.579,.734,.873),(.709,.689,.98),(.747,.598,1.032),(.756,.492,1.036),(.77,.34,1.036),(.784,0,1.036),(.777,-.37,1.036),(.77,-.479,1.036),(.765,-.536,1.036),(.757,-.536,.953),(.72,-.536,.69),(.696,-.536,.396),(.704,-.536,.19),(.73,-.536,.101)]
    path=[(s*x,y,z) for x,y,z in path]
    band('Harness','edge',path,[.17,.179,.182,.194,.211,.228,.234,.236,.234,.23,.23,.242,.226,.194,.154],.043)
    band('Harness','shell',[(x,y-(.022 if z<.97 and y<0 else 0),z+(.021 if z>=.97 else 0)) for x,y,z in path],[.14,.149,.152,.164,.18,.198,.204,.206,.204,.2,.2,.212,.196,.164,.124],.014)
    band('Webbing','trim',[(s*x,y,z) for x,y,z in [(.724,-.58,.22),(.734,-.571,.084),(.741,-.527,-.061),(.734,-.527,-.46),(.705,-.527,-.926),(.696,-.527,-1.027),(.69,-.494,-1.027),(.59,.43,-1.027),(.557,.564,-1.027),(.494,.722,-.976)]],.113,.021)
    for dx in [-.076,.076]:box('Hardware','plastic',s*.733+dx,-.582,.065,.023,.042,.145)
    for z in [.003,.064,.128]:box('Hardware','plastic',s*.733,-.58,z,.151,.039,.022)
    band('Webbing','trim',[(s*.733,-.608,.091),(s*.738,-.6,.01),(s*.744,-.557,-.184)],.108,.014)
    for z in [.378,.654]:box('Webbing','trim',s*(.7 if z<.4 else .717),-.572,z,.228,.015,.054)
# Gathered stretch pocket and elastic lip.
def pocket(t,z,k):
    return (-dims(z)[0]+.018-k*(.036+.068*sin(t*pi)+.005*sin(8*pi*t)),.579+.403*t,z-.061*t-.022*sin(t*pi))
rows=[]
for z,k in [(-.931,.16),(-.894,.68),(-.82,1),(-.658,1.09),(-.47,.94),(-.361,.89)]:
    path=[pocket(t,z,k) for t in np.linspace(0,1,16)]
    rows.append(path+[(-dims(p[2])[0]+.026,p[1],p[2]) for p in path[::-1]])
loft('Stretch','knit',rows)
band('Webbing','trim',[pocket(t,-.36,.91) for t in np.linspace(0,1,16)],.069,.026,(0,0,1))
for t in [.047,.955]:
    cord([pocket(t,z,k) for z,k in [(-.927,.3),(-.89,.8),(-.82,1.1),(-.658,1.18),(-.47,1),(-.36,1)]],.008,'trim',(0,1,0))

# Shelf pack disjoint charts, rotating the long dimension along rows.
def pack(density):
    boxes=[]
    for i,(w,h,*_) in enumerate(charts):
        w,h=max(3,round(w*density)),max(3,round(h*density))
        boxes.append((min(w,h)+6,max(w,h)+6,i,w<h))
    shelves=[]
    result={}
    for h,w,i,rot in sorted(boxes,reverse=True):
        if w>1024:return
        for shelf in shelves:
            if shelf[0]+w<=1024:break
        else:
            y=sum(s[2] for s in shelves)
            if y+h>1024:return
            shelf=[0,y,h]
            shelves.append(shelf)
        result[i]=(shelf[0]+3,shelf[1]+3,w-6,h-6,rot)
        shelf[0]+=w
    return result
for density in range(285,90,-3):
    layout=pack(density)
    if layout:break
print('texels/stud',density,flush=True)
obs=[]
for group,(verts,faces,uvs,soft) in groups.items():
    name='UpperTorso_'+group
    m=bpy.data.meshes.new(name)
    m.from_pydata([(-x*.28,y*.28,(z-.2)*.28) for x,y,z in verts],[],faces)
    layer=m.uv_layers.new()
    for poly,(idx,uv),sm in zip(m.polygons,uvs,soft):
        x,y,w,h,rot=layout[idx]
        if rot:uv=uv[:,::-1]
        for li,coord in zip(poly.loop_indices,(uv*[w,h]+[x,y])/1024):layer.data[li].uv=coord
        poly.use_smooth=sm
    bm=bmesh.new()
    bm.from_mesh(m)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bm.to_mesh(m)
    bm.free()
    ob=bpy.data.objects.new(name,m)
    bpy.context.collection.objects.link(ob)
    obs.append(ob)
    ob.select_set(True)
print('triangles',sum(len(o.data.polygons) for o in obs),flush=True)

# World-space dye fields preserve the pattern over curved corners.
rng=np.random.default_rng(763)
noise_table=rng.normal(size=(64,64,64)).astype('f')
def noise(x,y,z):
    a,b,c=np.floor([x,y,z]).astype(int)
    i,j,k=np.array([x-a,y-b,z-c])
    def mix(a,b,t):return a+(b-a)*t*t*(3-2*t)
    def plane(n):
        def line(m):return mix(noise_table[a%64,m%64,n%64],noise_table[(a+1)%64,m%64,n%64],i)
        return mix(line(b),line(b+1),j)
    return mix(plane(c),plane(c+1),k)
def rgb(code):return np.array(list(bytes.fromhex(code)),float)
def dye(x,y,z):
    u,v,w=x*3.2,y*4.1,z*6.45
    def field(s,o):
        return noise(u*s+o,v*s,w*s)+.58*noise(u*s*2.7,v*s*2.7+o,w*s*2.7)+.28*noise(u*s*6+o,v*s*6,w*s*6)
    def blend(a,b,t):return a+(b-a)*np.clip(t,0,1)[...,None]
    col=blend(rgb('998963'),rgb('565d3e'),field(.7,12)*.55+.45)
    col=blend(col,blend(rgb('394e37'),rgb('68794f'),field(1,14)*.45+.45),field(1.7,23)*10-1.6)
    col=blend(col,blend(rgb('473932'),rgb('735b50'),field(.9,37)*.46+.47),field(1.45,5)*11-3.1)
    col=blend(col,rgb('362e2b'),field(2.6,17)*10-12.4)
    return blend(col,rgb('d3c9a9'),field(2.3,31)*10-15.6)
# Coverage mask of Hollowmere, set in bold sans serif.
import base64,zlib
lettering=np.frombuffer(zlib.decompress(base64.b64decode('eJxlkmlIVFEUx//3veeMjlvlGH6okPY9C8pWxZTEXBJBUGLKYIi0SSOQIiqKxCQXMgQjysiysoVKoYw+BCYxqYS41YR+CDGxKJexBZt5/94bZZzowD2Xe+7//Djn3mNnLoxIYbcCAUmRBRQcYS1y+BgyhKxIAISYdkI3CEWGptVvdMX0pazlTuntM0zJI5J9mLIekPSc/0yaWlMpvkHN2WlTApU9OhNYuic+FAYv0w9BcenLNVV4mO5CAUN4SEA4TMkxwJqMFRASZicmzdUwweFYnxAEZUf6Er3OfRoslt1+wlRDcigbXiYyBrRIXbChdWwV0p29IeLMuLXAWdFP1leRvw8AKcPkuLbfdFaS2+e/0/TlUiubSkpL7rPXiEts2ZI1wRgUeJgNiJp0WTc+5y2U0yaukNHoYORp/spJHOXwzpPsx7yJseRoB6PwiOxsCW3hsdVPmNvOKXOIuT9+LQJO8CGOepiNqGYZYB5hxAat6E7y0Cx3H86rtcAbtxWR7lHkscbonz9ZhHr1OcQm9gQHbP3d9pal2+K2FfIDotnnr8i71C7YPMynaFazZINoVxPF1+GVf16O305nBS7wgiw3M1le7HKKStVT0CvcZSGQrbo9Rzu110A832MdBwMUKdXdNv2eDXih7hcG9DIBtbzGzKbPjYxHMYuB19yNhX+cKFWfHTtutSTiDvOEyOTH/MI8y147D8smOY09kmmIScB1lnp7P6v/02bXdzMy6HKbj1MdCEaRD1Nk6YrU02u1Og8Cy/hJc+eSvfNphJU/y+rZG4H86d4jHGws+a43MucLexCr8ip8maMhgd1suEzG4Z7GNOAGOy9+46mZmRewdJH3F/jMUuQdFx0WSDIesFqYh5j2D3MkDIsayY5dQJ3G9BOBVU4O2vAXew58qw==')),dtype='uint8').reshape(11,84)
atlas=np.zeros((1024,1024,8),dtype='f')
colors=dict(trim='7a6a4c',cord='82704d',edge='574b39',tape='65543f',coil='473b2b',pile='736044',plastic='473f31',metal='766549',oxide='403929')
for idx,(x0,y0,W,H,rot) in layout.items():
    _,_,kind,P,u,v=charts[idx]
    J,I=np.mgrid[-3:H+3,-3:W+3]
    S,T=np.clip((I+.5)/W,0,1),np.clip((J+.5)/H,0,1)
    if rot:S,T=T,S
    if P is not None:
        def lookup(f,a):
            i=(np.searchsorted(a,f)-1).clip(0,len(a)-2)
            return i,((f-a[i])/(a[i+1]-a[i]))[...,None]
        i,a=lookup(S,u)
        j,b=lookup(T,v)
        X,Y,Z=((1-b)*((1-a)*P[j,i]+a*P[j,i+1])+b*((1-a)*P[j+1,i]+a*P[j+1,i+1])).transpose(2,0,1)
    else:X,Y,Z=S*.15,T*.1,S*.1
    if P is None and kind=='shell':X,Y,Z=S*.82-.41,T*.20+.66,S*0+.991
    grain=rng.normal(size=S.shape)
    metal=kind in ('oxide','metal')
    rough=108 if metal else 156 if kind=='plastic' else 231 if kind=='pile' else 209
    weave=np.cos(2.61*I)*np.sin(2.81*J)
    if kind in colors:col=rgb(colors[kind])+np.zeros((*S.shape,1))
    else:
        offset={'web':4,'shell':0,'knit':1.72}[kind]
        col=dye(X+offset,Y,Z)
        if kind=='web':col*=.73
        if kind=='shell':
            a,b=(X+.173)*84/.346,(.527-Z)*11/.045
            ink=(a>=0)&(a<84)&(b>=0)&(b<11)&(Y>1.1)
            alpha=(lettering[b.astype(int)%11,a.astype(int)%84]/255*ink)[...,None]
            shade=np.clip((.232-abs(X))*17,0,1)*np.clip((.079-abs(Z-.503))*22,0,1)*(Y>1.1)
            col*=1-.28*shade[...,None]
            col=col*(1-alpha)+rgb('cdbd9b')*alpha
    if kind=='coil':weave=np.sin(2*J)*4
    if kind in ['trim','web','tape']:weave=np.cos((J if rot else I)*2.3)*1.6
    if kind=='knit':weave=2*np.sin(1.7*I+.72*np.cos(J*1.7))*np.cos(J*1.7)
    amp=1 if metal else 2 if kind=='plastic' else 12 if kind=='pile' else 5
    L=grain*amp+weave*amp
    if kind in ['trim','web','pile','tape','edge'] and P is not None:
        d=abs(S[...,None]-u).min(2)*(H if rot else W)
        L+=np.where((d>1)&(d<2.1)&((T*(W if rot else H))%4<2.7),15,-8*np.exp(-d))
    if kind=='web':
        joint=np.minimum(T,1-T)*(W if rot else H)
        L+=np.where(joint<1.6,-24,np.where(joint<3.6,8+14*np.cos(2.6*S*(H if rot else W)),0))
    dy,dx=np.gradient(L)
    nx,ny=np.clip([-dx*2,-dy*2],-65,65)
    atlas[y0-3:y0+H+3,x0-3:x0+W+3]=np.dstack([col+L[...,None],128+nx,128+ny,128+np.sqrt(127**2-nx**2-ny**2),rough+grain*amp,np.full_like(S,212 if metal else 0)])
paths={}
images={}
for tag,data in [('BaseColor',atlas[:,:,:3]),('Normal',atlas[:,:,3:6]),('Roughness',atlas[:,:,6:7]),('Metalness',atlas[:,:,7:])]:
    path=maps/f'{key}_{tag}.png'
    paths[tag]='textures_pbr/'+path.name
    im=bpy.data.images.new(tag,1024,1024,alpha=False)
    im.colorspace_settings.name='Non-Color'
    rgba=np.ones((1024,1024,4),'f')
    rgba[:,:,:3]=data.clip(0,255)/255
    im.pixels.foreach_set(rgba.ravel())
    im.filepath_raw=str(path)
    im.file_format='PNG'
    im.save()
    images[tag]=bpy.data.images.load(str(path))
    if tag!='BaseColor':images[tag].colorspace_settings.name='Non-Color'
for ob in obs:
    mat=bpy.data.materials.new(ob.name)
    mat.use_nodes=True
    ob.data.materials.append(mat)
    tree=mat.node_tree
    bs=tree.nodes.get('Principled BSDF')
    for tag,img in images.items():
        t=tree.nodes.new('ShaderNodeTexImage')
        t.image=img
        out=t.outputs[0]
        if tag=='Normal':
            normal=tree.nodes.new('ShaderNodeNormalMap')
            tree.links.new(out,normal.inputs['Color'])
            out=normal.outputs[0]
        tree.links.new(out,bs.inputs[dict(BaseColor='Base Color',Metalness='Metallic').get(tag,tag)])
(root/'pbr.json').write_text(json.dumps({o.name:paths for o in obs},indent=2)+'\n')

def validate():
    file=str(root/(key+'.fbx'))
    bpy.ops.export_scene.fbx(filepath=file,axis_forward='-Z',axis_up='Y',use_space_transform=True,
        bake_space_transform=True,apply_unit_scale=False,global_scale=1/28,
        use_triangles=True,bake_anim=False,object_types={'MESH'},use_selection=True,path_mode='STRIP')
    data,_=parse_fbx.parse(file)
    def children(node,label):return [e for e in node.elems if e.id==label.encode()]
    def child(node,label):return children(node,label)[0]
    objs=child(data,'Objects')
    models={e.props[0]:e for e in children(objs,'Model')}
    meshes={e.props[0]:e for e in children(objs,'Geometry')}
    info={}
    uv=[]
    ts=[]
    for c in children(child(data,'Connections'),'C'):
        if c.props[1] not in meshes:continue
        model=models[c.props[2]]
        name=model.props[1].split(b'\0')[0].decode()
        geom=meshes[c.props[1]]
        props={p.props[0]:p.props[4:] for p in children(child(model,'Properties70'),'P')}
        for k,v in [(b'Lcl Translation',0),(b'Lcl Rotation',0),(b'Lcl Scaling',1)]:
            assert np.allclose(props.get(k,[v]*3),v,atol=1e-6)
        a=np.array(child(geom,'Vertices').props[0]).reshape(-1,3)
        assert np.allclose(a*.28,[(x,z,-y) for x,y,z in (v.co for v in bpy.data.objects[name].data.vertices)],atol=1e-6)
        a*=(-1,1,-1)
        ix=np.array(child(geom,'PolygonVertexIndex').props[0]).reshape(-1,3)
        assert (ix[:,2]<0).all() and (ix[:,:2]>=0).all()
        ix[:,2]=~ix[:,2]
        assert len(children(geom,'LayerElementUV'))==1
        layer=child(geom,'LayerElementUV')
        coords=np.array(child(layer,'UV').props[0]).reshape(-1,2)
        uv.extend(coords[np.array(child(layer,'UVIndex').props[0])].reshape(-1,3,2))
        info[name]=dict(part='UpperTorso',min=(a.min(0)*.28).tolist(),max=(a.max(0)*.28).tolist(),tris=len(ix))
        ts.extend(a[ix]+[0,.2,0])
    assert len(info)==len(obs) and len(ts)<15000
    rig=dict(item=key,units='m',studM=.28,axes='roblox: +X character right, +Y up, +Z back (front -Z)',bodyCentres={'UpperTorso':[0,0,0]},meshes=info)
    (root/'rig.json').write_text(json.dumps(rig,indent=2)+'\n')
    t=np.array(ts)
    def gap(center,half,r):
        q=t-center
        sep=np.maximum(q.min(1),-q.max(1))-half
        bound=np.linalg.norm(sep.clip(0),axis=1)
        print('gap',bound.min(),q[bound.argmin()],flush=True)
        assert bound.min()>0
        # Bound rounded-box distance between vertex samples and the closest
        # point on each enclosing AABB. Bisect only unresolved triangles.
        core=np.array(half)-r
        best=np.inf
        for _ in range(60):
            best=min(best,np.linalg.norm((abs(q)-core).clip(0),axis=2).min()-r)
            lb=np.linalg.norm((np.maximum(q.min(1),-q.max(1))-core).clip(0),axis=1)-r
            if best-lb.min()<.000001:return best
            q=q[lb<best-.000001]
            i=np.linalg.norm(q-np.roll(q,-1,1),axis=2).argmax(1)
            a,b,c=q[np.arange(len(q))[:,None],(i[:,None]+np.arange(3))%3].transpose(1,0,2)
            q=np.concatenate([np.stack([a,(a+b)/2,c],1),np.stack([(a+b)/2,b,c],1)])
        raise AssertionError('Distance tolerance')

    gaps=[gap([0,0,0],[1,1,.5],.065),gap([0,1.6,0],[.6]*3,.22)]+[gap([s*1.5,0,0],[.5,1,.5],.075) for s in [-1,1]]
    print('dimensions',t.min((0,1)),t.max((0,1)),flush=True)
    U=np.array(uv)
    assert U.min()>=0 and U.max()<=1
    lo,hi=U.min(1),U.max(1)
    pairs=[]
    for i in range(len(U)):
        j=np.where((lo[i+1:,0]<hi[i,0])&(lo[i+1:,1]<hi[i,1])&(hi[i+1:,0]>lo[i,0])&(hi[i+1:,1]>lo[i,1]))[0]
        pairs.extend((i,k+i+1) for k in j)
    A,B=U[np.array(pairs)].transpose(1,0,2,3)
    edges=np.concatenate([np.roll(p,1,1)-p for p in (A,B)],1)
    normals=edges[:,:,::-1]*[1,-1]
    aa,bb=[p@normals.transpose(0,2,1) for p in (A,B)]
    overlap=(np.minimum(aa.max(1),bb.max(1))-np.maximum(aa.min(1),bb.min(1))>1e-13).all(1)
    print('UV overlaps',sum(overlap),np.array(pairs)[overlap][:10],flush=True)
    assert not overlap.any() and min(gaps)>0
    size=np.ptp(t.reshape(-1,3),0)
    shell=info['UpperTorso_Shell']
    body=(np.array(shell['max'])-shell['min'])/.28
    report=['# Hollowmere Needle fit and export','','Blender 5.3 FBX readback in studs at 0.28 m per stud. The torso centre is 0.2 studs below the UpperTorso origin.','','| Measurement | Studs |','|---|---:|']
    for label,values in [('Shell',body),('With harness and fittings',size)]:
        report.extend(f'| {label} {axis} | {v:.3f} |' for axis,v in zip(['width','height','depth'],values))
    report.append(f'| Shell below torso bottom | {-1-t[:,:,1].min():.3f} |')
    report.extend(f'| {label} clearance | {v:.4f} |' for label,v in zip(['Torso','Head','Left arm','Right arm'],gaps))
    report.extend(['', 'Zero body intersections in the neutral pose. Triangle bounds clear even the unrounded boxes. Minimum distances use adaptive triangle subdivision to 0.000001 stud tolerance against rounded boxes with torso, arm and head radii of 0.065, 0.075 and 0.22 studs respectively. The torso is 2 × 2 × 1, each arm 1 × 2 × 1 and the head a 1.2 cube.', '', '| Mesh | Triangles |','|---|---:|'])
    report.extend(f"| {k} | {v['tris']} |" for k,v in info.items())
    report.extend([f'| Total | {len(t)} |','','Identity transforms, one UV set per mesh. Zero positive-area UV overlaps across the shared atlas, tested on exported triangles using separating axes. All four PBR maps are 1024 × 1024.'])
    (root/'CHECKS.md').write_text('\n'.join(report)+'\n',encoding='utf8')

def render():
    sc=bpy.context.scene
    sc.render.engine='CYCLES'
    sc.cycles.samples=7
    sc.cycles.use_denoising=True
    sc.cycles.max_bounces=3
    sc.view_settings.exposure=-1.49
    sc.render.resolution_x=sc.render.resolution_y=800
    sc.render.resolution_percentage=100
    sc.world=bpy.data.worlds.new('Studio')
    sc.world.color=(.24,.26,.29)
    def aim(o,target):o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
    for pos,power,r in [((.65,.85,1.15),48,.95),((-1,.4,.45),22,.72),((-.15,-1,.88),58,.65),((0,.99,-.12),11,.55)]:
        bpy.ops.object.light_add(type='AREA',location=pos)
        l=bpy.context.object
        l.data.energy=power
        l.data.shape='DISK'
        l.data.size=r
        aim(l,(0,0,0))
    def block(x,y,z,w,d,h,r,color=(.095,.123,.093)):
        bpy.ops.mesh.primitive_cube_add(size=1,location=(x*.28,y*.28,(z-.2)*.28))
        o=bpy.context.object
        o.dimensions=Vector((w,d,h))*.28
        bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
        mod=o.modifiers.new('Round','BEVEL')
        mod.width=r*.28
        mod.segments=8
        o.modifiers.new('Normals','WEIGHTED_NORMAL')
        mat=bpy.data.materials.new('Stand-in')
        mat.use_nodes=True
        mat.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*color,1)
        o.data.materials.append(mat)
    block(0,0,0,2,1,2,.065)
    for s in [-1,1]:block(s*1.5,0,0,1,1,2,.075)
    block(0,0,1.6,1.2,1.2,1.2,.22,(.86,.57,.41))
    bpy.ops.object.camera_add()
    cam=sc.camera=bpy.context.object
    cam.data.type='ORTHO'
    (root/'previews').mkdir(exist_ok=True)
    for view,vec,target,size in [('34',(.745,1,.134),(.042,.22,-.059),2.40),('front',(0,-1,0),(0,0,.043),4.3),('left',(1,0,0),(0,.084,.08),3.7),('back',(0,1,0),(0,0,.043),4.3),('closeup',(.38,1,.32),(0,.225,-.069),2.49)]:
        if view=='closeup':
            for o in sc.objects:
                if o.type=='MESH' and o not in obs:o.hide_render=True
        cam.data.ortho_scale=size*.28
        cam.location=Vector(target)+Vector(vec)*2
        aim(cam,target)
        sc.render.filepath=str(root/'previews'/f'preview_{view}.png')
        bpy.ops.render.render(write_still=True)
        if 'draft' in sys.argv:break
validate()
if "check" not in sys.argv:render()
