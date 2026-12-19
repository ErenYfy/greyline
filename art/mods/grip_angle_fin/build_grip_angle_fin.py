from pathlib import Path
import runpy
globals().update({k:v for k,v in runpy.run_path(str(Path(__file__).resolve().parents[1]/"common.py")).items() if not k.startswith("_")})

clamp(64,True)
slab('Body',P,[(-36,-7),(30,-7),(34,-14),(26,-19),(14,-19),(-34,-65),(-47,-62),(-51,-55),(-19,-20),(-34,-19)],24,2.4)
slab('Stop',A,[(17,-15),(33,-11),(35,-30),(31,-34),(26,-32)],21,1.5)
slab('Heel',R,[(-54,-55),(-48,-49),(-27,-60),(-28,-65),(-34,-70),(-45,-67),(-52,-62)],27,2)
for i in range(6):
    x,z=5-6*i,-26-5.75*i
    slab('Tread',R,[(x-5,z),(x,z+4),(x+3,z+1),(x-2,z-3)],26,.8)
for side in (-1,1):
    slab('Inlay',A,[(-43,-54),(-15,-23),(-3,-23),(-36,-56)],1,.3,12*side)
    for x,z in [(-35,-49),(-14,-27)]:
        screw(x,12.5*side,z,2)
points['LeftGrip']=(-15,0,-40)
for i in range(3):
    box('Stop',R,33,0,-18-i*4,4,22,2,.6)
build(__file__)
