import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import gearkit_armor as a
from gearkit_armor import (panel, patch, part, mirror, stud, box, sides,
    CLOTH, TAPE, WEB, LOOP, BLACK, PAD, GRIP, THREAD)

a.start(__file__)
a.pi4 = a.heavy = False
a.saddle(222,112,19,122)
for a.F in sides:
    front=a.F<0
    part('UpperTorso_Front' if front else 'UpperTorso_Back')
    panel(mirror([(226,-223),(252,-201),(252,193),(231,222),(197,222),
                  (154,215),(122,209),(32,204)]),165.2,172,PAD,3)
    # Padded channels terminate at the zipper tape.
    for j in range(6):
        z=-184+j*65
        if front:
            for s in sides:
                patch(s*129,z,231,64,172,177,CLOTH,12,True)
        else:
            patch(0,z,490,64,172,178,CLOTH,12,True)
    if front:
        for s in sides:
            x=s*119
            patch(x,-123,183,181,177,181,PAD,16,True)
            patch(x,-124,43,161,181,182,WEB,4)
            patch(x,-56,189,63,182,183.8,CLOTH,11,True)
            for k in sides:
                stud(x+k*59,-64,183.2)
        patch(0,-29,32,388,172,178,GRIP,4)
        for z in range(-214,162,9):
            box(0,-179,z,12,4,5,a.SNAP,0)
        box(0,-181,152,19,7,24,BLACK)
        patch(0,125,12,53,182,184.5,a.SNAP,2)
    a.elastic(-89,225,214,179)
    part('UpperTorso_Harness')
    for s in sides:
        patch(s*222,198,103,103,172,180,PAD,13,True)
        # Split collar clears the rounded head even at its widest point.
        if front:
            panel([(s*x,z) for x,z in [(16,167),(194,168),(200,282),
                   (189,302),(99,302),(66,282),(16,224)]],170,183,PAD,5)
    if not front:
        patch(0,234,397,143,170,183,PAD,17,True)
    part('LowerTorso_Flap')
    for z in (-250,-302):
        patch(0,z,487,51,165.2,179,CLOTH,10,True)
    if front:
        patch(0,-275,32,99,179,183,GRIP)
        for z in range(-318,-226,9):
            box(0,-183,z,12,3,5,a.SNAP,0)
part('UpperTorso_Harness')
for s in sides:
    box(s*186,0,279,28,351,57,PAD,7)
    box(s*186,0,302,29,346,10,TAPE,4)
a.output('Strake Beat-2 quilted flak jacket',2,(5000,7000),[44,50,64])
