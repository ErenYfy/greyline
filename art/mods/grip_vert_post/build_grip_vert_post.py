from pathlib import Path
import runpy
globals().update({k:v for k,v in runpy.run_path(str(Path(__file__).resolve().parents[1]/"common.py")).items() if not k.startswith("_")})

clamp(35,True)
turn('Body',P,[(-100,13),(-98,15),(-94,15),(-89,13),(-42,14),(-28,12),(-22,13),(-15,17),(-9,17),(-6,13)],axis='Z')
for t in range(-85,-43,6):
    r=13+(.02*(t+89))
    turn('Tread',R,[(t,r-.4),(t+1,r+.65),(t+3,r+.65),(t+4,r-.4)],n=20,axis='Z')
ribs('Heel',S,-98,-94,15,16,axis='Z')
points['LeftGrip']=(0,0,-55)
build(__file__)
