import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from gearkit_helmet import build

build(__file__, '181818', 1, (3000, 4500), 'Strake Ventline')
