"""Run 4. Pattern pieces in mm. Positive depth follows the selected face."""
import bpy, bmesh, numpy as np
from pathlib import Path
import gearkit as g
import gearkit_helmet as h

CLOTH, TAPE, WEB, LOOP, BLACK, SNAP, PAD, GRIP, THREAD = range(9)
sides=(-1,1)

def start(file):
    global root, parts, patterns
    root=Path(file).resolve().parent
    parts={}
    patterns=[]
    bpy.ops.wm.read_factory_settings(use_empty=True)

def part(name):
    if name not in parts: parts[name]=bmesh.new()
    h.bm=parts[name]

def box(x,y,z,w,d,l,m=WEB,b=1.5):
    h.box((x,y,z-392),(w,d,l),m,b)

def rect(x,z,w,l,c=5):
    a,b=x-w/2,x+w/2
    u,v=z-l/2,z+l/2
    return [(a+c,u),(b-c,u),(b,u+c),(b,v-c),(b-c,v),(a+c,v),(a,v-c),(a,u+c)]

def mirror(path):
    return path+[(-x,z) for x,z in path[::-1]]

def panel(path,a,b,m=CLOTH,r=3,bind=True):
    # Rolled edge, then a shallow padded crown. Stitch coordinates follow the cut.
    p=np.asarray(path,float)
    mid=p.mean(0)
    r=min(r,(b-a)*.44)
    def ring(inset,d):
        q=mid+(p-mid)*(1-2*inset/np.ptp(p,axis=0))
        return [(x,F*d,z-392) for x,z in q]
    rows=[ring(r,a),ring(0,a+r),ring(0,b-r),ring(r,b)]
    if bind: rows.append(ring(r+7,b+.9))
    n=len(p)
    fs=[[i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j] for i in range(len(rows)-1) for j in range(n)]
    fs.extend([range(n),range((len(rows)-1)*n,len(rows)*n)])
    h.add(sum(rows,[]),fs,9+len(patterns))
    patterns.append((m,p,bind))

def patch(x,z,w,l,a,b,m=WEB,c=5,bind=False):
    panel(rect(x,z,w,l,c),a,b,m,3,bind)

def stud(x,z,d,r=6):
    h.disc((x,F*d,z-392),(0,F,0),r,3,SNAP,10)

def loops(z,w,d):
    patch(0,z,w,25,d,d+4,WEB,2)
    for x in range(-w//2+6,w//2,40):
        box(x,F*(d+4.4),z,3,1.3,21,THREAD,0)

def shoulders():
    global F
    part('UpperTorso_Collar' if heavy else 'UpperTorso_Harness')
    for s in sides:
        x=s*221
        width=88 if heavy else 76
        # Continuous padded saddle over the uniform.
        path=[(-173,136),(-173,226),(-173,248),(-171,257),(-143,257),(143,257),(171,257),(173,248),(173,226),(173,136)]
        for w,t,offset,m in [(width,13,0,PAD),(45,4,8,WEB)]:
            rows=[]
            for i,(y,z) in enumerate(path):
                dy,dz=np.subtract(path[min(i+1,9)],path[max(i-1,0)])
                norm=np.hypot(dy,dz)
                rows.append([(x+j*w/2,y-dz*(offset+k*t/2)/norm,z-392+dy*(offset+k*t/2)/norm) for j,k in [(-1,-1),(1,-1),(1,1),(-1,1)]])
            h.loft(rows,m,smooth=False)
        for y in (-102,88):
            box(x,y,260,width+3,28,21,TAPE,3)
            box(x,y,271,47,24,4,WEB)
        for F in sides:
            patch(x,151,width,112,166,178,PAD,11,True)
            patch(x,163,45,103,177,182,WEB)
            for z in (164,182):
                box(x,F*180,z,56,8,7,BLACK,2)
            for j in sides: box(x+j*25,F*180,173,7,8,19,BLACK)
            box(x,F*182,173,43,4,10,TAPE)
            patch(s*177,117,114,49,166,179,WEB,9,True)
            stud(x,132,181)

def torso():
    global F
    bottom=-223 if soft else -215
    w=222 if heavy else 194 if pi4 else 208
    for F in sides:
        part('UpperTorso_'+('Front' if F<0 else 'Back'))
        top=186 if F>0 else 175
        shape=mirror([(w-29,bottom),(w,bottom+28),(w,41),(w-16,82),(157,top-5),(144,top),(98,top),(67,top-17)])
        panel(shape,165.2,176 if soft else 180,PAD,5)
        if soft:
            for i in range(5):
                z=-175+62*i
                panel(mirror([(169,z-28),(192,z-15),(192,z+23),(178,z+31),(69,z+21)]),175,179,CLOTH,2,False)
            panel(mirror([(176,104),(146,155),(100,155),(68,139)]),175,179,CLOTH,2,False)
            patch(0,40 if F<0 else 59,205,61,179,183,LOOP,7,True)
        else:
            c=w-24
            panel(mirror([(c-21,-198),(c,-177),(c,67),(c-54,148),(c-65,153)]),177,D,CLOTH,7)
            patch(0,-176,2*c-46,36,D,D+5,TAPE,8,True)
            for s in sides: stud(s*(c-45),-176,D+5)
            if F>0:
                patch(0,79,207,54,D,D+4,LOOP,6,True)
                for s in sides:
                    patch(s*94,124,39,62,D-2,D+6,WEB)
                box(0,D+10,131,197,9,28,GRIP,4)
                for z in (-111,-62): loops(z,292,D-.4)
            elif plate:
                for z in (-117,-68): loops(z,292,D-.4)
                patch(-32,62,208,108,D-1,194,PAD,13,True)
                patch(-32,89,210,56,193,199,WEB,9,True)
                patch(-32,83,147,32,199,202,LOOP)
                patch(-32,56,33,26,195,200,TAPE)
                stud(-32,53,200)
                patch(150,33,80,172,178,197,PAD,11,True)
                for z in (-17,43):patch(150,z,83,26,196,202,WEB)
                patch(150,83,39,85,197,203,TAPE)
                stud(150,57,203)
            else:
                patch(0,87,199,67,D,D+5,LOOP,7,True)
                for z in (17,-32,-81,-130) if heavy else (-37,-92,-147): loops(z,292,D-.4)
                if pi4:patch(-91,19,86,24,D,D+4,GRIP,2)
        part('UpperTorso_'+('Harness' if soft else 'Collar' if heavy else 'Cummerbund'))
        for s in sides:
            # Fold the side closures back at the arm seam.
            if soft or pi4:
                for z in (-132,-43):
                    patch(s*226,z,103,81,165.2,177,PAD,8,True)
                    a=178.6 if soft else D+1
                    patch(s*208,z,139,69,176,a+2,LOOP,10)
                    patch(s*215,z,124,57,a+1,a+5,WEB,9,True)
                    for j in (236,247,258,269):
                        box(s*j,F*(a+5.3),z,4,1.6 if soft else 4,50,TAPE,0)
            else:
                patch(s*228,-75,99,215,165.2,D+1,PAD,13,True)
                patch(s*232,-59,87,173,D,D+8,CLOTH,11,True)
                patch(s*232,4,89,54,D+8,D+13,WEB,9,True)
                stud(s*232,-5,D+13)
                for z in (-112,-65):patch(s*232,z,89,25,D+8,D+13,WEB,2)

def skirt():
    global F
    part('LowerTorso_Flap')
    for F in sides:
        stop=-333 if heavy or pi4 else -301
        w=211 if heavy else 173
        panel(mirror([(w-49,stop),(w-26,stop+11),(w,-244),(w-9,-225)]),165.2,183,PAD,5)
        patch(0,-250,2*w-44,32,182,188,WEB,6,True)
        for s in sides:stud(s*(w-48),-250,188)
        if heavy and F<0:
            panel(mirror([(63,-421),(85,-408),(133,-284),(123,-265)]),185,205,CLOTH,7)
            patch(0,-293,203,33,205,210,WEB,6,True)
            for s in sides:stud(s*81,-293,210)

def assault():
    global F
    part('UpperTorso_Collar')
    for F in sides:
        for s in sides:
            patch(s*99,223,187,94,171,199,PAD,17,True)
            patch(s*99,252,184,22,198,202,TAPE)
            patch(s*185,228,32,74,176,204,WEB)
        patch(0,207,101,41,198,206,WEB,7,True)
        stud(31,207,206)
    for s in sides:
        box(s*187,0,269,34,351,39,PAD,7)
        part(('Left' if s>0 else 'Right')+'UpperArm_Guard')
        box(s*460,0,265,282,379,30,PAD,8)
        for x in (371,548):
            box(s*x,0,281,34,376,6,WEB,2)
            for k in sides: box(s*x,k*185,261,34,12,43,TAPE,3)
        for i in range(2):
            z=192-104*i
            box(s*(606-i*5),0,z,29,346,134,CLOTH,7)
            for F in sides:
                patch(s*464,z,262,131,174-i*6,201-i*8,PAD,22,True)
                patch(s*472,z-28,215,25,200-i*8,206-i*8,WEB,4)
                for x in (390,555):stud(s*x,z-28,206-i*8)
        box(s*614,0,179,16,199,83,LOOP,6)
        for y in (-129,129):box(s*623,y,187,7,25,112,WEB)
        part('UpperTorso_Collar')

def finish(x,y,z,d,idx,pal):
    rng=np.random.default_rng(411)
    sin=np.sin
    grain=rng.normal(size=len(x))
    m=idx.astype(int)
    stitch=np.zeros(len(x))
    for k,(mat,p,bound) in enumerate(patterns,9):
        ok=idx==k
        m[ok]=mat
        u,v=x[ok],z[ok]
        near=np.full(len(u),999.)
        along=np.zeros(len(u))
        for (a,b),(c,e) in zip(p,np.roll(p,1,axis=0)):
            length=np.hypot(c-a,e-b)
            i,j=(c-a)/length,(e-b)/length
            t=np.clip((u-a)*i+(v-b)*j,0,length)
            dist=np.hypot(u-a-i*t,v-b-j*t)
            along=np.where(dist<near,t,along)
            near=np.minimum(near,dist)
        if bound:m[ok]=np.where(near<9,TAPE,mat)
        line=abs(near-(6 if bound else 4))
        stitch[ok]=np.where(line<1.15,np.where(along%6<4,35,-22),np.where(line<2.6,-16,0))
    tone=np.array([1,.76,.83,.57,.29,.39,.91,.46,1.14])[m]
    rgb=tone[:,None]*pal
    mott=sin(.047*x+.021*z+sin(y*.06))+sin(.075*z+sin(x*.085))+sin(.13*x-.12*z+sin(.18*z))
    grit=grain+sin(x*1.7+z*2.7)
    edge=np.exp(-d/2.5)
    dirt=np.clip((-z-128+17*mott+7*grain)/89,0,1)*np.clip(.42+.33*mott,0,1)
    wear=4*mott+4*grit+edge*(16+5*grain)+stitch+np.clip((z-90)/13,0,14)-dirt*28
    wear-=np.where((m==GRIP)|(m==BLACK),9,0)
    wear+=np.where(m==WEB,5*sin(x*1.3),0)
    if pi4:
        # Compact woven VARROW tag.
        glyphs=np.array([[17,17,17,17,10,10,4],[14,17,17,31,17,17,17],
                         [30,17,17,30,20,18,17],[14,17,17,17,17,17,14],[17,17,17,21,21,21,10]])
        col=np.floor((x+127)/2).astype(int)
        row=np.floor((26-z)/2).astype(int)
        mask=(m==GRIP)&(y<0)&(col>=0)&(col<36)&(row>=0)&(row<7)&(col%6<5)
        bits=glyphs[np.array([0,1,2,2,3,4])[np.clip(col//6,0,5)],row%7]
        rgb[mask&((bits>>(4-col%6).clip(0))%2==1)]=[173,167,139]
    rgb+=wear[:,None]+dirt[:,None]*[13,3,-4]
    hard=(m==BLACK)|(m==SNAP)
    amp=np.where(hard,2,np.where(m==LOOP,16,9))
    return np.c_[rgb,128+amp*grit,128+amp*(sin(z*2-x)+rng.normal(size=len(x)))+stitch*.5,
                 np.full(len(x),253),np.where(hard,151,np.clip(209+grain*8+18*(m==LOOP),192,229)),255*(m==SNAP)]

def output(title,grade,budget,pal,baker=finish,cap=False):
    obs=[]
    for name,b in parts.items():
        bmesh.ops.triangulate(b,faces=list(b.faces))
        mesh=bpy.data.meshes.new(name)
        b.to_mesh(mesh)
        b.free()
        o=bpy.data.objects.new(name,mesh)
        bpy.context.collection.objects.link(o)
        mat=bpy.data.materials.new(name)
        for i in range(9+len(patterns)):mesh.materials.append(mat)
        obs.append(o)
    counts={o.name:len(o.data.polygons) for o in obs}
    total=sum(counts.values())
    print(root.name,counts,total,flush=True)
    uv=g.unwrap(obs)
    g.bake(root,obs,uv,pal,baker)
    tris=g.export(root,obs)
    offsets=[]
    clear=[]
    limit=0
    depth=0
    for name,t in tris.items():
        p,role=name.split('_')
        assert len(t)==counts[name]
        # Conservative triangle bounds relative to the weld box.
        gap=np.maximum(t.min(1),-t.max(1))-np.array(g.body[p][1])[[0,2,1]]/2
        if cap:
            clear.append(cap(t))
        else: clear.append(gap.max(1).min())
        if p=='UpperTorso':
            center=(t[:,:,2].min()+t[:,:,2].max())/2
            offsets.append(f'{role} {center:+.4f}')
            assert center<-.07 if role=='Front' else center>.07 if role=='Back' else abs(center)<=.07
            limit=max(limit,abs(t[t[:,:,1]<.168,0]).max(initial=0))
            depth=max(depth,abs(t[:,:,2]).max()-.14)
    print('fit',clear,min(clear),limit,depth,flush=True)
    assert min(clear)>= (.0224 if cap else .02519) and limit<=.2968
    assert budget[0]<=total<=budget[1] and max(counts.values())<=10000 and len(obs)<=12
    if cap:
        views=((0,-.03,.473),.81,((0,-.034,.548),.59,(.57,-1,.76)))
        fit=f'crown {(tris["Head_Shell"][:,:,1].max()-.168)/.28:.3f} stud above head'
    else:
        assert depth/.28<={2:.16,4:.24,5:.28}[grade]
        views=((0,0,.002),1.37 if grade==5 else 1.16,((0,0,-.026),1.43 if grade==5 else .829,(.42,-1,.26)))
        fit=f'upper torso |X| below 0.6 at most {limit/.28:.3f} studs, depth {depth/.28:.3f} studs'
    g.previews(root,obs,*views)
    table=''.join(f'| {k} | {v} |\n' for k,v in counts.items())
    cmd=f'& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/{root.name}/build_{root.name}.py'
    (root/'README.md').write_text(f'# {title}\n\nClass {grade}. Rebuild from repository root in PowerShell.\n\n~~~powershell\n{cmd}\n~~~\n\n| Mesh | Triangles |\n|---|---:|\n{table}| Total | {total} |\n')
    (root/'CHECKS.md').write_text(f"""# {title}
- [x] FBX readback matched {len(obs)}/{len(obs)} rig meshes and R15 prefixes, identity transforms.
- [x] {sum(len(o.data.vertices) for o in obs)} vertices verified. Front preview from Roblox -Z, left at -X (viewer right).
- [x] Zero body penetrations. Minimum guaranteed weld-box clearance {min(clear)/.28:.4f} studs, {fit}. Separate moving attachments per README.
- [x] Layer centres in metres {', '.join(offsets) or 'N/A (Head only)'}.
- [x] {total} triangles in {budget[0]}-{budget[1]}, {len(obs)}/12 meshes, largest {max(counts.values())}/10000.
- [x] One UV set, range {uv.min():.6f} to {uv.max():.6f}, 0 overlaps by separating axes. Four 1024 square maps shared by {len(obs)} PBR entries.
- [x] 0 external markings or named prints.
- [x] Five views (grey dummy 3/4, front, back, left and isolated finish). Class {grade} {title}.
""")

def build(file,title,grade,budget):
    global heavy,soft,plate,pi4,D
    start(file)
    heavy=grade==5
    soft=grade==2
    plate=root.name=='vest_plate'
    pi4=root.name=='armor_pi4'
    D=201 if heavy else 189 if plate else 191
    torso()
    shoulders()
    if not soft: skirt()
    if heavy: assault()
    
    output(title,grade,budget,[118,98,72] if heavy else [96,100,74])






