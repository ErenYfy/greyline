from pathlib import Path
import runpy
globals().update({k:v for k,v in runpy.run_path(str(Path(__file__).resolve().parents[1]/"common.py")).items() if not k.startswith("_")})

length, radius, bore = 190, 22.5, 5
r = radius
turn('Coupler',S,[(0,r-5),(2,r-3),(9,r-3),(11,r-1),(22,r-1),(24,r-3)],n=24,hole=bore)
ribs('Coupler',A,12,21,r-1,20,depth=.95,width=3)
turn('Body',A,[(22,r-2),(25,r),(28,r),(29,r-1),(length-13,r-1),(length-11,r),(length-9,r-2)],n=32,hole=bore)
turn('Cap',S,[(length-10,r-1.5),(length-8,r-.3),(length-4,r-.3),
    (length-2,r-2.3),(length-2,bore+3),(length,bore+1.5)],n=32,hole=bore)
for i in range(8):
    a=tau*i/8
    drum('Cap',R,length-2.2,length-1.92,1.35,(r-5)*sin(a),8,y=(r-5)*cos(a))
for t in (33,128):
    ribs('Splines',S,t,t+40,r-.9,20,depth=.9,width=4)
points['Muzzle']=(length,0,0)
build(__file__)
