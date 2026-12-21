"""Run in Blender 5.3 with -b --factory-startup -P."""
import ast, json, shutil, sys
from pathlib import Path
import bpy, numpy as np
from mathutils import Vector

sys.dont_write_bytecode = True
root = Path(__file__).resolve().parent
sys.path.insert(0, str(root.parent))
import gearkit as g
base = root.with_name("helmet_wrenfold_caiman")
source = (base / "build_helmet_wrenfold_caiman.py").read_text()
manifest = (base / "pbr.json").read_text().replace(base.name, root.name)
maps = next(iter(json.loads(manifest).values()))
(root / "textures_pbr").mkdir(exist_ok=True)
(root / "pbr.json").write_text(manifest)
fbx = root / (root.name + ".fbx")
for dst in [fbx, root / "rig.json", *(root / maps[k] for k in maps if k != "BaseColor")]:
    src = base / dst.relative_to(root).as_posix().replace(root.name, base.name)
    shutil.copyfile(src, dst)
    assert src.read_bytes() == dst.read_bytes()

bpy.ops.wm.read_factory_settings(use_empty=True)
def pixels(path):

    im = bpy.data.images.load(str(path))
    im.colorspace_settings.name = "Non-Color"
    buf = np.empty(len(im.pixels), dtype="f")
    im.pixels.foreach_get(buf)
    return np.rint(buf.reshape(im.size[1], im.size[0], 4)*255).astype(int)

# The approved shader adds a scalar grain/stitch offset to each RGB
# triplet. Recover it from the atlas so even padded pixels stay aligned.
def rgb(hexes):
    return np.array([list(bytes.fromhex(c)) for c in hexes])

old = rgb(ast.literal_eval(source.split("palette = ")[1].splitlines()[0]))
# Shell, binding, loop, rail, webbing, clip, metal, recess.
new = rgb("27292B 1D1F21 313335 212325 242628 181A1C 303236 101113".split())
color = pixels(base / maps["BaseColor"].replace(root.name, base.name))[:,:,:3]
index = np.full(color.shape[:2], -1)
for i, swatch in enumerate(old):
    mask = ((color-color[:,:,:1]) == (swatch-swatch[0])).all(2)
    index[mask] = i
assert ((index >= 0) | (color == 0).all(2)).all()
out = color - old[index] + new[index]
out[(color == 0).all(2)] = 0
g.png(root / maps["BaseColor"], out.clip(0,255).astype("uint8"))

bpy.ops.import_scene.fbx(filepath=str(fbx), use_image_search=False)
obs = list(bpy.context.selected_objects)
assert {o.name for o in obs} == set(json.loads(manifest))
for o in obs:
    o.data.transform(o.matrix_world)
    o.matrix_world.identity()
    o.data.update()
shell = bpy.data.objects["Head_Shell"]
scale = .406 / np.ptp([v.co.x for v in shell.data.vertices])
for o in obs:
    for v in o.data.vertices:
        v.co *= scale
    o.data.update()
assert abs(max(v.co.z for v in shell.data.vertices) - .629) < .00001

# Use the same PBR material wiring and the original studio verbatim.
import inspect, textwrap
material = inspect.getsource(g.bake).split("    mat=bpy.data.materials.new")[1]
exec(textwrap.dedent("    mat=bpy.data.materials.new" + material))
exec("def mannequin():" + source.split("def mannequin():")[1])

# Assemble the comparison outside the repository when gear-refs is present.
refs = root.parents[3] / "gear-refs"
if refs.is_dir():
    views = [(base, "34")] + [(root, v) for v in ("34", "front", "left", "back")]
    tiles = [pixels(folder / "previews" / f"preview_{v}.png")[:, :, :3].astype("uint8")
             for folder, v in views]
    g.png(refs / f"compare_{root.name}.png", np.concatenate(tiles, axis=1))

