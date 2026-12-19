from pathlib import Path
import runpy
globals().update({k:v for k,v in runpy.run_path(str(Path(__file__).resolve().parents[1]/"common.py")).items() if not k.startswith("_")})

clamp(43)
z=22
turn('Body',A,[(-55,9),(-53,12),(-42,12),(-40,11),(-34,11),(-31,14),(19,14),(30,18),(48,18),(50,17)],z,32,hole=10-2)
drum('Switch',R,-54,-49,9,z)
ribs('Switch',P,-52,-43,12,16,z)
ribs('Fins',S,31,44,18,16,z,width=3)
turn('Bezel',S,[(46,17),(48,19),(53,19),(55,17)],z,32,hole=15)
drum('Lens',G,49,51,15.4,z,32)
box('Saddle',A,0,0,10,39,19,7,1.5)
points['Light']=(51,0,z)
build(__file__)
