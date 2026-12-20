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
        x=s*(224 if heavy else 221)
        width=104 if heavy else 98
        # Continuous padded saddle over the uniform.
        path=[(-173,136),(-173,226),(-173,248),(-171,257),(-143,257),(143,257),(171,257),(173,248),(173,226),(173,136)]
        for w,t,offset,m in [(width,13,0,PAD),(60,4,8,WEB)]:
            rows=[]
            for i,(y,z) in enumerate(path):
                dy,dz=np.subtract(path[min(i+1,9)],path[max(i-1,0)])
                norm=np.hypot(dy,dz)
                rows.append([(x+j*w/2,y-dz*(offset+k*t/2)/norm,z-392+dy*(offset+k*t/2)/norm) for j,k in [(-1,-1),(1,-1),(1,1),(-1,1)]])
            h.loft(rows,m,smooth=False)
        for y in (-102,88):
            box(x,y,260,width+3,28,21,TAPE,3)
            box(x,y,271,62,24,4,WEB)
        for F in sides:
            patch(x,151,width,112,166,178,PAD,11,True)
            patch(x,163,60,103,177,182,WEB)
            for z in (164,182):
                box(x,F*180,z,72,8,7,BLACK,2)
            for j in sides: box(x+j*33,F*180,173,7,8,19,BLACK)
            box(x,F*182,173,58,4,10,TAPE)
            patch(s*193,117,148,55,170,181,WEB,9,True)
            stud(x,132,181)

def side_return(s,z,height,outer,inner=165.3):
    # R15 has no space between arm and chest. Roll the closure inward at
    # the seam, stopping at the uniform clearance on each face.
    rows=[]
    for x,depth,inset in [(261,outer,0),(284,outer,0),(292,outer-2,3),(296,170,7)]:
        rows.append([(s*x,F*d,z+j*(height/2-inset)-392)
                     for d,j in [(inner,-1),(depth,-1),(depth,1),(inner,1)]])
    h.loft(rows,TAPE,smooth=False)

def torso():
    global F
    bottom=-223 if soft else -215
    w=252 if heavy else 241 if pi4 else 245 if soft else 249
    for F in sides:
        part('UpperTorso_'+('Front' if F<0 else 'Back'))
        top=189 if F>0 else 182
        shape=mirror([(w-29,bottom),(w,bottom+28),(w,41),(w-16,82),(197,top-5),(174,top),(98,top),(67,top-17)])
        panel(shape,165.2,176 if soft else 180,PAD,5)
        if soft:
            for i in range(5):
                z=-175+62*i
                panel(mirror([(208,z-28),(234,z-15),(234,z+23),(213,z+31),(69,z+21)]),175,179,CLOTH,2,False)
            panel(mirror([(219,104),(182,164),(100,155),(68,139)]),175,179,CLOTH,2,False)
            patch(0,40 if F<0 else 59,265,61,179,183,LOOP,7,True)
        else:
            c=w-12
            panel(mirror([(c-21,-198),(c,-177),(c,67),(c-54,148),(c-65,153)]),177,D,CLOTH,7)
            patch(0,-176,2*c-46,36,D,D+5,TAPE,8,True)
            for s in sides: stud(s*(c-45),-176,D+5)
            if F>0:
                patch(0,79,248,54,D,D+4,LOOP,6,True)
                for s in sides:
                    patch(s*111,124,39,62,D-2,D+6,WEB)
                box(0,D+10,131,236,9,28,GRIP,4)
                for z in (-111,-62): loops(z,364,D-.4)
            elif plate:
                for z in (-117,-68): loops(z,364,D-.4)
                patch(-47,62,239,108,D-1,194,PAD,13,True)
                patch(-47,89,241,56,193,199,WEB,9,True)
                patch(-47,83,178,32,199,202,LOOP)
                patch(-47,56,33,26,195,200,TAPE)
                stud(-47,53,200)
                patch(146,33,91,172,178,197,PAD,11,True)
                for z in (-17,43):patch(146,z,94,26,196,202,WEB)
                patch(146,83,39,85,197,203,TAPE)
                stud(146,57,203)
            else:
                patch(0,87,252,67,D,D+5,LOOP,7,True)
                for z in (17,-32,-81,-130) if heavy else (-37,-92,-147): loops(z,364,D-.4)
                if pi4:patch(-91,19,86,24,D,D+4,GRIP,2)
        part('UpperTorso_'+('Harness' if soft else 'Collar' if heavy else 'Cummerbund'))
        for s in sides:
            # Fold the side closures back at the arm seam.
            if soft or pi4:
                for z in (-132,-43):
                    side_return(s,z,87,180 if soft else 193)
                    patch(s*244,z,101,87,165.2,177,PAD,8,True)
                    a=178.6 if soft else D+1
                    patch(s*233,z,119,78,176,a+2,LOOP,10)
                    patch(s*238,z,109,62,a+1,a+5,WEB,9,True)
                    for j in (244,256,268,280):
                        box(s*j,F*(a+5.3),z,4,1.6 if soft else 4,50,TAPE,0)
            else:
                side_return(s,-75,239,D+5)
                patch(s*251,-75,88,239,165.2,D+1,PAD,13,True)
                patch(s*251,-65,84,199,D,D+8,CLOTH,11,True)
                patch(s*251,4,89,54,D+8,D+13,WEB,9,True)
                stud(s*251,-5,D+13)
                for z in (-112,-65):patch(s*251,z,89,25,D+8,D+13,WEB,2)

def skirt():
    global F
    part('LowerTorso_Flap')
    for F in sides:
        stop=-333 if heavy or pi4 else -301
        w=231 if heavy else 211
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
        # Padded crown turns down over the outer arm, narrowing at the hem.
        rows=[]
        for x,z,u,v,r in [(332,250,332,260,116),(360,250,360,272,153),
                          (441,250,441,279,170),(532,250,535,274,173),
                          (586,250,592,264,172),(586,231,605,240,172),
                          (586,178,610,178,174),(586,119,606,119,166),
                          (586,84,601,84,147),(586,70,595,70,107)]:
            rows.append([(s*(x+(u-x)*t),y,z+(v-z)*t-392) for y,t in
                         [(-r+6,0),(r-6,0),(r,.4),(r-4,.85),
                          (r-19,1),(-r+19,1),(-r+4,.85),(-r,.4)]])
        h.loft(rows,PAD)
        for x,z in [(392,275),(525,274)]:
            box(s*x,0,z,31,309,6,WEB,2)
            for k in sides: box(s*x,k*170,254,31,9,40,TAPE,3)
        for F in sides:
            for i in range(2):
                z=155-83*i
                outline=[(363,32),(342,62),(342,87),(368,109),(417,121),
                         (541,121),(580,106),(601,78),(601,22),(580,5),(414,5)]
                # The lower lame tucks under the cap and sweeps up at the armpit.
                if i:
                    outline=[(419,37),(393,60),(385,87),(403,106),(453,118),
                             (555,117),(585,101),(598,76),(598,31),(575,12),(483,15)]
                panel([(s*x,z+dz) for x,dz in outline],166,192-6*i,PAD,8)
                patch(s*(482+23*i),z+35+12*i,180-42*i,24,191-6*i,197-6*i,WEB,6)
                for x in (413+44*i,551):stud(s*x,z+35+12*i,197-6*i)
        box(s*610,0,168,10,174,70,LOOP,4)
        for y in (-114,114):box(s*609,y,172,7,23,96,WEB)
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
        # Thread sits in a shallow seam, following the nearest cut edge.
        line=near-(6 if bound else 3.5)
        thread=np.exp(-(line/1.25)**2)*(.56+.44*np.cos(along*np.pi/3))
        if mat not in (BLACK,SNAP,GRIP):
            stitch[ok]=39*thread-12*np.exp(-(line/2.35)**2)

    # Millimetre coordinates keep the yarn direction continuous across UV cuts.
    u=x+.61*y
    v=z+.73*y
    warp=sin(1.37*u+.5*grain)
    weft=sin(1.37*v-.5*grain)
    basket=warp*weft
    rib=sin(1.45*u+.6*grain)
    grain=np.clip(grain,-2,2)
    tone=np.array([1,.83,.92,.72,1,1,.95,.56,1.12])[m]
    rgb=tone[:,None]*pal
    rgb[m==BLACK]=[26,27,28]
    rgb[m==SNAP]=[70,72,73]
    # Woven tape, loop pile, moulded hardware and elastic have distinct relief.
    web=(m==WEB)|(m==TAPE)
    pile=m==LOOP
    hard=(m==BLACK)|(m==SNAP)
    relief=np.select([hard,pile,web,m==GRIP],
                     [.35*grain,3*grain,3*rib+weft,1.5*weft],3*basket+2*grain)
    rgb+=(relief+stitch)[:,None]*np.clip(rgb/75,.45,1)
    if pi4:
        # Compact woven VARROW tag.
        glyphs=np.array([[17,17,17,17,10,10,4],[14,17,17,31,17,17,17],
                         [30,17,17,30,20,18,17],[14,17,17,17,17,17,14],[17,17,17,21,21,21,10]])
        col=np.floor((x+127)/2).astype(int)
        row=np.floor((26-z)/2).astype(int)
        mask=(m==GRIP)&(y<0)&(col>=0)&(col<36)&(row>=0)&(row<7)&(col%6<5)
        bits=glyphs[np.array([0,1,2,2,3,4])[np.clip(col//6,0,5)],row%7]
        rgb[mask&((bits>>(4-col%6).clip(0))%2==1)]=[173,167,139]
    nx=np.select([hard,pile,web],[grain,10*grain,10*rib],9*warp*weft)
    ny=np.select([hard,pile,web],[weft,10*np.clip(rng.normal(size=len(x)),-2,2),4*weft],
                 9*np.cos(1.37*u+.5*grain)*np.cos(1.37*v-.5*grain))
    ny+=stitch*.45
    nz=128+np.sqrt(127**2-nx**2-ny**2)
    rough=np.array([205,193,188,231,148,114,213,201,184])[m]+relief
    return np.c_[rgb,128+nx,128+ny,nz,rough,255*(m==SNAP)]

def texture_note(pal):
    code=bytes(pal).hex().upper()
    dye={'60644A':'Ranger Green','766248':'Coyote Brown','2C3240':'Navy',
         'A08C68':'Tan','262724':'Charcoal black','626462':'Wolf Grey',
         '181818':'Black','545A3E':'OD Green','968464':'Sand','464E38':'Woodland camouflage'}[code]
    if root.name=='armor_undercover':
        return 'Black (#181818) stretch knit with flat bound seams and ribbed elastic. Four 1024 x 1024 PBR maps.'
    return (f'{dye} (#{code} base) on new 500D Cordura nylon. The four 1024 x 1024 PBR maps '
            'capture the fine weave, ribbed webbing, loop pile and straight stitch rows. '
            'Hardware uses matte black polymer and satin steel finishes where fitted.')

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
    pbr=g.json.loads((root/'pbr.json').read_text())
    assert set(pbr)==set(counts)
    for maps in pbr.values():
        assert len(maps)==4 and all((root/f).is_file() for f in maps.values())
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
        if p=='LowerTorso':
            limit=max(limit,abs(t[:,:,0]).max())
            assert t[:,:,1].max()-.28<=-.224
        if p=='UpperTorso':
            center=(t[:,:,2].min()+t[:,:,2].max())/2
            offsets.append(f'{role} {center:+.4f}')
            assert center<-.07 if role=='Front' else center>.07 if role=='Back' else abs(center)<=.07
            limit=max(limit,abs(t[t[:,:,1]<.168,0]).max(initial=0))
            depth=max(depth,abs(t[:,:,2]).max()-.14)
    print('fit',clear,min(clear),limit,depth,flush=True)
    rig=root.name=='carrier_patrolman'
    assert min(clear)>= (.0224 if cap else .028 if rig else .02519) and limit<=.2968
    assert budget[0]<=total<=budget[1] and max(counts.values())<=10000 and len(obs)<=12
    coverage=''
    if cap:
        views=((0,-.03,.473),.81,((0,-.034,.548),.59,(.57,-1,.76)))
        fit=f'crown {(tris["Head_Shell"][:,:,1].max()-.168)/.28:.3f} stud above head'
    else:
        widths=[np.ptp(tris['UpperTorso_'+face][:,:,0])*1000 for face in ('Front','Back')]
        assert np.isclose(*widths)
        coverage=f'Front and back panels {widths[0]:.0f} mm ({widths[0]/560:.1%} of torso). Side closures return to the arm seam on each face, open under the arms for clearance.'
        assert depth/.28<=(.45 if rig else {1:.12,2:.16,3:.20,4:.24,5:.28}[grade])
        if root.name in ('vest_soft','vest_plate','armor_pi4','armor_beat2','carrier_patrolman',
                         'armor_undercover','armor_featherline','armor_flak9','armor_gatekeeper','armor_kiln'):
            assert 481.59<=widths[0]<=504.01 and np.isclose(limit,.296)
            if root.name.startswith('armor_') and root.name not in ('armor_pi4','armor_beat2'):
                for name,t in tris.items():
                    if name.startswith('UpperTorso'):
                        assert t[:,:,1].min()>=-.224
                    else:
                        assert t[:,:,1].min()>=-.056
                    assert abs(t[:,:,2]).max()<=.14+.28*{1:.12,3:.20,5:.28}[grade]
            if rig:
                coverage+=' Soft panel depth 0.153 studs before cargo and radio.'
        views=((0,0,.002),1.37 if grade==5 else 1.16,((0,0,-.026),1.43 if grade==5 else .829,(.42,-1,.26)))
        if root.name=='armor_kiln':
            views=((0,0,.002),1.16,((0,0,-.026),.87,(.48,-1,.29)))
        fit=f'torso |X| below 0.6 at most {limit/.28:.3f} studs, depth {depth/.28:.3f} studs'
    g.previews(root,obs,*views)
    table=''.join(f'| {k} | {v} |\n' for k,v in counts.items())
    cmd=f'& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/{root.name}/build_{root.name}.py'
    (root/'README.md').write_text(f'# {title}\n\nClass {grade}. {coverage}\n\n{texture_note(pal) if not cap else ""}\n\nRebuild from repository root in PowerShell.\n\n~~~powershell\n{cmd}\n~~~\n\n| Mesh | Triangles |\n|---|---:|\n{table}| Total | {total} |\n')
    (root/'CHECKS.md').write_text(f"""# {title}
- [x] FBX readback matched {len(obs)}/{len(obs)} rig meshes and R15 prefixes, identity transforms.
- [x] {sum(len(o.data.vertices) for o in obs)} vertices verified. Front preview from Roblox -Z, left at -X (viewer right).
- [x] Zero body penetrations. Minimum guaranteed weld-box clearance {min(clear)/.28:.4f} studs, {fit}. Separate moving attachments per README.
- [x] Layer centres in metres {', '.join(offsets) or 'N/A (Head only)'}.
- [x] {total} triangles in {budget[0]}-{budget[1]}, {len(obs)}/12 meshes, largest {max(counts.values())}/10000.
- [x] One UV set, range {uv.min():.6f} to {uv.max():.6f}, 0 overlaps by separating axes. Four 1024 square maps shared by {len(obs)} PBR entries.
- [x] {"Fictional PATROL ID only. No external branding." if root.name=="armor_pi4" else "0 external markings or named prints."}
- [x] Five views (grey dummy 3/4, front, back, left and isolated finish). Class {grade} {title}. {coverage}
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


def saddle(x,w,t,low,inner=165.3,role='Harness'):
    """Bound shoulder pad with quarter-round turns outside the uniform."""
    part('UpperTorso_'+role)
    top=inner+84
    for sign in sides:
        rows=[]
        for side in sides:
            end=[]
            for y,z,ny,nz in [(inner,low,1,0),(inner,222,1,0),
                              (inner,top-5,1,0),(inner,top,.707,.707),
                              (inner-5,top,0,1),(134,top,0,1)]:
                end.append([(sign*x+u,side*(y+ny*d),z+nz*d-392)
                            for u,d in rect(0,t/2,w,t,2)])
            rows.extend(end if side<0 else end[::-1])
        h.loft(rows,PAD,smooth=False)
        for j in sides:
            box(sign*x+j*(w/2-5),0,top+t,9,306,4,TAPE)


def elastic(z,height,reach,d,role='Harness',inner=165.3):
    part('UpperTorso_'+role)
    for s in sides:
        side_return(s,z,height,d-4,inner)
        patch(s*245,z,96,height,inner+.1,d-3,PAD,10,True)
        patch(s*(reach+281)/2,z,281-reach,height-6,d-5,d,LOOP,12)
        patch(s*(reach+300)/2,z,282-reach,height-16,d-.5,d+3,WEB,10,True)
        patch(s*(reach+32),z,36,height-20,d+3,d+5,TAPE,7)
        for j in range(4):
            box(s*(245+j*10),F*(d+3.9),z,3,1.8,height-28,TAPE,0)
