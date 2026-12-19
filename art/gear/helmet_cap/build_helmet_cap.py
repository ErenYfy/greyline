import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from gearkit_helmet import build

build(__file__, '60644A', 2, (1500, 2500), 'Riot bump helmet')
