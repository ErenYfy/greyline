import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import gearkit_armor as a
from gearkit_armor import (panel, patch, part, mirror, stud, box, sides,
    CLOTH, TAPE, WEB, LOOP, BLACK, PAD, GRIP, THREAD)

a.start(__file__)
a.pi4 = a.heavy = False
a.saddle(213,78,9,108)
for s in sides:
    for y in (-105,105):
        box(s*213,y,257,81,27,15,WEB,3)
for a.F in sides:
    front=a.F<0
    part('UpperTorso_Front' if front else 'UpperTorso_Back')
    # Scooped neck, curved armholes and a long rounded tail.
    neck=69 if front else 138
    outline=mirror([(95,-223),(165,-216),(205,-201),(231,-180),(245,-148),
                    (245,-15),(236,12),(213,36),(195,76),(195,135),
                    (207,184),(191,198),(158,197),(137,187),
                    (113,neck+53),(89,neck+27),(58,neck+9),(24,neck)])
    panel(outline,165.2,175,PAD,4)
    part('UpperTorso_Harness')
    for s in sides:
        patch(s*210,160,79,115,174,177,LOOP,13)
        patch(s*211,172,70,111,177,180,WEB,13,True)
        patch(s*211,134,59,23,180,183,TAPE,4)
    for z in (-126,-40):
        a.elastic(z,79,107 if front else 148,179)
a.output('Concealable soft vest',2,(5000,7000),[96,100,74])
