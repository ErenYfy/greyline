import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import gearkit_carrier as c
import gearkit_armor as a
from gearkit_armor import (panel, patch, part, mirror, stud, box, sides,
    CLOTH, TAPE, WEB, LOOP, BLACK, PAD, GRIP, THREAD)

a.start(__file__)
a.pi4=a.heavy=False
c.C=2
a.shoulders()
for a.F in sides:
    front=a.F<0
    part('UpperTorso_Front' if front else 'UpperTorso_Back')
    panel(mirror([(229,-223),(252,-201),(252,52),(235,97),(191,169),
                  (141,181),(116,181),(53,149 if front else 155)]),165.3,174,PAD,4)
    for z in (-181,-113,-45):
        panel(mirror([(201,z-32),(240,z-21),(240,z+29),(191,z+33),(97,z+26)]),
              173,177,CLOTH,2,False)
    panel(mirror([(224,-11),(239,10),(229,66),(177,155),(118,155),(72,124)]),173,177,CLOTH,2)
    if front:
        patch(0,-46,35,338,177,181,TAPE,6)
        for z in (-183,-104,-25,54,104):stud(0,z,183,5)
        # Doubled radio keeper and microphone clip tab
        patch(121,67,114,60,177,180,LOOP,6)
        for x in (81,160):box(x,-181,68,15,6,36,WEB)
        patch(121,68,93,26,183,184.6,WEB,3)
        patch(134,1,29,60,178,183,WEB,3)
        box(134,-182,-24,36,5,7,BLACK)
        for x in (-157,-126,-95):
            patch(x,29,28,105,177,182,PAD,5)
            patch(x,76,28,13,181,184,TAPE,2)
    else:
        patch(0,63,338,96,177,181,LOOP,8,True)
        patch(0,63,312,73,181,183,THREAD,4)
    part('UpperTorso_Harness')
    for s in sides:
        a.side_return(s,-92,224,181)
        patch(s*242,-92,99,224,165.3,178,PAD,11,True)
        for z in (-144,-46):
            patch(s*228,z,130,83,178,181,LOOP,10)
            patch(s*231,z,119,69,181,183,WEB,7)
            for x in (242,254,266,278):box(s*x,a.F*183.6,z,4,1.5,53,TAPE,0)
    part('LowerTorso_Flap')
    panel(mirror([(194,-331),(223,-318),(238,-239),(228,-225)]),165.3,177,PAD,4)
    patch(0,-266,411,51,177,181,CLOTH,8,True)
    if front:
        patch(0,-272,35,91,181,183,TAPE,5)
        stud(0,-266,183,5)

def navy(x,y,z,d,idx,pal):
    out=c.finish(x,y,z,d,idx,pal)
    label=idx==next(i for i,p in enumerate(a.patterns,9) if p[0]==THREAD)
    out[label,:3]=[169,174,177]+(out[label,:3]-[50,56,72])*.48
    return out

a.output('Strake Beat-2',2,(5000,7000),[44,50,64],navy)
