import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from gearkit_helmet import build

build(__file__, '626462', 1, (3500, 5000), 'Strake Halo with visor')
