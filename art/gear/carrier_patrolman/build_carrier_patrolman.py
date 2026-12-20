import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import gearkit_armor as a
from gearkit_armor import (panel, patch, part, mirror, stud, box, sides,
    CLOTH, TAPE, WEB, LOOP, BLACK, PAD, GRIP, THREAD)

a.start(__file__)
a.pi4 = a.heavy = False
a.saddle(218,91,16,96,168.3)
for a.F in sides:
    front=a.F<0
    part('UpperTorso_Front' if front else 'UpperTorso_Back')
    panel(mirror([(216,-223),(246,-196),(246,24),(221,61),(219,122),
                  (234,194),(167,208),(140,194),(39,110 if front else 176)]),
          168.2,182,PAD,6)
    if front:
        for s in sides:
            # Pleated bellows pocket with a returned lid and twin snap tabs.
            x=111*s
            patch(x,-100,205,216,182,239,CLOTH,17,True)
            patch(x,-120,184,167,238,246,PAD,13,True)
            patch(x,-119,53,161,246,250,WEB,4)
            for k in sides:
                box(x+k*26,-250,-131,5,5,128,TAPE)
                box(x+k*101,-217,-110,10,9,153,TAPE)
            box(x,-215,5,209,71,16,WEB,5)
            patch(x,-33,209,99,245,255,CLOTH,16,True)
            for k in sides:
                patch(x+k*59,-57,34,81,254,260,TAPE,6)
                stud(x+k*59,-75,261,8)
        # Portable radio high on the wearer's left shoulder.
        x=164
        box(x,-211,150,87,58,185,BLACK,8)
        for k in sides:
            box(x+k*42,-212,148,9,54,149,GRIP,4)
        for u,r,l in [(28,7,93),(-23,12,24),(1,9,19)]:
            a.h.disc((x+u,-210,241+l/2-392),(0,0,1),r,l,BLACK,16)
            a.h.disc((x+u,-210,246-392),(0,0,1),r+2,12,a.SNAP,12)
        for z in (111,128,145):
            box(x+46,-213,z,7,26,10,BLACK)
        for z in range(153,219,9):
            box(x,-241,z,62,5,4,GRIP)
        patch(x,94,98,93,182,244,CLOTH,9,True)
        patch(x,97,103,34,243,250,TAPE)
        stud(x,97,251)
    else:
        patch(0,77,319,105,182,186,LOOP,9,True)
        patch(0,77,287,74,186,189,WEB,4)
    part('UpperTorso_Harness')
    for s in sides:
        patch(s*218,162,85,122,183,187,WEB,10,True)
        patch(s*218,172,54,101,187,192,TAPE)
        for z in (136,195):
            box(s*218,a.F*193,z,72,8,11,BLACK)
    for z in (-137,-40):
        a.elastic(z,92,218 if front else 158,191,inner=168.3)
    part('LowerTorso_Flap')
    panel(mirror([(163,-331),(208,-316),(233,-244),(223,-225)]),168.2,181,PAD,5)
    patch(0,-267,392,46,181,185,WEB,7,True)
    for s in sides:
        stud(s*162,-268,185)
a.output('Strake Patrolman load-bearing vest',2,(8000,10000),[44,50,64])
