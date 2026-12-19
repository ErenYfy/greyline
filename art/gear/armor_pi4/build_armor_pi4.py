import sys
from pathlib import Path
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
import gearkit_armor as armor

armor.build(__file__,'Varrow PI-4 plate insert vest',4,(7000,9000))
