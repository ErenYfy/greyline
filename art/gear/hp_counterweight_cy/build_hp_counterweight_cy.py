"""Build hp_counterweight_cy with Blender in background mode."""
import sys
from pathlib import Path

sys.dont_write_bytecode = True
root = Path(__file__).resolve().parent
sys.path.insert(0, str(root.parent))
from gearkit_hparts import build

build(root)
