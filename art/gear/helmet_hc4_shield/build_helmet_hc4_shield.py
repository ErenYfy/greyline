import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from gearkit_helmet2 import build

build(__file__, '262724', 3, (6000,8000), 'Varrow HC-4', 'a heavy olive-black mid-cut shell and hinged armoured shield with smoked glazing')

from gearkit_hparts2 import slots
slots(__file__)
