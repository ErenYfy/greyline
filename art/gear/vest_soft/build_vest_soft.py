import sys
from pathlib import Path
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
import gearkit_armor as armor

armor.build(__file__,'Soft patrol vest',2,(5000,7000))
