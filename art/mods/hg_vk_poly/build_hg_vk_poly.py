"""Rebuild this item from the shared Varnhold assembly in Blender 5.3."""
from pathlib import Path
import runpy

folder = Path(__file__).resolve().parent
builder = folder.parents[1] / "weapons" / "vk74_stray" / "build_vk74_stray.py"
runpy.run_path(str(builder), init_globals={"item": folder.name})
