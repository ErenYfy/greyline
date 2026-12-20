import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from gearkit_helmet2 import build

build(__file__, '626462', 3, (4000,6000), 'Lumivane Tidewater', 'thin grey polymer with open vent slots, accessory rails and woven retention straps')

from gearkit_hparts2 import slots
slots(__file__)
