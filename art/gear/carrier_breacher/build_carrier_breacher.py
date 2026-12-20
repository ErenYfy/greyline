import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import gearkit_carrier
gearkit_carrier.rebuild(__file__, gearkit_carrier.breacher)
