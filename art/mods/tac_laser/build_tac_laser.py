from pathlib import Path
import runpy
globals().update({k:v for k,v in runpy.run_path(str(Path(__file__).resolve().parents[1]/"common.py")).items() if not k.startswith("_")})

clamp(48)
box('Body',A,0,0,17,60,34,21,4)
box('Cover',P,-3,0,26,47,29,6,2)
for i in range(5):
    box('Tread',R,-20+5*i,0,29,3,21,2,.6)
turn('Emitter',S,[(26,9),(31,9),(32,8),(34,8),(35,7)],18,24,y=-7,hole=4.5)
drum('Lens',G,31,34,5,18,24,y=-7)
drum('Dial',A,28,33,6,17,16,y=9)
drum('Dial',S,32,34,4,17,12,y=9)
box('Switch',R,-31,0,17,8,21,12,2)
for x in (-20,19):
    screw(x,-17,17)
drum('Dial',S,27,31,6,n=16,axis='Z',x=11)
ribs('Dial',A,28,31,6,10,axis='Z',x=11)
points['Laser']=(34,-7,18)
slab('Panel',P,[(-14,12),(8,12),(14,18),(14,22),(-9,22),(-14,17)],2,.6,-17)
for i in range(4):
    a=-10+i*5
    slab('Panel',R,[(a,14),(a+2,14),(a+6,20),(a+4,20)],1.5,.3,-18)
build(__file__)
