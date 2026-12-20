import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import gearkit_armor as a
from gearkit_armor import (panel, patch, part, mirror, stud, box, sides,
    CLOTH, TAPE, WEB, LOOP, BLACK, PAD, GRIP, THREAD)

a.start(__file__)
a.pi4 = a.heavy = False
import numpy as np

a.saddle(218,94,15,114)
for a.F in sides:
    front=a.F<0
    part('UpperTorso_Front' if front else 'UpperTorso_Back')
    panel(mirror([(216,-221),(243,-201),(243,21),(227,51),(218,88),
                  (220,181),(174,202),(129,199),(83,165),(54,157)]),165.2,189,PAD,6)
    patch(0,104,273,79,189,193,LOOP,7,True)
    patch(0,104,254,64,193,196,GRIP,4)
    if front:
        pockets=[(-49,200)]
        # Open radio sleeve, elastic retention strap and snap.
        patch(104,-35,92,181,189,197,CLOTH,12,True)
        patch(104,35,77,22,197,200,LOOP)
        patch(104,-63,93,123,197,202,PAD,9,True)
        for z in (-97,-20):
            patch(104,z,95,21,202,205,WEB,3)
        patch(104,10,26,93,201,205,TAPE)
        stud(104,-34,205)
        box(104,-201,48,41,6,9,BLACK)
    else:
        pockets=[(0,298)]
    for x,w in pockets:
        patch(x,-54,w,202,189,196,CLOTH,14,True)
        patch(x,-62,40,169,196,199,WEB,3)
        patch(x,23,w+4,62,199,203,PAD,12,True)
        for s in sides:
            stud(x+s*(w/2-29),12,203)
            patch(x+s*(w/2-16),-79,16,128,196,199,TAPE,3)
    part('UpperTorso_Harness')
    for s in sides:
        patch(s*211,159,87,126,180,192,WEB,11,True)
        patch(s*211,163,58,87,192,196,TAPE)
        for z in (148,165):
            box(s*211,a.F*197,z,69,9,8,BLACK)
        stud(s*211,126,196)
    for z in (-51,-148):
        a.elastic(z,94,158,192,'Cummerbund')
a.skirt()

def patrol(x,y,z,d,idx,pal):
    out=a.finish(x,y,z,d,idx,pal)
    glyph=np.array([[30,17,17,30,16,16,16],[14,17,17,31,17,17,17],
                    [31,4,4,4,4,4,4],[30,17,17,30,20,18,17],
                    [14,17,17,17,17,17,14],[16,16,16,16,16,16,31]])
    col=np.floor((np.where(y<0,x,-x)+105)/6).astype(int)
    row=np.floor((125-z)/6).astype(int)
    ink=(abs(y)>195)&(col>=0)&(col<35)&(row>=0)&(row<7)&(col%6<5)
    bits=glyph[(col//6)%6,row%7]
    out[ink&((bits>>(4-col%6).clip(0))%2==1),:3]=[231,228,203]
    return out

a.output('Varrow PI-4 patrol outer vest',4,(7000,9000),[96,100,74],patrol)
