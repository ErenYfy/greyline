import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from gearkit_helmet2 import build

build(__file__, '626462', 1, (3500,5000), 'Strake Halo', 'a rounded grey shell and continuous dark full-face visor with a rubber seal')

from gearkit_hparts2 import slots
slots(__file__)
