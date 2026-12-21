"""Run in Blender 5.3 with -b --factory-startup -P build_pack_hollowmere_needle_bk.py."""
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
palette = dict(web="303338", knit="26282c", trim="303237", cord="383b40",
               edge="1f2125", tape="24262a", coil="191b1e", pile="202226",
               plastic="32353a", metal="404348", oxide="2d3034")

# Keep the shell on the original lettering branch and preserve the seeded
# weave, stitching and normal gradients for every material.
def replace_once(old, new):
    global bake
    if bake.count(old) != 1:
        raise ValueError(f"Base bake changed near {old}")
    bake = bake.replace(old, new)

replace_once("col=dye(X+offset,Y,Z)", "col=np.broadcast_to(rgb('26282c'), (*S.shape,3)).copy()")
replace_once("rgb('cdbd9b')", "rgb('83868a')")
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
