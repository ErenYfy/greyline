from pathlib import Path
import runpy
globals().update({k:v for k,v in runpy.run_path(str(Path(__file__).resolve().parents[1]/"common.py")).items() if not k.startswith("_")})

# Bell half-length, optical axis, objective radius, tube radius
L,z,r,t = 165,40,26,15
span = 48
turn('Body',A,[(-L,19),(-L+3,21),(-L+27,21),(-L+31,19),(-L+49,19),
    (-span-17,t),(span+17,t),(L-46,r),(L-6,r),(L-4,r-1),(L,r-1),(L,r-3),(L-10,r-3),(L-10,t-2),(-L+7,t-2),(-L+7,18),(-L,18)],z,28,loop=True)
for a,b,radius in [(-L+.4,-L+6,17),(L-9,L-.4,r-4)]:
    drum('Retainer',S,a,b,radius+2,z,24,hole=radius)
    drum('Lens',G,a+2,b-2,radius+.2,z,24)
points.update(EyeRear=(-L+2.4,0,z),EyeFront=(L-2.4,0,z))
ribs('Focus',R,-L+6,-L+25,21,14,z,depth=1.5,width=4)
for x in (-span,span):
    drum('Rings',S,x-8,x+8,t+3,z,24,hole=t-.5)
    box('Rings',A,x,0,z,15,2*t+11,5,1)
    slab('Feet',A,[(x-10,6),(x+10,6),(x+6,13),(x+8,z-t+5),(x-8,z-t+5),(x-6,13)],18,1.3)
    drum('Rings',A,-t-7,-t-4,2.4,z,10,axis='Y',x=x)
    box('Clamp',S,x,0,4,29,27,8,1.4)
    screw(x,-13.5,4)
box('Saddle',A,0,0,z,26,2*t+4,2*t+3,4)
for axis,height in [('Z',16),('Y',10)]:
    sign=1 if axis=='Z' else -1
    end=t+height
    turn('Turrets',S,[(sign*a,b) for a,b in [(t,10),(t+4,10),(t+5,12),(end-1,12),(end,11)]],z,16,axis)
    drum('Turrets',A,sign*end,sign*(end+.8),8,z,16,axis=axis)
ribs('Turrets',A,t+6,t+16-1,12,12,z,'Z',width=2.5)
slab('Feet',S,[(-53,2),(53,2),(47,14),(30,8),(-30,8),(-47,14)],15,1)
build(__file__)
