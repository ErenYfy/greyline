from pathlib import Path
import runpy
globals().update({k:v for k,v in runpy.run_path(str(Path(__file__).resolve().parents[1]/"common.py")).items() if not k.startswith("_")})

clamp(42)
z,w,x=22,13,12
box('Deck',A,0,0,10,50,28,7,1.6)
def rim(t,d):
    a=w+d
    top=z+w*.78+d
    return [(x+t,y,b) for y,b in [(-a,12-d),(a,12-d),(a,top-6),(a-5,top),(-a+5,top),(-a,top-6)]]
loft('Hood',A,[rim(t,d) for t,d in [(-5,1.5),(-4,2.5),(5,2.5),(6,1.5),(6,-.5),(5,-1.5),(-4,-1.5),(-5,-.5)]],True)
loft('Lens',G,[rim(-1,0),rim(1,0)])
points.update(EyeRear=(x-1,0,z),EyeFront=(x+1,0,z))
slab('Emitter',P,[(-24,12),(-7,12),(-13,17),(-22,17)],22,1)
for s in (-1,1):
    slab('Brace',S,[(-6,12),(8,12),(8,25),(5,25)],3,.6,13*s)
    screw(13,15*s,18,2.6)
drum('Dial',S,16,18,4,axis='Z',x=-17,n=16)
box('Dial',R,-17,0,18,5,1,.4,.12)
build(__file__)
