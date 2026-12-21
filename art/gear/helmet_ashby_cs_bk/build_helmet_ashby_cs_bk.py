"""Run in Blender 5.3 with -b --python build_helmet_ashby_cs_bk.py."""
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
black = ["26282C", "232529", "383A3E", "303236", "2C2E32", "35373B", "141518"]
context["g"].bake(root, context["obs"], context["uv"], black, context["finish"])
for channel in ("Normal", "Roughness", "Metalness"):
    def texture(folder):
        return folder / "textures_pbr" / f"{folder.name}_{channel}.png"
    assert texture(root).read_bytes() == texture(base).read_bytes(), channel

exec(compile(studio, str(builder), "exec"), context)
