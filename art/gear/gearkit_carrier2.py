"""Three independent carrier patterns. Dimensions are millimetres in Blender axes."""
from math import sin, cos, pi
from mathutils import Vector
import sys
import gearkit as g
import gearkit_armor as a
import gearkit_carrier as c
from gearkit_armor import (h, part, sides, panel, mirror, patch, box, stud,
                           CLOTH, TAPE, WEB, LOOP, BLACK, SNAP, PAD, GRIP, THREAD)


def face(sign):
    a.F = sign
    part('UpperTorso_Front' if sign < 0 else 'UpperTorso_Back')


def hose(path, radius, mat):
    points = list(map(Vector, path))
    rows = []
    u = Vector((1, 0, 0))
    for i, p in enumerate(points):
        axis = (points[min(i+1, len(points)-1)] - points[max(i-1, 0)]).normalized()
        v = axis.cross(u).normalized()
        u = v.cross(axis)
        rows.append([p + radius*(cos(j*pi/5)*u + sin(j*pi/5)*v) - Vector((0,0,392))
                     for j in range(10)])
    h.loft(rows, mat)


def phalanx():
    for f in sides:
        face(f)
        panel(mirror([(211,-222),(250,-194),(250,119),(231,159),(170,202),
                      (116,211),(80,201)]),168.2,181,PAD,5)
        panel(mirror([(197,-213),(239,-178),(239,97),(227,143),(155,194),
                      (102,192)]),180,204,CLOTH,10)
        # Recessed edge binding and smooth centre cushion.
        panel(mirror([(164,-194),(198,-158),(198,91),(135,175)]),204,207,PAD,2)
        if f > 0:
            for z in (-135,-84,-33,18):
                a.loops(z,345,207)
            patch(0,92,233,73,207,212,LOOP,8,True)
            h.loft([[(x,y+j*6,151+k*13-392) for j,k in [(-1,-1),(1,-1),(1,1),(-1,1)]]
                    for x,y in [(-101,205),(-70,231),(70,231),(101,205)]],WEB,bev=2)
        else:
            for s in sides:
                patch(149*s,-179,36,45,207,212,WEB)
                stud(149*s,-181,213)
    c.yoke(True)
    c.wings(True)
    for f in sides:
        for s in sides:
            face(f)
            hose([(s*x,f*208,z) for x,z in [(137,-194),(164,-192),(195,-156),
                  (196,-121),(196,72),(193,91),(135,172),(96,173)]],3,TAPE)
            part('UpperTorso_Cummerbund')
            for z in (-123,-75):
                patch(s*218,z,23,36,221,226,TAPE,3)
                for j in sides:
                    box(s*218,f*227,z+12*j,19,2,3,THREAD,0)
            for x in (216,267):
                stud(s*x,-151,218,7)
                h.disc((s*x,f*220,-543),(0,f,0),3,3,BLACK)
            patch(s*242,-174,77,24,215,220,WEB,3)
            for x in (216,267):
                stud(s*x,-174,221,5)
            for z in (-279,-295):
                part('LowerTorso_Flap')
                patch(184*s,z,99,16,195,199,TAPE,3)
    part('LowerTorso_Flap')
    for f in sides:
        a.F=f
        for s in sides:
            # Independent kidney wings taper away from the hips.
            panel([(s*x,z) for x,z in [(88,-225),(267,-225),(281,-249),
                  (251,-302),(197,-326),(119,-306)]],168.2,195,PAD,7)
            patch(184*s,-255,139,39,195,201,WEB,6,True)
            stud(229*s,-255,202)
    a.F=-1
    panel(mirror([(77,-328),(109,-313),(128,-225)]),194,204,CLOTH,4)
    part('UpperTorso_Harness')
    hose([(-146,205,126),(-162,220,170),(-188,213,225),(-198,191,265),
          (-201,164,284),(-201,135,289),(-201,-137,289),(-201,-177,282),
          (-198,-205,266),(-186,-223,234),(-164,-229,186),
          (-126,-227,141),(-69,-222,110),(-30,-221,78),(-25,-221,59)],9,BLACK)
    for y in (-83,85):
        box(-201,y,290,35,22,22,WEB,4)
    face(-1)
    patch(-120,139,30,51,207,239,TAPE,6,True)
    stud(-120,151,240)
    for z,r,l,m in [(60,13,22,GRIP),(46,15,9,SNAP),(33,12,19,BLACK)]:
        h.disc((-25,-221,z-392),(0,0,1),r,l,m,12)
    box(-25,-222,16,30,18,23,GRIP,6)


def dump():
    # Soft folded shell and rolled oval opening with a recessed lining.
    def ring(z,w,d,fold=0):
        points=[]
        for i in range(32):
            t=i*pi/16
            r=1+fold*sin(t*7)
            points.append((-174+w*cos(t)*r,-227+d*sin(t)*r,z+4*sin(3*t)-392))
        return points
    h.loft([ring(z,w,d,k) for z,w,d,k in [(-217,57,20,.06),(-205,78,28,.06),
            (-157,91,31,.08),(-99,90,32,.04),(-60,85,32,0),(-60,79,26,0),
            (-95,79,26,0)]],CLOTH)
    h.loft([ring(-95,79,26),ring(-93,79,26)],GRIP)
    h.loft([ring(z,w,d) for z,w,d in [(-77,86,33),(-60,89,35),(-55,83,32),
            (-56,77,25),(-76,77,25)]],TAPE,loop=True)
    box(-175,-260,-71,21,10,19,BLACK,3)
    hose([(-181,-260,-73),(-185,-262,-113),(-180,-262,-120),
          (-172,-262,-120),(-167,-262,-110),(-169,-260,-73)],2,GRIP)


def drift():
    c.bags(True)
    c.yoke(True)
    c.wings(False)
    face(-1)
    patch(-167,-104,129,91,190,205,WEB,9,True)
    dump()
    # Tear-away trauma kit with perimeter zipper and pull handle.
    patch(19,-73,188,191,190,210,TAPE,26,True)
    patch(19,-73,182,178,209,234,GRIP,24)
    patch(19,-73,178,172,233,253,CLOTH,25,True)
    patch(19,-78,105,95,253,257,LOOP,8,True)
    for w,l,d in [(61,20,259),(20,61,260)]:
        box(19,-d,-78,w,3,l,THREAD,1)
    for x in (-19,57):
        box(x,-234,20,19,13,38,WEB)
    box(19,-234,38,94,15,15,BLACK,4)
    for z in (-41,-66):
        box(112,-230,z,14,16,13,SNAP)
        box(119,-238,z-12,9,9,33,BLACK)
    # Radio on wearer's left, with antenna boot, rotary controls and keeper.
    patch(188,37,115,204,190,243,BLACK,10)
    patch(188,-11,126,133,191,252,CLOTH,10,True)
    patch(188,23,126,28,252,257,WEB)
    patch(188,87,81,39,243,246,GRIP)
    for z in (74,83,92,101):
        box(188,-247,z,61,3,3,BLACK,0)
    for x,z,r,l in [(156,150,13,26),(186,147,10,19),(220,154,11,33),
                    (279,334,7,12)]:
        h.disc((x,-218,z-392),(0,0,1),r,l,BLACK,12)
    hose([(220,-218,166),(223,-218,192),(236,-218,232),
          (259,-218,281),(279,-218,333)],5,BLACK)
    hose([(136,-216,48),(139,-225,122),(151,-247,132),(213,-247,132),
          (237,-233,123),(243,-221,47)],4,GRIP)
    face(1)
    patch(0,-17,305,382,190,222,TAPE,42,True)
    patch(0,-23,273,356,221,267,CLOTH,46,True)
    patch(0,99,275,111,266,278,PAD,24,True)
    for s in sides:
        patch(s*121,24,24,167,263,271,WEB,4,True)
        for z in (4,47,90):
            box(s*121,273,z,33,8,19,TAPE,2)
        stud(s*119,-129,275)
    for x in (-83,83):
        patch(x,-176,29,53,266,272,TAPE,4,True)
        stud(x,-177,273)
    patch(0,61,42,68,278,285,WEB,5,True)
    stud(0,46,285)
    for z in (-38,-132):
        patch(0,z,278,31,267,274,WEB,4)
        box(76,278,z,38,12,40,BLACK,4)
        box(76,285,z,20,4,26,TAPE)


def lowline():
    face(-1)
    panel(mirror([(162,-188),(192,-158),(192,62),(111,159)]),168.2,181,TAPE,5)
    panel(mirror([(151,-179),(183,-147),(183,59),(106,150)]),180,199,CLOTH,8)
    patch(0,-156,301,37,199,203,TAPE,6,True)
    for s in sides:
        patch(s*208,-118,68,49,169,179,WEB,5,True)
        panel([(s*x,z) for x,z in [(99,111),(146,67),(235,133),(197,188)]],
              169,186,WEB,4)
        stud(s*137,-157,204)
        patch(s*165,-116,45,65,199,205,WEB,6,True)
        patch(s*133,84,38,47,199,204,TAPE,6,True)
        for z in (-116,84):
            x=s*(165 if z<0 else 133)
            stud(x,z,206,6)
            for j in sides:
                box(x,-206,z+j*16,29,3,4,THREAD,1)
    face(1)
    patch(0,-118,484,49,168.2,178,WEB,5,True)
    patch(0,63,429,44,169,177,WEB,4,True)
    for s in sides:
        x=211*s
        patch(x,57,58,381,177,185,WEB,5,True)
        for z in (-118,63):
            patch(x,z,66,54,185,190,TAPE,6,True)
            stud(x,z,191)
        part('UpperTorso_Harness')
        box(x,0,256,58,356,7,WEB,2)
        for j in sides:
            box(x+j*24,0,260,5,351,3,TAPE,1)
        for f in sides:
            a.F=f
            patch(x,200,58,125,169,179,WEB,6,True)
            patch(x,214,44,85,179,184,TAPE,4,True)
            box(x,f*184,241,65,16,23,GRIP,3)
        c.buckle(x,180,190,55)
        # Webbing keepers and moulded release tabs.
        for y in (-105,105):
            h.box((x,y,260-392),(66,28,16),GRIP,4,seg=2)
            for j in sides:
                box(x+j*25,y,268,6,26,3,TAPE,1)
        for j in sides:
            box(x+j*22,-194,145,12,16,36,BLACK,4)
            for z in (137,145,153):
                box(x+j*22,-202,z,10,3,4,GRIP,1)
        patch(x,144,36,35,186,202,BLACK,6)
        face(-1)
        hose([(s*u,-200,z) for u,z in [(122,-171),(149,-170),(174,-144),
              (175,-113),(175,55),(110,140),(82,142)]],3,TAPE)
        face(1)
        for j in sides:
            box(x+j*32,190,-32,7,10,42,BLACK,2)
            box(x,190,-32+j*18,64,10,7,BLACK,2)
        box(x,190,-32,61,10,7,BLACK,2)
        patch(x,-10,52,75,194,199,WEB,4,True)
        box(x,193,23,61,19,20,GRIP,3)
        for z in (63,-118):
            for j in sides:
                stud(x+j*21,z,191,4)
                box(x,192,z+j*17,49,3,4,THREAD,1)
        face(1)
    part('UpperTorso_Cummerbund')
    for a.F in sides:
        for s in sides:
            c.return_edge(s,-118,51,186)
            patch(s*243,-118,93,46,176,187,WEB,4,True)
            for j in sides:
                box(s*246+j*16,a.F*191,-118,7,10,56,BLACK,2)
                box(s*246,a.F*191,-118+j*26,36,10,7,BLACK,2)
            box(s*246,a.F*191,-118,8,9,47,BLACK)
            box(s*245,a.F*196,-118,26,5,37,TAPE)


def build(file):
    a.start(file)
    assert g.body["UpperTorso"][1][0] == 0.56
    a.pi4=False
    cut,c.C,c.D,c.W,title,color,lo,hi={
        'carrier_phalanx':(phalanx,4,205,250,'Ostrin Phalanx','545A3E',10000,12000),
        'carrier_drift3':(drift,3,191,244,'Lumivane Drift-3','626462',8000,11000),
        'carrier_lowline4':(lowline,4,200,242,'Tolvane Lowline-4','181818',8000,9000)
    }[a.root.name]
    cut()
    c.deliver(title,color,lo,hi,a.finish)
    if cut is lowline and 'count' not in sys.argv:
        for name in ('README.md','CHECKS.md'):
            path=a.root/name
            path.write_text(path.read_text().replace('Front and back panels 484 mm',
                'Single 384 mm front plate bag (68.6% of torso), open H back. Mounting tabs and rear belt span 484 mm'))
