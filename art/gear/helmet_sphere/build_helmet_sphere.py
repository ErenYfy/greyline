import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from gearkit_helmet import build

build(__file__, '484C35', 4, (3000, 6000), 'Sphere steel helmet')

from gearkit_hparts2 import slots
slots(__file__)
