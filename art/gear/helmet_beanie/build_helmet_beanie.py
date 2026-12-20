import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from gearkit_helmet2 import build

build(__file__, '34363A', 1, (1000,2500), 'Knit watch cap', 'charcoal rib knit with a turned cuff and gathered crown')
