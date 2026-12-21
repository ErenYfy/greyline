"""Run with Blender 5.3 in background mode. Never export the preview meshes."""
from pathlib import Path
import shutil
import sys

sys.dont_write_bytecode = True
root = Path(__file__).resolve().parent
base = root.with_name("helmet_kordava_k47")
script = base / f"build_{base.name}.py"
source = script.read_text(encoding="utf-8")

# Reuse the approved bake and studio, omitting the export and fit report.
setup, definition, body = source.partition("palette=")
bake, export, _ = body.partition("tris=g.export(root,obs)")
assert definition and export and "def mannequin():" in source
exec(setup)
# Shell, binding, shroud, webbing, clips, screws, recessed surfaces.
palette = ["26282C", "202226", "2D3035", "35383D", "292B30", "393C41", "141619"]
exec(bake.split("\n", 1)[1])

for channel in ("Normal", "Roughness", "Metalness"):
    suffix = f"_{channel}.png"
    original = base / "textures_pbr" / (base.name + suffix)
    current = root / "textures_pbr" / (root.name + suffix)
    assert current.read_bytes() == original.read_bytes(), channel

for filename in (base.name + ".fbx", "rig.json"):
    src = base / filename
    dst = root / filename.replace(base.name, root.name)
    shutil.copyfile(src, dst)
    assert src.read_bytes() == dst.read_bytes()

exec(source[source.index("def mannequin():"):])
