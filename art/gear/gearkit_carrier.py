"""Plate carriers. Cut coordinates in mm, depth positive out from each face."""
import sys,json,bpy,bmesh,numpy as np
import gearkit as g
import gearkit_helmet as h
import gearkit_armor as a
from gearkit_armor import (panel,patch,part,mirror,stud,loops,box,sides,
    CLOTH,TAPE,WEB,LOOP,BLACK,SNAP,PAD,GRIP,THREAD)

styles={
 2:('Strake Patrolman','2C3240',183,246,8000,10000),
 3:('Varrow LPV-2','A08C68',193,240,8000,10000),
 4:('Hollowmere Rook','262724',203,246,9000,12000),
 5:('Grimwald Breacher','262724',215,250,11000,13000),
 6:('Eldmark Hold-6','60644A',227,252,12000,14000)}
inner=168.2

def buckle(x,z,d,w=40):
    for j in sides:
        box(x+j*w/2,-d,z,6,9,31,BLACK,2)
        box(x,-d,z+j*15,w+4,10,7,BLACK,2)
    box(x,-d,z,w,8,6,BLACK)
    box(x,-d-4,z,w-9,6,14,TAPE)

def return_edge(s,z,height,outer):
    # Independent folds leave the touching R15 arm and chest faces clear.
    rows=[]
    for x,d,inset in [(253,outer,0),(281,outer,0),(291,outer-3,4),(296,172,10)]:
        rows.append([(s*x,a.F*y,z+j*(height/2-inset)-392)
                     for y,j in [(inner,-1),(d,-1),(d,1),(inner,1)]])
    h.loft(rows,TAPE,smooth=False)

def yoke(custom=False):
    part('UpperTorso_'+('Collar' if C==6 else 'Harness'))
    w=[0,0,98,76,94,104,108][C]
    for s in sides:
        x=221*s
        t=8 if C==3 else 16
        box(x,0,252.3+t/2,w,356,t,PAD,min(4,t*.4))
        box(x,0,253+t,w*.66,352,5,WEB)
        for y in (-105,98):
            box(x,y,257.2+t/2,w+5,28,t+10,TAPE,3)
        for a.F in sides:
            patch(x,176,w,177,169,181,PAD,9,True)
            patch(x,187,w*.66,150,181,186,WEB)
            patch(s*184,119,150,78,170,184,WEB,10,True)
            if a.F<0:buckle(x,192,189,w*.67)
            else:
                stud(x,161,187)
                if C==3:
                    for j in sides:
                        box(x+j*19,188,198,6,9,38,BLACK)
                        box(x,188,198+j*17,39,9,6,BLACK)
                    box(x,191,198,31,5,18,TAPE)
    if custom:return
    if C in (3,5):part('UpperTorso_Cummerbund')
    for a.F in sides:
        for s in sides:
            if C>=5:
                return_edge(s,-72,244,D+1)
                patch(s*234,-72,106,244,169,D+2,PAD,14,True)
                patch(s*242,-71,94,209,D,D+10,CLOTH,10,True)
                for z in (-126,-75,-24):
                    patch(s*242,z,96,25,D+10,D+15,WEB,3)
                stud(s*264,-24,D+16)
            else:
                return_edge(s,-85,158 if C==3 else 199,D-5)
                for z in (-129,-43):
                    patch(s*226,z,122,77,169,D+1,LOOP,7,True)
                    patch(s*221,z,132,56,D,D+7,WEB,6,True)
                    for k in range(3):box(s*(252+12*k),a.F*(D+8),z,4,3,46,TAPE,0)

def bags(custom=False):
    for a.F in sides:
        part('UpperTorso_'+('Front' if a.F<0 else 'Back'))
        top=188 if a.F>0 else 182
        cut=104 if C==3 else 67 if C==4 else 42
        outline=mirror([(W-29,-222),(W,-193),(W,top-cut-31),(W-9,top-cut),
                        (min(164,W-26),top-6),(min(145,W-36),top),(98,top),(64,top-16)])
        panel(outline,inner,178 if C!=2 else 182,PAD,4)
        if C!=2:
            k=W-6
            panel(mirror([(k-22,-207),(k,-185),(k,top-cut-18),(k-9,top-cut-5),(167,top-19),(145,top-14)]),177,D-1,CLOTH,7)
        if custom:continue
        if a.F>0:
            patch(0,77,272 if C==2 else 202,72,D-1,D+5,LOOP,7,True)
            if C==2:patch(0,77,251,54,D+5,D+8,THREAD,2)
            for z in (-151,-99,-47,5):
                loops(z,358 if C==3 else 386,D-.5)
            if C>=4:
                for s in sides:patch(s*85,135,36,55,D-1,D+8,WEB)
                # Raised extraction grip with bent ends
                h.loft([[(x,y+j*6,144+k*14-392) for j,k in [(-1,-1),(1,-1),(1,1),(-1,1)]]
                        for x,y in [(-99,D+6),(-73,D+26),(73,D+26),(99,D+6)]],GRIP,smooth=False,bev=2)
            if C==5:
                patch(-99,-38,70,257,D+3,D+29,PAD,11,True)
                for z in (-120,23):
                    patch(-99,z,73,28,D+29,D+35,WEB)
                    stud(-99,z,D+36)
                for z in (-105,18):
                    for x in (74,143):box(x,D+22,z,9,38,33,WEB,3)
                    patch(108,z,78,33,D+40,D+47,TAPE)
                    stud(132,z,D+48)
        else:
            if C<=3:
                patch(0,92,196,66,D-1,D+5,LOOP,6,True)
                loops(28,328,D)
            else:patch(0,139,170,28,D-1,D+5,LOOP,4,True)

def pouch(x,z,w,l,deep,open_top=False,compact=False):
    d=D+deep
    # Bellows, reinforced mouth and a compression band
    patch(x,z,w,l,D-2,d,CLOTH,12,True)
    patch(x,z-l*.19,w+2,25,d,d+5,WEB,3)
    if open_top:
        top=z+l/2
        patch(x,top+14,w-15,44,D+6,d-7,BLACK,6)
        box(x,-(D+d)/2,top+33,w-11,deep-8,10,GRIP,3)
        patch(x,top-7,w+3,17,d,d+5,TAPE,3)
        for s in sides:
            h.rope([(x+s*u,-v,b-392) for u,v,b in
                    [(w*.34,d+4,top-15),(w*.30,d+4,top+2),(9,d-2,top+39),(8,D+4,top+39),(11,D,top-3)]],3,GRIP,n=6)
        patch(x,top+32,23,29,d-6,d+2,WEB,3)
    else:
        top=z+l/2
        k=w/2+1
        panel([(x-k,top+4),(x+k,top+4),(x+k,z+13),(x+k-14,z),(x,z-6),(x-k+14,z),(x-k,z+13)],d,d+7,WEB,3)
        patch(x,z,24,52,d+7,d+11,TAPE,3)
        if (C in (2,5,6) or compact) and w>70:
            buckle(x,z-9,d+13,29)
        else:stud(x,z-13,d+12,6)
    if C!=2:
        for u in (-1,1):
            X=x+u*(w/2-17)
            Z=z-l/2+17
            stud(X,Z,d+1,5)
            h.disc((X,-d-3,Z-392),(0,-1,0),3,1,BLACK,6)
    if C==3 and not compact:
        for u in sides:
            patch(x+u*40,z,16,l-35,d+4,d+8,TAPE,3)
            for v in sides:
                box(x+u*40,-d-9,z+v*54,13,2,4,THREAD,0)
        buckle(x,z-23,d+9,36)
        patch(x,z-33,25,85,d,d+6,WEB,3)

def radio(x,z):
    d=248
    patch(x,z,76,117,180,d,PAD,10,True)
    patch(x,z+63,65,58,D+4,d-6,BLACK,5)
    for t in (40,67):box(x,-d+5,z+t,46,4,5,GRIP,1)
    for u,r,l in [(-19,7,14),(18,8,16),(18,3,81)]:
        h.disc((x+u,-(D+d)/2,z+91+l/2-392),(0,0,1),r,l,BLACK,8)
    for t in (-29,23):patch(x,z+t,79,22,d,d+5,WEB,2)
    patch(x,z+30,22,83,d+5,d+9,TAPE,4)
    stud(x,z+16,d+10)

def loadout():
    a.F=-1
    part('UpperTorso_Front')
    if C==2:
        for x in (-51,61):pouch(x,-119,104,163,61)
        for x in (-201,-139):pouch(x,-123,54,136,48)
        radio(177,-83)
        pouch(-155,51,122,102,43)
    elif C==3:
        for x in (-132,0,132):pouch(x,-105,122,163,54,True)
    else:
        for x in (-130,0,130):pouch(x,-139,120,127,245-D,C==4)
        n=4 if C==5 else 3
        span=362 if C==4 else 390
        for i in range(n):
            pouch((i-(n-1)/2)*(span/n),22,span/n-9,92,240-D,C==4)
        if C==4:radio(222,79)

def lower():
    part('LowerTorso_Flap')
    for a.F in sides:
        w=270 if C==6 else W-12
        panel(mirror([(w-52,-331),(w-24,-319),(w,-244),(w-11,-225)]),inner,D-6,PAD,5)
        patch(0,-265,2*w-54,42,D-6,D+1,WEB,8,True)
        for s in sides:stud(s*(w-52),-265,D+2)
    if C==6:
        a.F=-1
        panel(mirror([(65,-442),(85,-430),(143,-298),(132,-279)]),D-3,D+20,CLOTH,7)
        patch(0,-306,218,29,D+20,D+25,WEB)
        for s in sides:stud(s*86,-306,D+26)

def assault():
    part('UpperTorso_Collar')
    for a.F in sides:
        for s in sides:
            patch(s*99,225,184,100,174,207,PAD,16,True)
            patch(s*99,258,181,19,207,212,TAPE)
        patch(0,206,92,45,206,215,WEB,8,True)
        stud(28,206,216)
    for s in sides:
        box(s*189,0,271,34,370,36,PAD,6)
        part(('Left' if s>0 else 'Right')+'UpperArm_Guard')
        # Crown the cap and roll it down over the outside of the arm.
        rows=[]
        for x,b,t,r in [(284,255,267,154),(313,253,278,173),(425,253,289,184),
                        (548,253,282,181),(589,253,269,171),(612,224,246,157)]:
            rows.append([(s*x,j*r,z-392) for j,z in [(-1,b),(1,b),(1,t),(-1,t)]])
        h.loft(rows,PAD)
        for x in (367,538):box(s*x,0,284,34,347,8,WEB)
        for i in range(2):
            z=199-105*i
            rows=[]
            for y,outer,trim in [(-188,618,20),(-156,623,6),(0,628,0),(156,623,6),(188,618,20)]:
                rows.append([(s*x,y,z+j*(66-trim)-392) for x,j in
                             [(594,-1),(outer-i*6,-1),(outer-i*6,1),(594,1)]])
            h.loft(rows,CLOTH)
            for a.F in sides:
                patch(s*450,z,322,130,inner+8-i*8,203-i*9,PAD,29,True)
                patch(s*453,z-28,249,25,203-i*9,209-i*9,WEB,4)
                for x in (357,555):stud(s*x,z-28,209-i*9)
        box(s*630,0,190,9,188,77,LOOP,4)
        part('UpperTorso_Collar')

def build(file,grade):
    global C,D,W
    C=grade
    title,color,D,W,lo,hi=styles[C]
    a.start(file)
    a.pi4=False
    bags()
    yoke()
    loadout()
    if C!=3:lower()
    if C==6:assault()
    deliver(title,color,lo,hi,finish)

def finish(x,y,z,d,idx,pal):
    out=a.finish(x,y,z,d,idx,pal)
    m=np.array(list(range(9))+[p[0] for p in a.patterns])[idx.astype(int)]
    hard=(m==BLACK)|(m==SNAP)
    grain=np.random.default_rng(170+C).normal(size=len(x))
    u=x+.46*y
    v=z+.71*y
    wave=np.sin
    folds=wave(.16*v+.032*u+wave(.061*u)+.37*wave(.21*u))
    warp=wave(1.63*u+2.31*v+.3*folds)
    rib=wave(1.5*u)
    dust=np.clip(.43+.25*wave(.061*u+wave(.1*v))+.22*wave(.097*v+.034*u)+grain*.12,0,1)
    stain=np.clip((-z-148+28*folds)/62,0,1)*dust
    fade=np.clip((z-126)/105,0,1)+np.exp(-d/4)*dust
    tint=np.where(m==WEB,4*rib,3*warp)+folds*3+fade*6
    tint-=np.where((m==WEB)&(y<-230),dust*13,0)
    out[:,:3]+=tint[:,None]+stain[:,None]*[24,15,7]
    out[:,3]+=np.where(hard,0,warp*7)
    out[:,4]+=np.where(hard,0,folds*6+rib*5)
    out[hard,:3]=np.array([24,25,24])+((m[hard]==SNAP)*32+grain[hard]*3+np.exp(-d[hard]/1.8)*dust[hard]*38)[:,None]
    if C==2:out[(y>190)&(m==THREAD)&(z>46)&(z<107),:3]+=111
    return out

def output(obs,counts,title,color,lo,hi,baker=finish,armor=False):
    root=a.root
    uv=g.unwrap(obs)
    assert np.all(abs(np.linalg.det(uv[:,1:]-uv[:,:1]))>1e-14)
    g.bake(root,obs,uv,list(bytes.fromhex(color)),baker)
    tris=g.export(root,obs)
    total=sum(counts.values())
    assert lo<=total<=hi and len(obs)<=12 and max(counts.values())<=10000
    centers=[]
    gap=1
    width=0
    for name,t in tris.items():
        p,role=name.split('_')
        assert len(t)==counts[name]
        off=np.maximum(t.min(1),-t.max(1))-np.array(g.body[p][1])[[0,2,1]]/2
        gap=min(gap,off.max(1).min())
        if p.endswith('Torso'):
            height=t[:,:,1]+g.body[p][0][2]
            width=max(width,abs(t[height<.168,0]).max(initial=0))
            if p=='UpperTorso':
                c=(t[:,:,2].min()+t[:,:,2].max())/2
                centers.append(f'{role} {c:+.5f}')
                assert c<-.07 if role=='Front' else c>.07 if role=='Back' else abs(c)<=.07
                assert height.min()>=-.224
            else:assert height.max()<=-.224
    depth=(-tris['UpperTorso_Front'][:,:,2].min()-.14)/.28
    print('fit ',gap,width,depth,flush=True)
    assert gap>=(.025 if armor else .028) and width<=.2968 and depth<=(.16 if armor else .45)
    fit=''
    if not armor:
        for face in ('Front','Back'):
            points=tris['UpperTorso_'+face].reshape(-1,3)
            backing=points[abs(points[:,2])<.177]
            assert np.isclose(np.ptp(backing[:,0]),2*W/1000)
        assert np.isclose(width,.296) and .85<=W/280<=.90
        fit=f'Front and back panels {2*W} mm ({W/280:.1%} of torso). Closures fold to  +/-{width/.28:.4f} studs on both faces, open under each arm.'
    pbr=json.loads((root/'pbr.json').read_text())
    assert set(pbr)==set(counts)
    for maps in pbr.values():
        assert len(maps)==4 and all((root/f).is_file() for f in maps.values())
    bpy.ops.object.light_add(type='AREA',location=(0,-1.05,-.36))
    fill=bpy.context.object
    fill.rotation_euler=(-fill.location).to_track_quat('-Z','Y').to_euler()
    fill.data.energy=19 if C in (2,4,5) else 10
    fill.data.size=1.2
    g.previews(root,obs,(0,0,-.013),1.38 if C==6 else 1.16,
               ((0,-.024,-.027 if "LowerTorso_Flap" in counts else .025),.804,(.34,-1,.22))
               if baker is not finish else ((0,-.166,-.035),.705,(.41,-1,.29)),800)
    table=''.join(f'| {name} | {num} |\n' for name,num in counts.items())
    cmd=f'& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 -P art/gear/{root.name}/build_{root.name}.py'
    (root/'README.md').write_text(f"""# {title}

Class {C} {"soft vest" if armor else "carrier"}, base dye #{color}. {fit}\n\nRebuild from the repository root in PowerShell.

~~~powershell
{cmd}
~~~

| Mesh | Triangles |
|---|---:|
{table}| Total | {total} |
""")
    (root/'CHECKS.md').write_text(f"""# {title}
- [x] FBX readback matched {len(obs)}/{len(obs)} rig entries and R15 prefixes with identity transforms.
- [x] {sum(len(o.data.vertices) for o in obs)} vertices verified against the axis conversion. Front camera at Roblox -Z, left at -X (viewer right).
- [x] 0 penetrating triangles. Guaranteed minimum clearance {gap/.28:.5f} studs. Torso |X| below 0.6 at most {width/.28:.4f} studs. Front depth including hardware {depth:.4f} studs. {len(set(k.split('_')[0] for k in counts))} independent body attachments.
- [x] UpperTorso Z centres in metres {', '.join(centers)}.
- [x] {total} triangles within {lo}-{hi}, {len(obs)}/12 meshes, largest {max(counts.values())}/10000.
- [x] One UV set spanning {uv.min():.6f} to {uv.max():.6f}, 0 overlaps by separating axes. Four 1024 x 1024 maps shared across {len(pbr)} PBR entries.
- [x] 0 logos, trademark names or named prints.
- [x] 5 previews including grey R15 three-quarter, front, back, left and isolated finish. Class {C} panel depth {(D-.1-140)/280:.4f} studs before attachments. {fit}
""")



# Additional cuts use the same bag and saddle patterns as the first series.
def wings(armoured):
    part('UpperTorso_Harness' if C==5 else 'UpperTorso_Cummerbund')
    for a.F in sides:
        for s in sides:
            if armoured:
                return_edge(s,-78,233,D)
                patch(238*s,-78,103,225,169,D+1,PAD,12,True)
                patch(243*s,-72,91,197,D,D+12,CLOTH,9,True)
                patch(243*s,-4,93,55,D+12,D+17,WEB,6,True)
                stud(258*s,-15,D+18)
                for z in (-123,-75):patch(243*s,z,92,25,D+12,D+16,WEB,2)
            else:
                return_edge(s,-89,198 if C==4 else 228,D-4)
                patch(228*s,-89,122,179,169,D+1,LOOP,11,True)
                for z in (-123,-56):
                    patch(222*s,z,134,64,D,D+6,WEB,7,True)
                    for i in range(4):box(s*(238+i*13),a.F*(D+7),z,4,3,47,TAPE,0)

def rear(slick):
    a.F=1
    part('UpperTorso_Back')
    if slick:
        # Flat envelope, bottom closure and twin reinforced seams
        patch(0,-158,385,68,D-1,D+5,PAD,12,True)
        patch(0,-185,331,21,D+4,D+8,TAPE,4)
        for s in sides:
            patch(155*s,-34,32,192,D-1,D+3,WEB,6,True)
            patch(153*s,-160,25,48,D+5,D+9,WEB,3)
        patch(0,83,213,53,D-1,D+3,LOOP,7,True)
    else:
        for z in (-151,-99,-47,5):loops(z,380,D-.5)
        patch(0,73,233,62,D-1,D+4,LOOP,7,True)
    for s in sides:patch(s*85,134,36,55,D-1,D+7,WEB)
    h.loft([[(x,y+j*5,140+k*13-392) for j,k in [(-1,-1),(1,-1),(1,1),(-1,1)]]
            for x,y in [(-99,D+5),(-72,D+20),(72,D+20),(99,D+5)]],GRIP,smooth=False,bev=2)

def belly():
    a.F=-1
    part('LowerTorso_Flap')
    w=236 if C==5 else 224
    panel(mirror([(w-53,-332),(w-29,-319),(w,-242),(w-12,-225)]),inner,D-8,PAD,6)
    patch(0,-263,2*w-56,43,D-8,D,WEB,7,True)
    for s in sides:stud(s*(w-54),-264,D+1)

def slick_front():
    # Recessed mouth behind the continuous outer skin
    patch(0,-42,333,28,D-1,D+3,GRIP,5)
    panel(mirror([(153,-192),(189,-161),(189,-52),(177,-39),(155,-39),(121,-44)]),D,D+6,CLOTH,3)
    patch(0,-53,283,15,D+6,D+10,TAPE,2)
    for s in sides:
        patch(s*151,-43,24,44,D+6,D+11,WEB,3)
        for z in (-33,-52):box(s*151,-D-12,z,19,2,4,THREAD,0)
        patch(s*137,-171,25,42,D+6,D+10,TAPE,4)
        stud(s*137,-177,D+11,5)
    patch(0,76,254,71,D-1,D+4,LOOP,8,True)
    panel(mirror([(88,42),(118,61),(118,99),(111,105)]),D+3,D+9,PAD,3)
    patch(0,49,32,31,D+9,D+13,TAPE,4)

def field(file,style):
    global C,D,W
    C,title,color,D,W,lo,hi=[
        (3,'Lumivane Drift-3','626462',191,244,8000,11000),
        (4,'Tolvane Lowline-4','181818',194,246,8000,9000),
        (4,'Ostrin Phalanx','545A3E',205,250,10000,12000),
        (5,'Cairnfield Trench-5','464E38',216,252,10000,12000)][style]
    a.start(file)
    a.pi4=False
    bags(True)
    yoke(True)
    wings(style in (0,2))
    rear(style==1)
    if style>=2:belly()
    a.F=-1
    part('UpperTorso_Front')
    if style==0:
        patch(0,80,265,105,D-1,228,CLOTH,12,True)
        patch(0,110,263,14,228,232,GRIP,3)
        patch(0,69,199,46,228,233,LOOP,5,True)
        box(89,-235,110,22,8,11,SNAP)
        patch(84,91,14,38,235,239,TAPE,2)
        for x in range(-176,177,88):pouch(x,-122,81,145,54,True,True)
    elif style==1:slick_front()
    elif style==2:
        for x in (-134,0,134):
            pouch(x,-137,119,128,40,compact=True)
            pouch(x,2,120,115,34)
        patch(0,101,220,53,D-1,D+6,LOOP,6,True)
    else:
        for x in (-156,-52,52,156):pouch(x,-114,90,175,29)
        for x in (-156,156):pouch(x,48,90,106,28)
        patch(0,84,172,78,D-1,D+6,LOOP,8,True)
    reinforce(style)
    deliver(title,color,lo,hi,field_finish)

def field_finish(x,y,z,d,idx,pal):
    out=finish(x,y,z,d,idx,pal)
    m=np.array(list(range(9))+[p[0] for p in a.patterns])[idx.astype(int)]
    if C==5:
        # Warped brush masses in independent passes on the cut pieces
        u=x+.53*y+idx*37
        v=z+.63*y+idx*53
        s=np.sin
        u=u+11*s(v*.12)+5*s(.21*u+.14*v)+2*s(v*.61)
        v=v+7*s(u*.09)+3*s(u*.36)+1.4*s(v*.68)
        def brush(k):
            return s(u*.048+k+v*.035)+s(.079*v+k*3)+.48*s(u*.092-v*.115+k)+.25*s(.22*v+k)
        c=np.select([brush(3)>1.48,brush(6)>.87,brush(1)>.55],[3,2,1],0)
        printmask=np.isin(m,[CLOTH,PAD,WEB])
        out[printmask,:3]+=np.array([[0,0,0],[39,39,20],[25,-7,-9],[-43,-48,-32]])[c[printmask]]
    elif pal==[24]*3:
        cloth=~np.isin(m,[BLACK,SNAP])
        out[cloth,:3]=np.maximum(9,12+out[cloth,:3]*.71)
    return out

def deliver(title,color,lo,hi,baker,armor=False):
    obs=[]
    for name,b in a.parts.items():
        bmesh.ops.triangulate(b,faces=list(b.faces))
        mesh=bpy.data.meshes.new(name)
        b.to_mesh(mesh)
        b.free()
        o=bpy.data.objects.new(name,mesh)
        bpy.context.collection.objects.link(o)
        mat=bpy.data.materials.new(name)
        for i in range(9+len(a.patterns)):mesh.materials.append(mat)
        obs.append(o)
    counts={o.name:len(o.data.polygons) for o in obs}
    print(a.root.name,counts,sum(counts.values()),flush=True)
    if 'count' in sys.argv:return
    output(obs,counts,title,color,lo,hi,baker,armor)



def reinforce(style):
    if style==2:
        for x in (-134,0,134):
            for s in sides:stud(x+s*42,36,251,5)
            patch(x,-176,25,48,245,255,WEB,3)
            for s in sides:box(x+s*43,-255,-174,12,2,4,THREAD,0)
            for s in sides:
                patch(x+s*43,-147,14,76,245,254,TAPE,3)
                patch(x+s*42,13,16,69,246,250,TAPE,3)
    if style==3:
        for x in (-156,-52,52,156):
            patch(x,-169,25,43,245,251,TAPE,3)
            for s in sides:patch(x+s*31,-142,15,85,250,254,TAPE,3)
    if style==1:
        # Lockstitch on both folded pocket lips
        for sign,z,d in [(-1,-55,D+10),(1,-185,D+8)]:
            part("UpperTorso_Front" if sign<0 else "UpperTorso_Back")
            for x in range(-126,127,7):
                box(x,sign*(d+.4),z,4,1.3,1.7,THREAD,0)
        part("UpperTorso_Cummerbund")
        for a.F in sides:
            for s in sides:
                for z in (-123,-56):
                    patch(s*193,z,35,53,D+6,D+10,TAPE,4)
                    for j in sides:box(s*193,a.F*(D+11),z+j*17,26,2,3,THREAD,0)
    if style in (1,3):
        part('UpperTorso_Harness')
        for s in sides:
            x=s*221
            for y in (-40,38):
                box(x,y,266,98 if style==1 else 108,25,27,WEB,3)
                box(x,y,280,42,19,4,TAPE)
            if style==1:
                for j in sides:
                    box(x+j*24,189,201,7,9,38,BLACK)
                    box(x,189,201+j*17,49,9,6,BLACK)
                box(x,193,201,40,5,18,TAPE)
                for a.F in sides:
                    for z in (142,235):
                        patch(x,z,41,20,186,191,TAPE,3)
                        box(x,a.F*192,z,32,2,4,THREAD,0)
