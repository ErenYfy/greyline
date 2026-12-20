import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import gearkit_armor as a
from gearkit_armor import (panel, patch, part, mirror, stud, box, sides,
    CLOTH, TAPE, WEB, LOOP, BLACK, PAD, GRIP, THREAD)

a.start(__file__)
a.pi4 = a.heavy = False
a.saddle(202,54,5,129)
for a.F in sides:
    front = a.F < 0
    part('UpperTorso_Front' if front else 'UpperTorso_Back')
    # A short shirt cut with bias-bound V and a shallow rear neckline.
    neck = [(14,43),(5,39)] if front else [(77,164),(32,159)]
    outline = mirror([(138,-206),(171,-202),(220,-183),(239,-165),
                      (242,-145),(242,-6),(219,12),(201,39),(190,81),
                      (190,112),(213,187),(203,198),(173,198),(156,189)]+neck)
    panel(outline,165.25,169,CLOTH,2)
    part('UpperTorso_Harness')
    for s in sides:
        patch(s*201,171,56,94,169,170.5,LOOP,7)
        patch(s*201,182,51,89,170,172,WEB,6,True)
        box(s*201,a.F*172,154,44,1,3,THREAD,0)
        a.side_return(s,-83,126,169.8)
        patch(s*246,-83,94,126,165.3,169,PAD,9)
        patch(s*168,-83,221,132,169.8,170.7,LOOP,15)
        panel([(s*x,z) for x,z in [(76,-122),(91,-141),(285,-143),
              (293,-133),(293,-33),(286,-23),(91,-25),(76,-44)]],
              170.5,172,WEB,1)
        patch(s*91,-83,25,85,172,173,TAPE,8)
        for x in (259,266,273):
            box(s*x,a.F*172,-83,2,1.6,106,TAPE,0)

a.output('Hollowmere Undercover concealable vest',1,(3000,5000),[24,24,24])
