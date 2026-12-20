import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from gearkit_helmet import build

build(__file__, '262724', 6, (6000, 8000), 'Grimwald Anvil')

from gearkit_hparts2 import slots
slots(__file__)
