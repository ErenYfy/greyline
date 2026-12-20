import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from gearkit_helmet import build

build(__file__, '464E38', 3, (3000, 6000), 'Woodland infantry helmet')

from gearkit_hparts2 import slots
slots(__file__)
