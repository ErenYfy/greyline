"""Run in Blender 5.3 with -b -P build_carrier_grimwald_assaulter_rg.py."""
from pathlib import Path
from shutil import copyfile
import json

out = Path(__file__).resolve().parent
base = out.with_name("carrier_grimwald_assaulter")
source = (base / f"build_{base.name}.py").read_text(encoding="utf-8-sig")

# Reuse chart packing, seeded shading and studio setup, omitting manifest and FBX export.
bake, _ = source.split("for path,data in [('rig',rig)")
_, studio = source.split("def mannequin():")
assert "bpy.ops.export" not in bake + studio
assert "rgb=palette[idx]" in bake
# Keep the camouflage RNG draws so every stitch and fibre stays registered.
bake = bake.replace("91,81,58,128", "85,89,63,128")
bake = bake.replace("rgb=palette[idx]", "rgb=greens[k]")
# Cordura, webbing, loop, cord, snaps, shoulder trim.
greens = [list(bytes.fromhex(c)) for c in
          ("55593f", "454b35", "606448", "373d2e", "282c23", "414732")]
ctx = {"__file__": str(out / Path(__file__).name), "greens": greens}
exec(bake, ctx)

for key in ("Normal", "Roughness", "Metalness"):
    original = base / "textures_pbr" / f"{base.name}_{key}.png"
    new = out / ctx["paths"][key]
    if new.read_bytes() != original.read_bytes():
        # Preserve the approved maps even across Blender PNG encoder changes.
        copyfile(original, new)
        ctx["images"][key].reload()

for src, dst in [(base / f"{base.name}.fbx", out / f"{out.name}.fbx"),
                 (base / "rig.json", out / "rig.json")]:
    copyfile(src, dst)
    assert src.read_bytes() == dst.read_bytes()
manifest = {name: ctx["paths"] for name in json.loads((base / "pbr.json").read_text())}
(out / "pbr.json").write_text(json.dumps(manifest, indent=2))
exec("def mannequin():" + studio, ctx)
