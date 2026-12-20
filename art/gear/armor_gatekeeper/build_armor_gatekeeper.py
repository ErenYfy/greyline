import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import gearkit_armor as a
from gearkit_armor import (panel, patch, part, mirror, stud, box, sides,
    CLOTH, TAPE, WEB, LOOP, BLACK, PAD, GRIP, THREAD)

a.start(__file__)
a.pi4 = a.heavy = False
a.saddle(223,102,17,114)
for s in sides:
    for y in (-114,114):
        box(s*223,y,263,106,38,25,TAPE,4)
        box(s*223,y,276,81,31,5,WEB)
for a.F in sides:
    front = a.F < 0
    part('UpperTorso_Front' if front else 'UpperTorso_Back')
    # High, shallow square neckline and continuous straight sides to the belt.
    panel(mirror([(228,-223),(252,-207),(252,79),(242,111),(238,198),
                  (221,216),(190,216),(158,202),(104,168),(71,157)]),
          165.3,184,CLOTH,8)
    plate = mirror([(115,-166),(142,-156),(154,-128),(154,44),
                    (140,77),(105,113),(81,120)])
    panel(plate,183,190,PAD,3,False)
    a.h.rope([(x,a.F*190,z-392) for x,z in plate],2.7,TAPE,True,18,(0,1,0))
    if not front:
        patch(0,61,249,75,189,193,LOOP,8,True)
        patch(0,61,234,61,193,195,THREAD,5)
    part('UpperTorso_Harness')
    for s in sides:
        patch(s*218,168,102,124,179,187,PAD,14,True)
        patch(s*218,178,78,99,187,190,WEB,9,True)
        patch(s*218,151,84,25,190,194,TAPE,5)
        a.side_return(s,-74,296,181)
        patch(s*247,-74,94,296,165.4,186,PAD,14,True)
        patch(s*231,-78,119,276,184,189,LOOP,12)
        panel([(s*x,z) for x,z in [(174,-181),(205,-210),(283,-210),
               (294,-198),(294,43),(278,55),(212,55),(174,17)]],
              188,193,CLOTH,3)
        patch(s*188,-80,24,164,193,195,TAPE,6)
        for z in (-146,-13):
            box(s*188,a.F*195,z,19,1.5,4,WEB,.5)
    part('LowerTorso_Flap')
    patch(0,-278,500,106,165.3,184,CLOTH,15,True)
    patch(0,-310,465,24,184,188,TAPE,6,True)
    for s in sides:
        a.side_return(s,-276,102,184)
        patch(s*238,-276,110,101,165.4,188,PAD,12,True)
        patch(s*236,-275,112,83,187,192,CLOTH,10,True)
        patch(s*194,-276,19,69,192,194,TAPE,4)
a.output('Cairnfield Gatekeeper patrol armor',3,(6000,8000),[98,100,98])
