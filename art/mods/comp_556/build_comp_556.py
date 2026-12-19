from pathlib import Path
import runpy
globals().update({k:v for k,v in runpy.run_path(str(Path(__file__).resolve().parents[1]/"common.py")).items() if not k.startswith("_")})

turn('Collar',S,[(0,10),(1,11),(10,11),(12,10),(15,10)],hole=4)
ribs('Collar',A,2,9,11,12,width=3)
drum('Core',A,14,59,7,hole=4)
for t in (14,26,38,50):
    turn('Baffles',S,[(t,11),(t+1,13),(t+5,13),(t+7,11)],hole=6.7)
for z in (-9,9):
    box('Bridge',A,35,0,z,40,11,5,1.2)
turn('Crown',A,[(56,11),(59,10),(60,9)],hole=4)
points['Muzzle']=(60,0,0)
build(__file__)
