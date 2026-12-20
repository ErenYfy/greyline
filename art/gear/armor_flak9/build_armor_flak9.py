import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import gearkit_armor as a
from gearkit_armor import (panel, patch, part, mirror, stud, box, sides,
    CLOTH, TAPE, WEB, LOOP, BLACK, PAD, GRIP, THREAD)

a.start(__file__)
a.pi4 = a.heavy = False
a.saddle(225,104,17,134,role='Collar')
for a.F in sides:
    front = a.F < 0
    part('UpperTorso_Front' if front else 'UpperTorso_Back')
    panel(mirror([(213,-222),(251,-195),(251,76),(240,128),
                  (235,206),(202,221),(101,203),(33,173)]),165.3,172,PAD,3)
    # Broad rolled baffles, with the stitch line dipping at the placket.
    for i in range(5):
        z = -221+i*78
        w = [241,250,250,247,233][i]
        edge = [(42,z),(w-18,z+9),(w,z+22),(w,z+74),
                (w-15,z+85),(43,z+76)]
        if front:
            for s in sides:
                panel([(s*x,y) for x,y in [(9,z+8)]+edge+[(9,z+68)]],
                      171,188,CLOTH,8,False)
        else:
            panel(mirror(edge),171,188,CLOTH,8,False)
    if front:
        patch(1,-19,61,407,172,190,TAPE,9,True)
        patch(5,-19,47,401,190,193,CLOTH,7)
        for z in range(-185,166,67):
            stud(6,z,194,10)
    part('UpperTorso_Collar')
    for s in sides:
        a.side_return(s,-74,278,183)
        patch(s*257,-74,76,275,165.4,186,PAD,14,True)
        for z in (-174,-108,-42,24):
            patch(s*256,z,73,62,185,192,CLOTH,11)
        patch(s*270,-74,28,260,192,194,WEB,6,True)
        for z in (-176,24):
            stud(s*270,z,194,7)
        patch(s*223,170,98,93,176,189,PAD,14,True)
        if front:
            # Turned-down corners frame the throat. Higher roll protects the nape.
            panel([(s*x,z) for x,z in [(22,151),(170,166),(204,198),
                   (204,267),(186,278),(151,276),(44,229),(22,203)]],
                  170,194,PAD,10)
            a.h.rope([(s*x,a.F*192,z-392) for x,z in
                      [(24,159),(24,203),(45,228),(151,274),(184,276),(201,266)]],
                     3,TAPE,False,10,(0,1,0))
            box(s*188,0,272,35,354,44,PAD,6)
            a.h.rope([(s*188,y,z-392) for y,z in
                      [(-174,268),(-133,285),(-68,305),(118,323),(173,322)]],
                     17,PAD,False,12,(1,0,0))
            box(s*188,70,296,34,205,38,PAD,7)
    if not front:
        panel(mirror([(173,174),(203,198),(203,309),(179,335),(86,341)]),
              170,194,PAD,10)
        patch(0,245,380,16,194,195,TAPE,5)
    part('LowerTorso_Flap')
    for z,w in [(-251,492),(-303,458)]:
        patch(0,z,w,51,165.3,186,CLOTH,14,True)
    if front:
        patch(4,-274,52,98,185,191,WEB,7,True)
        stud(6,-260,192,10)
a.output('Grimwald Flak-9 soft armor',3,(6000,8000),[84,90,62])
