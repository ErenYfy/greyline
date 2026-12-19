from pathlib import Path
import runpy
globals().update({k:v for k,v in runpy.run_path(str(Path(__file__).resolve().parents[1]/"common.py")).items() if not k.startswith("_")})

clamp(58)
z=34
slab('Saddle',A,[(-32,7),(33,7),(22,25),(-20,25)],27,2)
turn('Body',A,[(-50,17),(-47,20),(-26,20),(-22,17),(12,17),(26,21),(47,21),(50,19)],z,28,hole=15)
for a,b in [(-49,-42),(41,49)]:
    drum('Retainer',S,a,b,16,z,24,hole=14)
    drum('Lens',G,a+2,b-2,14.4,z,24)
points.update(EyeRear=(-47,0,z),EyeFront=(47,0,z))
ribs('Focus',R,-45,-30,20,20,z,depth=1.2,width=3)
box('Housing',P,-5,0,z,33,38,37,6)
for axis,s in [('Z',1),('Y',-1)]:
    turn('Dial',S,[(s*17,9),(s*20,9),(s*21,11),(s*26,11),(s*27,10)],z,20,axis,x=-5)
    drum('Dial',A,s*26,s*28,7,z,16,axis=axis,x=-5)
ribs('Dial',A,22,26,11,12,z,'Z',x=-5)
for x in (-17,17):
    screw(x,-13.5,13)
build(__file__)
