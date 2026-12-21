"""Run in Blender 5.3 with -b --factory-startup -P build_pack_hollowmere_needle_rg.py."""
from pathlib import Path
from shutil import copyfile

out = Path(__file__).resolve().parent
base = out.with_name("pack_hollowmere_needle")
script = base / f"build_{base.name}.py"
source = script.read_text(encoding="utf8")

# Reuse the approved in-memory preview scene and texture bake. Exclude the
# export/validation block entirely and resolve all generated paths here.
setup, rest = source.split("def dye(")
mask = rest[rest.index("# Coverage mask"):rest.index("colors=dict(")]
bake = rest[rest.index("for idx,(x0,y0,W,H,rot)"):rest.index("def validate()")]
studio = rest[rest.index("def render()"):rest.index("\nvalidate()")]
palette = dict(web="434832", knit="55593f", trim="484d36", cord="494e38",
               edge="353927", tape="414630", coil="262a20", pile="4a503a",
               plastic="292e22", metal="383e2f", oxide="20231b")

# Keep the shell on the original lettering branch and preserve the seeded
# weave, stitching and normal gradients for every material.
def replace_once(old, new):
    global bake
    if bake.count(old) != 1:
        raise ValueError(f"Base bake changed near {old}")
    bake = bake.replace(old, new)

replace_once("col=dye(X+offset,Y,Z)", "col=np.broadcast_to(rgb('55593f'), (*S.shape,3)).copy()")
replace_once("rgb('cdbd9b')", "rgb('929678')")
namespace = {"__file__": __file__, "colors": palette}
exec(setup + mask + bake + studio, namespace)
for suffix in ("Normal", "Roughness", "Metalness"):
    original = base / "textures_pbr" / f"{base.name}_{suffix}.png"
    baked = out / "textures_pbr" / f"{out.name}_{suffix}.png"
    if baked.read_bytes() != original.read_bytes():
        raise ValueError(f"Unexpected change in {suffix}")
for src, dst in [(base / f"{base.name}.fbx", out / f"{out.name}.fbx"),
                 (base / "rig.json", out / "rig.json")]:
    copyfile(src, dst)
    assert src.read_bytes() == dst.read_bytes()
namespace["render"]()

