import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import gearkit_armor as a
from gearkit_armor import (panel, patch, part, mirror, stud, box, sides,
    CLOTH, TAPE, WEB, LOOP, BLACK, PAD, GRIP, THREAD)

a.start(__file__)
a.pi4 = a.heavy = False
a.saddle(198,46,7,188)
for a.F in sides:
    part('UpperTorso_Front' if a.F<0 else 'UpperTorso_Back')
    # Long swimmer bevels, narrow top bridge and clipped bottom corners.
    cut = mirror([(212,-211),(243,-177),(243,-25),(231,6),
                  (130,168),(113,181),(91,184)])
    panel(cut,165.3,175,PAD,4)
    bag = [(x*.954,z*.947) for x,z in cut]
    panel(bag,174,187,CLOTH,6)
    a.h.rope([(x,a.F*185,z-392) for x,z in bag],2,TAPE,True,10,(0,1,0))
    patch(0,-178,362,26,187,190,WEB,6,True)
    part('UpperTorso_Harness')
    for s in sides:
        # Angled tails tie the plate corners to the narrow shoulder bridges.
        panel([(s*x,z) for x,z in [(88,131),(121,105),(221,188),
               (221,221),(175,221),(171,207)]],166,176,WEB,3)
        patch(s*198,198,49,54,176,180,TAPE,6,True)
        for z in (184,210):
            box(s*198,a.F*182,z,56,7,6,BLACK)
        for j in sides:
            box(s*198+j*25,a.F*182,197,6,7,26,BLACK)
        patch(s*198,197,41,20,180,185,WEB,3)
        # Through slots between three laminated bands. No backing on the wings.
        for z in (-143,-94,-45):
            a.side_return(s,z,23,180)
            patch(s*263,z,59,23,165.4,184,PAD,4)
            patch(s*240,z,108,22,184,192,WEB,4,True)
        for x in (199,278):
            patch(s*x,-94,20,126,188,193,TAPE,4)
            for z in (-143,-94,-45):
                box(s*x,a.F*193,z,13,2,3,THREAD,0)
part('LowerTorso_Flap')
a.F = -1
panel(mirror([(95,-283),(124,-275),(155,-240),(149,-225)]),165.3,182,CLOTH,5)
patch(0,-239,244,20,182,185,WEB,4)
a.output('Lumivane Featherline light plate vest',3,(5000,7000),[160,140,104])
