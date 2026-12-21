"""Run in Blender 5.3 with -b --python build_helmet_ashby_cs_od.py."""
from pathlib import Path
from shutil import copyfile

root = Path(__file__).resolve().parent
base = root.parent / "helmet_ashby_cs"
for src, dst in [(base.name + ".fbx", root.name + ".fbx"), ("rig.json", "rig.json")]:
    copyfile(base / src, root / dst)
    assert (base / src).read_bytes() == (root / dst).read_bytes()

# The approved builder runs at module scope. Reuse its in-memory scene
# and studio, skipping the export and the fit checks that depend on it.
builder = base / "build_helmet_ashby_cs.py"
source = builder.read_text(encoding="utf-8-sig")
scene, rest = source.split("g.bake(root,obs,uv,palette,finish)")
studio = rest[rest.index("def mannequin()"):]
context = {"__file__": __file__}
exec(compile(scene, str(builder), "exec"), context)

# Shell, binding, buckle, webbing, clip, metal, recessed sockets.
olive = ["4E5A3C", "404A32", "39432C", "414B34", "303824", "292B26", "151713"]
context["g"].bake(root, context["obs"], context["uv"], olive, context["finish"])
for channel in ("Normal", "Roughness", "Metalness"):
    def texture(folder):
        return folder / "textures_pbr" / f"{folder.name}_{channel}.png"
    assert texture(root).read_bytes() == texture(base).read_bytes(), channel

exec(compile(studio, str(builder), "exec"), context)

