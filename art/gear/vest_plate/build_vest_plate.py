import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import gearkit_armor as a
from gearkit_armor import (panel, patch, part, mirror, stud, box, sides,
    CLOTH, TAPE, WEB, LOOP, BLACK, PAD, GRIP, THREAD)

a.start(__file__)
a.pi4 = a.heavy = False
a.shoulders()
for a.F in sides:
    part('UpperTorso_Front' if a.F<0 else 'UpperTorso_Back')
    # Chamfered strike face in a bound envelope. Closure folds under the plate.
    panel(mirror([(220,-212),(249,-184),(249,52),(224,96),(153,168),
                  (138,174),(77,174)]),165.2,184,PAD,6)
    panel(mirror([(195,-198),(226,-170),(226,45),(215,69),(148,149),
                  (135,155)]),183,201,CLOTH,8)
    for _,cut,_ in a.patterns[-2:]:
        depth=199 if cut[:,0].max()==226 else 181
        a.h.rope([(x,a.F*depth,z-392) for x,z in cut],3,TAPE,True,18,(0,1,0))
    patch(0,-183,400,34,201,205,WEB,6,True)
    for s in sides:
        patch(s*151,-184,48,30,205,206.8,TAPE)
    for s in sides:
        for x in (194,202):
            box(s*x,a.F*205,-89,5,4,94,TAPE)
    a.elastic(-89,132,163,201,'Cummerbund')
part('LowerTorso_Flap')
for a.F in sides:
    panel(mirror([(137,-273),(178,-265),(205,-239),(191,-225)]),165.2,187,PAD,6)
a.output('Slick plate carrier',4,(7000,10000),[96,100,74])
