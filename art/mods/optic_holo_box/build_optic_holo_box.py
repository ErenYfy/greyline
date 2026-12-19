from pathlib import Path
import runpy
globals().update({k:v for k,v in runpy.run_path(str(Path(__file__).resolve().parents[1]/"common.py")).items() if not k.startswith("_")})

clamp(82)
z,w,x=37,19,-9
box('Deck',A,0,0,10,90,40,7,1.6)
def rim(t,d):
    a=w+d
    top=z+w*.78+d
    return [(x+t,y,b) for y,b in [(-a,12-d),(a,12-d),(a,top-6),(a-5,top),(-a+5,top),(-a,top-6)]]
loft('Hood',A,[rim(t,d) for t,d in [(-21,2),(-19,4),(16,4),(18,2),(18,0),(16,-1),(-19,-1),(-21,0)]],True)
loft('Lens',G,[rim(-1,0),rim(1,0)])
points.update(EyeRear=(x-1,0,z),EyeFront=(x+1,0,z))
slab('Battery',P,[(7,12),(44,12),(44,21),(38,26),(11,26)],32,2)
for s in (-1,1):
    for a in (-21,1):
        screw(a,23*s,21,3.8)
    box('Skirt',S,-9,18*s,13,41,9,10,1.7)
turn('Cap',S,[(41,6),(43,7),(45,6)],19,20,y=-5)
for i in range(5):
    box('Tread',R,15+i*4,0,26,2.4,24,1.6,.5)
for a in (-9,9):
    box('Controls',R,-36,a,14,9,13,6,1.5)
for side in (-1,1):
    slab('Panel',P,[(-26,30),(-1,30),(4,36),(4,43),(-21,43),(-26,38)],1.8,.5,23*side)
    for i in range(5):
        a=-23+4*i
        slab('Panel',A,[(a,33),(a+2,33),(a+6,40),(a+4,40)],1.4,.3,24*side)
build(__file__)
