import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from gearkit_helmet import build

build(__file__, '545A3E', 5, (6000, 8000), 'Eldmark Ridge-6 with mandible guard')

from gearkit_hparts2 import slots
slots(__file__)
