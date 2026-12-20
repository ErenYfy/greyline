import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import gearkit_armor as a
from gearkit_armor import (panel, patch, part, mirror, stud, box, sides,
    CLOTH, TAPE, WEB, LOOP, BLACK, PAD, GRIP, THREAD)

a.start(__file__)
a.pi4 = a.heavy = False
# Broad load-bearing shoulder yokes with captive, ribbed side-release buckles.
a.saddle(226,111,25,95)
for s in sides:
    box(s*226,0,275,74,324,9,WEB,3)
    for y in (-108,104):
        box(s*226,y,266,116,43,32,PAD,6)
        box(s*226,y,283,88,36,7,TAPE,2)
for a.F in sides:
    part('UpperTorso_Front' if a.F<0 else 'UpperTorso_Back')
    # A deep box gusset and a second steep bevel around the ceramic insert.
    cut = mirror([(209,-220),(252,-177),(252,78),(234,111),
                  (162,184),(145,191),(82,191)])
    panel(cut,165.3,187,PAD,8)
    bag = [(x*.955,z*.947) for x,z in cut]
    panel(bag,185,205,TAPE,6)
    face = [(x*.875,z*.862) for x,z in cut]
    panel(face,202,216,CLOTH,6)
    a.h.rope([(x,a.F*204,z-392) for x,z in bag],3,TAPE,True,18,(0,1,0))
    patch(0,-177,355,36,214,217,WEB,6,True)
    for s in sides:
        patch(s*141,-174,47,38,217,218,TAPE,4)
    a.elastic(-89,113,193,211)
    for s in sides:
        x = s*221
        patch(x,151,108,158,177,200,PAD,14,True)
        patch(x,165,65,161,199,206,WEB,6,True)
        patch(x,105,78,61,205,214,BLACK,9)
        box(x,a.F*211,172,80,11,45,BLACK,5)
        for j in sides:
            box(x+j*35,a.F*211,139,10,12,32,BLACK,3)
            box(x+j*32,a.F*214,171,20,7,23,GRIP,3)
        box(x,a.F*212,141,37,8,35,GRIP,3)
        for z in (164,172,180):
            box(x,a.F*217,z,31,2,3,BLACK,.65)
        patch(x,100,54,30,213,218,WEB,4)
part('LowerTorso_Flap')
a.F = -1
skirt = mirror([(148,-331),(181,-313),(214,-248),(200,-225)])
panel(skirt,165.3,192,PAD,9)
panel([(x*.92,z+6 if z<-280 else z-5) for x,z in skirt],191,208,CLOTH,7)
patch(0,-249,330,28,207,212,WEB,5,True)
for s in sides:
    stud(s*142,-249,213,8)
a.output('Ostrin Kiln ceramic plate vest',5,(7000,10000),[150,132,100])
