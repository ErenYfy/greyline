"""Run in Blender 5.3 with -b -P build_outfit.py -- <outfit_id>. No external Python packages."""
import bpy, json, math, sys
import numpy as np
from pathlib import Path
from mathutils import Matrix, Vector
from math import sin, cos, pi

# Default to the batch-4 sleeve print unless trousers use a different fabric.
OUTFITS = {
    'op_black': dict(loop=(33,34,35), web=(29,29,28), black=(21,20,18),
                     metal=(99,92,76), rubber=(44,43,40), boot=(29,30,31),
                     leather=(25,24,22), belt=(30,30,29), elbow_seams=True,
                     knee_snaps=True, pleated_pockets=True, knee_chevrons=True,
                     trim_reference=37, contrast_stitching=True),
    'op_desert_tan': dict(loop=(127,100,66), web=(94,86,59), black=(23,21,18),
                          metal=(102,95,75), rubber=(44,42,38), boot=(48,39,32),
                          leather=(32,27,23), belt=(46,41,32), trousers='op_mtp',
                          shirt_web=(119,95,66), elbow_seams=True, knee_snaps=True,
                          pleated_pockets=True, knee_chevrons=True),
    'op_digital_flora': dict(loop=(47,57,33), web=(62,71,42), black=(21,20,18),
                             metal=(93,88,73), rubber=(48,47,45), boot=(48,39,32),
                             leather=(33,28,24), belt=(42,38,31),
                             knee_snaps=True, pleated_pockets=True, knee_chevrons=True),
    'op_flecktarn': dict(loop=(59,56,39), web=(63,62,43), black=(22,21,19),
                         metal=(111,105,87), rubber=(49,48,45), boot=(52,43,35),
                         leather=(34,29,25), knee_snaps=True, pleated_pockets=True),
    'op_mtp': dict(loop=(85,85,56), web=(62,62,42), black=(34,32,27),
                   metal=(104,100,81), rubber=(43,40,33), boot=(56,45,36), leather=(47,38,31)),
    'op_mtp_combat': dict(loop=(101,92,66), web=(94,86,59), black=(21,20,18),
                          metal=(109,105,92), rubber=(44,42,38), boot=(47,39,32),
                          leather=(32,27,23), belt=(52,48,39), combat_torso=(35,37,39),
                          elbow_seams=True, knee_snaps=True, pleated_pockets=True,
                          knee_chevrons=True),
    'op_ranger_green': dict(loop=(57,63,48), web=(102,92,66), black=(20,20,18),
                            metal=(100,94,77), rubber=(45,44,41), boot=(48,39,32),
                            leather=(32,27,23), belt=(49,45,36), trousers=(147,135,99),
                            shirt_web=(61,67,52), elbow_seams=True, knee_snaps=True,
                            pleated_pockets=True, knee_chevrons=True),
    'op_woodland': dict(loop=(67,70,46), web=(59,61,41), black=(25,24,21),
                        metal=(86,80,68), rubber=(43,43,39), boot=(47,39,32),
                        leather=(33,29,25), knee_snaps=True),
}

args = sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
if len(args) != 1 or args[0] not in OUTFITS:
    raise ValueError('Expected -- <outfit_id> from ' + ', '.join(OUTFITS))
outfit = args[0]
palette = OUTFITS[outfit]
base = Path(__file__).resolve().parent
root = base / outfit
(root/'textures').mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = 'NONE'
bpy.context.preferences.filepaths.save_version = 0
def load_tile(name):
    source = bpy.data.images.load(str(base.parent/'wear'/name/f'{name}_sleeve.png'))
    buf = np.empty(512*512*4, np.float32)
    source.pixels.foreach_get(buf)
    bpy.data.images.remove(source)
    return buf.reshape(512,512,4)[:,:,:3]*255

sleeve = load_tile(outfit)
leg_fabric = palette.get('trousers')
if isinstance(leg_fabric, tuple):
    # Single-dye fabrics in _camo4.textile are uniform before relief shading.
    trousers = np.full_like(sleeve, leg_fabric)
else:
    trousers = load_tile(leg_fabric) if leg_fabric else sleeve
parts = {}
axes = dict(blender='scene faces +Y, Z up; Left* objects modelled at +X',
            roblox='front -Z, up +Y, Left* shells on the character\'s left (-X)',
            conversion='export turns every shell 180 deg about Z and swaps Left/Right names; '
                       'FBX stores (x,z,-y) of that; Studio\'s importer turns it 180 deg about Y, '
                       'so a fresh import lands front -Z with correct sides (no WearMesh swap/turn)',
            axis_forward='-Z', axis_up='Y',
            bake_space_transform=True, use_space_transform=True,
            global_scale=0.01, apply_unit_scale=False)
# Each side runs from viewer left to right when viewed from outside.
def orient(side, u, v, r):
    return [(-u,r,v),(-r,-u,v),(u,-r,v),(r,u,v)][side]

def quad(ids, coords):
    faces.append(ids)
    uv.extend([(x/512,y/512) for x,y in coords])

def rect(x,y,w,h):
    return [(x,y),(x+w,y),(x+w,y+h),(x,y+h)]

def fabric(x,y,w,h,W,H,tint=1,fold=1,stitch=True):
    v,u=np.mgrid[-3:h+3,-3:w+3]
    a,b=u*W/w,v*H/h
    X,Y=rng.integers(512,size=2)
    rgb=tile[(Y+(256*b).astype(int))%512,(X+(256*a).astype(int))%512]
    if isinstance(tint,tuple):
        rgb=np.array(tint)+(rgb.mean(2,keepdims=True)-trim_reference)*.105
    else:
        rgb=rgb*tint
    d=np.minimum.reduce([u,w-u,v,h-v])
    light=1-.23*np.exp(-np.maximum(d,0)/6)
    if stitch:
        light+=-.33*np.exp(-((d-5)/1.15)**2)+(.13+.19*((u+v)%5<3))*np.exp(-((d-6.5)/.85)**2)
    for i in range(9):
        cx=rng.uniform(0,W)
        t=(b-rng.uniform(0,H)+rng.uniform(-.32,.32)*(a-cx)+.025*np.sin(6*a))/rng.uniform(.016,.047)
        light+=fold*np.exp(-((a-cx)/.45)**2)*(.16*np.exp(-(t-1.25)**2)-.24*np.exp(-t*t))
    light+=rng.normal(0,.026,u.shape)
    pixels[y-3:y+h+3,x-3:x+w+3,:3]=rgb*light[:,:,None]/255

def chart(s):
    return 4+256*(s%2),4+192*(s//2)

# A continuous 16-point perimeter, four points per corner interval.
def loop(a,b,c,z,wave=0):
    start=len(verts)
    for s in range(4):
        A,B=(a,b) if s%2==0 else (b,a)
        for j,(u,r) in enumerate([(-A+c,B),(A-c,B),(A-c*.4,B-c*.2),(A-c*.2,B-c*.4)]):
            verts.append(orient(s,u,z+wave*sin(3*s+j+z*13),r))
    return start

def tube(rows,band=None,inside=.009,caps=False,cloth_y=86):
    rings=[loop(w/2+p,.5+p,min(.102,p*1.65),z,f) for z,p,f in rows]
    low,high=rows[0][0],rows[-1][0]
    if caps:
        for i,k in enumerate([rings[0],rings[-1]]):
            ids=list(range(k,k+16))
            if not i: ids.reverse()
            quad(ids,[((450+verts[j][0]*42 if band is None else 32+verts[j][0]*24),(447+verts[j][1]*42)) for j in ids])
    else:
        rings.extend(loop(w/2+inside,.5+inside,inside*1.5,z) for z in [high,low])
    for i,k in enumerate(rings):
        if caps and i==len(rings)-1: break
        l=rings[(i+1)%len(rings)]
        for j in range(16):
            n=(j+1)%16
            s=j//4
            x,y=chart(s)
            if i>=len(rows)-1:
                coords=rect(376,410,12,30)
            elif band == cloth:
                edges=[0,228,235,241,248]
                x,y=chart(2)
                v=lambda t: y+cloth_y+142*(rows[t][0]-low)
                coords=rect(x+edges[j%4],v(i),edges[j%4+1]-edges[j%4],v(i+1)-v(i))
            elif band is not None:
                coords=rect(band+2,394,54 if j%4==0 else 3,104)
            else:
                edges=[0,228,235,241,248]
                v=lambda t: y+184*(rows[t][0]-low)/(high-low)
                coords=rect(x+edges[j%4],v(i),edges[j%4+1]-edges[j%4],v(i+1)-v(i))
            quad([k+j,k+n,l+n,l+j],coords)

# Bevelled eight-sided appliques, with contact shadows painted on the garment.
def patch(s,u,z,W,H,depth,tex=4,angle=0,base=.022,cut=.035,face_uv=None):
    c=min(cut,W*.27,H*.27)
    k=len(verts)
    for r,e in [(base,0),(max(base+.001,depth-.006),0),(depth,min(.012,c*.6))]:
        a,b=W/2-e,H/2-e
        for x,y in [(-a+c,-b),(a-c,-b),(a,-b+c),(a,b-c),(a-c,b),(-a+c,b),(-a,b-c),(-a,-b+c)]:
            verts.append(orient(s,u+x*cos(angle)-y*sin(angle),z+x*sin(angle)+y*cos(angle),(w/2 if s%2 else .5)+r))
    for i in range(16):
        j=i+1 if i%8!=7 else i-7
        quad([k+i,k+j,k+j+8,k+i+8],rect(tex+1,395,3,100))
    coords=[(tex+2+54*x,394+106*y) for x,y in [(.1,0),(.9,0),(1,.1),(1,.9),(.9,1),(.1,1),(0,.9),(0,.1)]]
    if tex==cloth and W>1:
        coords=[(118+111*x,286+111*(v-z)) for x,_,v in verts[k+16:k+24]]
    if face_uv:
        x,y,width,height=face_uv
        coords=[(x+width*(.5+a/W),y+height*(.5+b/H)) for a,b in
                [(-W/2+c,-H/2),(W/2-c,-H/2),(W/2,-H/2+c),(W/2,H/2-c),
                 (W/2-c,H/2),(-W/2+c,H/2),(-W/2,H/2-c),(-W/2,-H/2+c)]]
    quad(list(range(k+7,k-1,-1)),coords[::-1])
    quad(list(range(k+16,k+24)),coords)
    X,Y=chart(s)
    y,x=np.mgrid[:184,:248]
    a=(x/228-.5)*((1 if s%2 else w)-.06)-u
    b=(y/184-.5)*(h+.06)-z+.018
    dist=np.maximum(abs(a*cos(angle)+b*sin(angle))-W/2,abs(b*cos(angle)-a*sin(angle))-H/2)
    pixels[Y:Y+184,X:X+248,:3]*=(1-.42*np.exp(-np.maximum(dist,0)/.026))[:,:,None]

def hand_shell():
    # Height, outward allowance and fold amplitude. Above +.073 the
    # hidden return fits inside the lower arm's .033 lip and .009 inner wall.
    rows=[(-.195,.012,0),(-.191,.032,0),(-.18,.046,0),(-.162,.053,0),
          (-.13,.055,.002),(-.074,.05,.006),(-.032,.056,.009),
          (-.009,.044,.009),(.012,.062,.007),(.033,.068,.005),
          (.052,.055,.003),(.067,.028,0),(.108,.006,0),(.18,.006,0)]
    rings=[loop(.5+p,.5+p,min(.08,1.4*p),z,f) for z,p,f in rows]
    for s in range(4):
        x,y=4+256*(s%2),4+120*(s//2)
        fabric(x,y,248,112,1.08,.42,.71,.45,False)
        v,u=np.mgrid[:112,:248]
        # Recessed seam, broken thread highlights and faded hem.
        seam=v-17
        light=1-.30*np.exp(-(seam/1.1)**2)
        light+=(.12+.27*(u%6<4))*np.exp(-((seam-1.6)/.85)**2)
        light+=.12*np.exp(-((v-8)/4)**2)
        light-=.19*np.exp(-((v-56)/3)**2)+.32*np.clip((v-70)/10,0,1)
        pixels[y:y+112,x:x+248,:3]*=light[:,:,None]
        edges=[0,224,234,238,248]
        for i,k in enumerate(rings[:-1]):
            bottom=y+112*(rows[i][0]+.195)/.375
            height=112*(rows[i+1][0]-rows[i][0])/.375
            for t in range(4):
                j=4*s+t
                a,b=k+j,k+(j+1)%16
                quad([a,b,b+16,a+16],rect(x+edges[t],bottom,edges[t+1]-edges[t],height))
    for i,k in enumerate([rings[0],rings[-1]]):
        fabric(4+256*i,248,248,248,1.04,1.04,.71,.26)
        ids=list(range(k,k+16))
        if not i: ids.reverse()
        quad(ids,[(128+256*i+232*verts[n][0],372+232*verts[n][1]) for n in ids])

cloth,looptex,web,black,metal,rubber=4,70,136,202,268,334
def build(kind,side):
    global verts,faces,uv,pixels,w,h,rng,tile,trim_reference
    shirt = kind in ('UpperTorso','UpperArm','LowerArm','Hand')
    tile = sleeve if shirt else trousers
    combat = kind == 'UpperTorso' and 'combat_torso' in palette
    trim_reference = palette.get('trim_reference',116)
    if combat:
        tile = np.full_like(sleeve, palette['combat_torso'])
        trim_reference = np.mean(palette['combat_torso'])
    name={0:'',1:'Left',-1:'Right'}[side]+kind
    outer=3 if side==1 else 1
    w=2 if not side else 1
    h,z={'UpperTorso':(1.6,3.9),'LowerTorso':(.4,2.9),'UpperArm':(1.2,4.1),
         'LowerArm':(1.1,2.95),'Hand':(.3,2.25),'UpperLeg':(1.2,2.1),
         'LowerLeg':(1.2,.9),'Foot':(.3,.15)}[kind]
    loc=(side*(1.59 if kind in ('UpperArm','LowerArm','Hand') else .548),0,z)
    rng=np.random.default_rng(list(name.encode()))
    verts,faces,uv=[],[],[]
    pixels=np.ones((512,512,4),np.float32)
    pixels[:,:,:3]=.17
    if kind!='Hand':
        for s in range(4):
            tint={'Foot':palette['boot'],'LowerTorso':.8}.get(kind,1)
            fabric(*chart(s),248,184,(1 if s%2 else w)*1.09,h+.06,tint,.45 if h<.5 else 1)
        if kind == 'LowerArm' and palette.get('elbow_seams'):
            # Rounded reinforcement on the back of each sleeve, above the cuff.
            x,y = chart(2)
            v,u = np.mgrid[:184,:248]
            dx,dy = abs(u-124)-62, abs(v-107)-26
            edge = np.hypot(dx.clip(0),dy.clip(0)) + np.minimum(np.maximum(dx,dy),0) - 19
            panel = pixels[y:y+184,x:x+248,:3]
            panel[edge<0] *= .94
            panel[abs(edge)<1.6] *= .50
            panel[(abs(edge+5)<1)&((u+v)%7<4)] *= 1.28
        trims = [palette[key] for key in ('loop','web','black','metal','rubber')]
        if combat:
            trims[1] = (26,27,29)
        if shirt and 'shirt_web' in palette:
            trims[1] = palette['shirt_web']
        if kind == 'LowerTorso' and 'belt' in palette:
            trims[1] = palette['belt']
        for i,t in enumerate([.94, *trims]):
            fabric(4+i*66,392,58,110,.6,.48,t,.32 if not i else 0,i<3)
        fabric(406,392,100,110,1,1,palette['leather'],.2,False)
        if kind == 'LowerLeg' and palette.get('knee_snaps'):
            # Four recessed fasteners on the rubber panel, clear of the raised centre.
            v,u = np.mgrid[:110,:58]
            r = np.hypot(np.abs(u-29)-20, (np.abs(v-55)-39)*.48)
            panel = pixels[392:502,rubber:rubber+58,:3]
            panel[r < 3.8] = .055
            panel[r < 2.8] = np.array(palette['metal'])/255
            panel[r < 1.7] = .09
    pocket_uv=flap_uv=None
    if kind=='UpperTorso' and (combat or palette.get('contrast_stitching')):
        teeth=pixels[394:500,black:black+58,:3]
        teeth[::3,6:32]=.21
        teeth[1::3,26:52]=.21
    if combat:
        # Topstitch both side seams, the shoulder yoke and the zip tape.
        for s in (0,2):
            x,y=chart(s)
            panel=pixels[y:y+184,x:x+248,:3]
            v,u=np.mgrid[:184,:248]
            line=146+.10*abs(u-124)
            panel[abs(v-line)<1.2]*=.48
            panel[(abs(v-line+2)<.65)&(u%5<3)]*=1.6
            panel[:,[17,231]]*=.45
            panel[::3,[19,229]]*=1.65
        tape=pixels[394:500,web:web+58,:3]
        tape[::3,[9,10,47,48]]=.24
    elif palette.get('pleated_pockets') and kind in ('UpperTorso','UpperLeg'):
        # Reuse the boot sole area on maps without footwear.
        pocket_uv=(406,392,100,78)
        flap_uv=(406,478,100,24)
        chest=kind=='UpperTorso'
        fabric(*pocket_uv,.67 if chest else .75,.55 if chest else .66,.92,.35)
        fabric(*flap_uv,.70 if chest else .78,.18,.84,.15)
        pocket=pixels[392:470,406:506,:3]
        pocket[:,38:62]*=.76
        pocket[:,[37,62]]*=.46
        pocket[:,[36,63]]*=1.45
        if palette.get('contrast_stitching'):
            pocket[6:72:4,[8,34,65,91]] = np.array([82,78,69])/255
            pocket[7:73:4,[8,34,65,91]] = np.array([68,65,59])/255
        v,u=np.mgrid[:24,:100]
        r=np.hypot(abs(u-50)-36,v-12)
        flap=pixels[478:502,406:506,:3]
        flap[r<5]=.055
        flap[(r<3.8)&(v>12)]=np.array(palette['metal'])/255
        flap[r<2.5]=.10
    L=h/2
    rows=[(-L-.032,.036,0),(-L+.025,.058,.012),(-L+.09,.035,.025),
          (-L+.16,.059,.042),(-L+.23,.034,.038),(0,.041,.045),
          (L-.23,.035,.035),(L-.13,.055,.029),(L-.07,.035,.016),(L+.032,.04,0)]
    if kind=="LowerLeg":
        rows=[(z,min(p,.039) if z>=-.23 else p,f) for z,p,f in rows]
    if h>.5:
        tube(rows)
        if kind in ("UpperArm","UpperTorso"):
            tube([(L+.018,.031,0),(L+.039,.034,0)],cloth,caps=True)
    if kind=='UpperTorso':
        tube([(-.817,.06,0),(-.78,.072,0),(-.705,.055,0)],cloth,.031)
        patch(0,0,0,.136,1.63,.064,web)
        patch(0,0,0,.038,1.61,.074,black,base=.06,
              face_uv=(black+22,394,14,106) if combat else None)
        patch(0,0,.56,.052,.125,.08,metal,base=.064)
        for d in [-1,1]:
            if not combat:
                patch(0,d*.527,.18,.667,.55,.067,cloth,d*.095,face_uv=pocket_uv)
                patch(0,d*.508,.395,.699,.173,.073,cloth,d*.095,base=.041,face_uv=flap_uv)
                patch(0,d*.54,.388,.303,.064,.08,looptex,d*.095,base=.068)
            patch(0,d*.346,.716,.68,.155,.079,web,d*.29)
        patch(2,0,.49,1.88,.18,.065,cloth)
        # Stand collar on top of shoulders
        for i in range(2):
            k=loop(.71-i*.06,.591-i*.06,.128,.825)
            loop(.688-i*.06,.579-i*.06,.119,.97)
        for a,b in [(0,16),(16,48),(48,32),(32,0)]:
            for j in range(16):
                n=(j+1)%16
                quad([k-32+a+j,k-32+a+n,k-32+b+n,k-32+b+j],rect(web,394,56,104))
    elif kind=='LowerTorso':
        tube([(-.23,.035,0),(-.12,.046,0),(.12,.046,0),(.23,.035,0)])
        tube([(-.14,.056,0),(-.12,.056,0),(.12,.056,0),(.14,.056,0)],web,.037)
        for s in [0,2]:
            for d in [-1,1]: patch(s,d*.671,0,.105,.32,.078,cloth)
        patch(0,0,0,.406,.246,.064,black)
        patch(0,0,0,.32,.168,.072,metal,base=.061)
        patch(0,0,0,.233,.093,.08,web,base=.067)
    elif kind in ('UpperArm','UpperLeg'):
        arm=kind=='UpperArm'
        if arm: tube([(.422,.058,0),(.49,.076,.022),(.562,.062,0)],cloth,.032)
        patch(outer,0,-.045,.747,.66,.068,cloth,face_uv=pocket_uv)
        patch(outer,0,.214,.783,.183,.073,cloth,base=.04,face_uv=flap_uv)
        if arm:
            patch(outer,0,-.105,.535,.33,.08,looptex,base=.057)
            patch(outer,0,.213,.44,.081,.08,web,base=.067)
        else:
            for d in [-1,1]: patch(outer,d*.232,-.114,.07,.421,.079,cloth,base=.056)
            patch(0,side*.228,.366,.409,.068,.064,web,side*.45)
    elif kind=='LowerArm':
        # Keep the cuff below the elbow stitching in the shared chart.
        tube([(-.627,.058,0),(-.598,.074,0),(-.455,.071,0),(-.434,.058,0)],cloth,.033,
             cloth_y=12 if palette.get('elbow_seams') else 86)
        patch(outer,.1,-.526,.535,.105,.08,web)
    elif kind=='Hand':
        hand_shell()
    elif kind=='LowerLeg':
        for t in [.009,.392]:
            tube([(t-.066,.044,0),(t,.053,0),(t+.066,.044,0)],web,.033)
        patch(0,0,.195,.788,.738,.057,web,cut=.18)
        panel_uv = centre_uv = rib_uv = None
        centre = web
        if palette.get('knee_chevrons'):
            # Use the spare sole region for moulded tread and the two raised ribs.
            centre = 406
            # Match the clipped corners to keep the four snaps and tread symmetric.
            panel_uv = (rubber+2,394,54,106)
            centre_uv = (centre+2,394,54,106)
            v,u = np.mgrid[:110,:58]
            phase = (v - .52*abs(u-29)) % 22
            tread = pixels[392:502,centre:centre+58,:3]
            tread[:] = np.array(palette['rubber'])/255
            tread[phase < 5] *= .48
            tread[phase > 16] *= 1.65
            rib_uv = (466,394,38,106)
            pixels[392:502,464:506,:3] = np.array(palette['metal'])/255*.76
        patch(0,0,.211,.655,.606,.067,rubber,base=.049,cut=.145,face_uv=panel_uv)
        patch(0,0,.22,.517,.362,.075,centre,base=.062,cut=.09,face_uv=centre_uv)
        for t in [.16,.26]: patch(0,0,t,.341,.036,.08,rubber,base=.07,face_uv=rib_uv)
        tube([(-.657,.049,0),(-.604,.077,.016),(-.513,.061,0)],cloth,.034)
    else:
        tube([(-.18,.053,0),(-.103,.064,0),(-.061,.069,0),(.068,.056,0),(.186,.037,0)],caps=True)
        tube([(-.183,.07,0),(-.16,.079,0),(-.094,.079,0),(-.077,.071,0)],black,.048)
        patch(0,0,.04,.48,.201,.07,rubber)
        for d in [-1,1]:
            for t in [-.003,.082]: patch(0,0,t,.404,.027,.078+.002*d,metal,d*.19,base=.066)
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(verts,[],faces)
    mesh.update()
    assert not mesh.validate()
    mesh.uv_layers.new().data.foreach_set('uv',np.asarray(uv,np.float32).ravel())
    obj=bpy.data.objects.new(name,mesh)
    scene.collection.objects.link(obj)
    obj.location=loc
    path='textures/'+name+'.png'
    img=bpy.data.images.new(name,512,512,alpha=False)
    img.pixels.foreach_set(np.clip(pixels,0,1).ravel())
    img.filepath_raw=str(root/path)
    img.file_format='PNG'
    img.save()
    mat=bpy.data.materials.new(name)
    mat.use_nodes=True
    node=mat.node_tree.nodes.new('ShaderNodeTexImage')
    node.image=img
    node.location=(-520,350)
    shader=mat.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Roughness'].default_value=.88
    mat.node_tree.links.new(node.outputs[0],shader.inputs[0])
    mesh.materials.append(mat)
    mesh.calc_loop_triangles()
    count=len(mesh.loop_triangles)
    print(name,count,flush=True)
    # Convex separation certificate for each triangle against the body AABB.
    for tri in mesh.loop_triangles:
        points=np.asarray([verts[j] for j in tri.vertices])
        half=np.array([w/2,.5,h/2])
        assert np.any(points.min(0)>half) or np.any(points.max(0)<-half), (name, points)
    assert 300<=count<=1500
    parts[name]=dict(object=name,offset=[0,0,0],size=[w,h,1],tris=count,texture=path)
    return obj

objects=[build(k,0) for k in ('UpperTorso','LowerTorso')]
objects.extend(build(k,d) for group in [('UpperArm','LowerArm','Hand'),('UpperLeg','LowerLeg','Foot')] for d in [1,-1] for k in group)

# Roblox-ready export. The scene faces +Y with the Left* objects at +X, which is
# the character's right, and Studio's FBX importer turns the file 180 deg about
# Y. So for export each shell is turned 180 deg about Z (front to -Y) and
# Left/Right names are swapped; the scene is restored afterwards for the .blend
# and the renders.
def swap_name(n):
    return 'Right'+n[4:] if n.startswith('Left') else 'Left'+n[5:] if n.startswith('Right') else n
def roblox_pose(on):
    turn=Matrix.Rotation(math.pi,4,'Z')
    for ob in objects:
        ob.data.transform(turn)
        ob.data.update()
        ob.location=(-ob.location.x,-ob.location.y,ob.location.z)
        ob.name=ob.name+'__tmp'
        ob.data.name=ob.name
    for ob in objects:
        ob.name=swap_name(ob.name[:-5])
        ob.data.name=ob.name
roblox_pose(True)
export_parts={swap_name(k):dict(v,object=swap_name(k)) for k,v in parts.items()}
(root/f'{outfit}.json').write_text(json.dumps(dict(units='studs',axes=axes,parts=export_parts),indent=2)+'\n')
for ob in objects: ob.select_set(True)
bpy.ops.export_scene.fbx(filepath=str(root/f'{outfit}.fbx'),use_selection=True,
    object_types={'MESH'},bake_anim=False,path_mode='RELATIVE',use_triangles=True,
    **{k:v for k,v in axes.items() if k not in ('conversion','blender','roblox')})
def verify_fbx():
    from io_scene_fbx import parse_fbx
    data,_=parse_fbx.parse(str(root/f'{outfit}.fbx'))
    def children(node,key):
        return [e for e in node.elems if e.id==key]
    def child(node,key):
        return children(node,key)[0]
    def props(node):
        return {p.props[0]:p.props[4:] for p in children(child(node,b'Properties70'),b'P')}
    settings=props(child(data,b'GlobalSettings'))
    assert settings[b'UpAxis']==[1] and settings[b'UnitScaleFactor']==[1.0]
    records=child(data,b'Objects')
    models={m.props[0]:m for m in children(records,b'Model')}
    geometry={g.props[0]:g for g in children(records,b'Geometry')}
    assert len(models)==len(geometry)==14
    checked=set()
    for c in children(child(data,b'Connections'),b'C'):
        if c.props[1] not in geometry: continue
        model=models[c.props[2]]
        name=model.props[1].split(b'\x00')[0].decode()
        ob=bpy.data.objects[name]
        p=props(model)
        v=np.array(child(geometry[c.props[1]],b'Vertices').props[0]).reshape(-1,3)
        expected=np.array([(x,z,-y) for x,y,z in (pt.co for pt in ob.data.vertices)])
        x,y,z=ob.location

        assert np.allclose(v,expected,atol=1e-6),name
        assert np.allclose(p[b'Lcl Translation'],(x,z,-y),atol=1e-6)
        assert np.allclose(p.get(b'Lcl Rotation',[0]*3),0,atol=1e-5)
        assert np.allclose(p.get(b'Lcl Scaling',[1]*3),1)
        checked.add(name)
    assert checked==set(export_parts)
    print('Verified all local FBX vertices and transforms',flush=True)
verify_fbx()
roblox_pose(False)

bpy.ops.wm.save_as_mainfile(filepath=str(root/f'{outfit}.blend'),relative_remap=True)

def box(loc,size,color):
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc)
    ob=bpy.context.object
    ob.dimensions=size
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    mod=ob.modifiers.new('Edges','BEVEL')
    mod.width=.022
    mod.segments=3
    mat=bpy.data.materials.new('Fit dummy')
    mat.diffuse_color=(*color,1)
    ob.data.materials.append(mat)

for ob in objects:
    w,h,d=parts[ob.name]['size']
    box(ob.location,(w,d,h),(.31,.33,.34))
box((0,0,5.25),(1.17,1,1.04),(.31,.33,.34))
box((0,0,-.093),(200,200,.11),(.14,.16,.18))
scene.world=bpy.data.worlds.new('Studio')
scene.world.color=(.52,.55,.6)
scene.render.engine='CYCLES'
scene.cycles.samples=6
scene.cycles.max_bounces=2
scene.cycles.use_denoising=True
scene.render.resolution_x=800
scene.render.resolution_y=960
scene.render.resolution_percentage=100
scene.view_settings.view_transform='AgX'
scene.view_settings.look='AgX - Medium High Contrast'
def point(ob):
    ob.rotation_euler=(Vector((0,0,2.85))-ob.location).to_track_quat('-Z','Y').to_euler()
for pos,power in [((4,5,8),580),((-4,-3,7),610),((-4,4,4),180)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    lamp=bpy.context.object
    lamp.data.energy=power
    lamp.data.size=5
    point(lamp)
bpy.ops.object.camera_add()
cam=scene.camera=bpy.context.object
cam.data.type='ORTHO'
cam.data.ortho_scale=6.52
for view,a in [('34',.61),('front',0),('side',pi/2),('back',pi)]:
    cam.location=(12*sin(a),12*cos(a),4.6 if view=='34' else 3.35)
    point(cam)
    scene.render.filepath=str(root/('preview_'+view+'.png'))
    bpy.ops.render.render(write_still=True)

cam.data.ortho_scale=2.24
target=Vector((1.59,0,2.77))
cam.location=target+Vector((8,6,-1.7))
cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler()
scene.render.filepath=str(root/'preview_hand.png')
bpy.ops.render.render(write_still=True)





