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
new = rgb("A18B65 836B49 998661 967A54 8B704D 705737 474139 211F1D".split())
color = pixels(base / maps["BaseColor"].replace(root.name, base.name))[:,:,:3]
index = np.full(color.shape[:2], -1)
for i, swatch in enumerate(old):
    mask = ((color-color[:,:,:1]) == (swatch-swatch[0])).all(2)
    index[mask] = i
assert ((index >= 0) | (color == 0).all(2)).all()
out = color - old[index] + new[index]
out[(color == 0).all(2)] = 0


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

# Sample an original layered print in shell space across all UV islands.
def print_colour(p):
    rng = np.random.default_rng(746)
    def field(width):
        k = rng.normal(size=(3,24))
        k[2] *= 1.65
        return np.sin(p @ (k * (2.6/width)) + rng.uniform(0, 6.28, 24)).sum(1)/np.sqrt(12)
    def blend(a, b, t):
        t = np.clip(t[:,None], 0, 1)
        return a + (b-a)*t*t*(3-2*t)
    tan, sand, moss, olive, brown, bark, buff = rgb(
        "A18B65 B9A579 77794A 59603A 79583D 49382A D3C59D".split()).astype(float)
    ground = blend(tan, sand, .5 + field(133)*.45)
    green = blend(moss, olive, .5 + field(78)*.6)
    for ink, width, level, softness in [
            (green, 67, .32, .38), (brown, 52, .94, .30),
            (moss, 33, 1.35, .25), (bark, 22, 1.65, .25),
            (buff, 18, 1.58, .28)]:
        f = field(width) + .36*field(width*.38) + .15*field(width*.16)
        ground = blend(ground, ink, .5 + (f-level)/softness)
    return ground

def shell_atlas(mesh):
    size = len(out)
    xyz = np.array([v.co[:] for v in mesh.vertices])*1000
    uv = np.array([l.uv[:] for l in mesh.uv_layers.active.data])*size-.5
    coords = np.zeros_like(out, dtype=float)
    hit = np.zeros(index.shape, bool)
    for face in mesh.polygons:
        tri = uv[list(face.loop_indices)]
        x,y = np.ceil(tri.min(0)).astype(int)
        X,Y = np.floor(tri.max(0)).astype(int)
        j,i = np.mgrid[y:Y+1,x:X+1]
        w = np.stack([i,j,np.ones_like(i)],-1) @ np.linalg.inv(np.c_[tri,np.ones(3)])
        ok = (w >= -1e-7).all(2)
        coords[j[ok],i[ok]] = w[ok] @ xyz[list(face.vertices)]
        hit[j[ok],i[ok]] = True
    # Match the base bake's padding order without touching other materials.
    ink = np.zeros_like(coords)
    ink[hit] = print_colour(coords[hit])
    for _ in range(5):
        for axis in (0,1):
            for step in (-1,1):
                add = np.roll(hit,step,axis) & ~hit
                ink[add] = np.roll(ink,step,axis)[add]
                hit |= add
    mask = index == 0
    assert hit[mask].all()
    out[mask] = np.rint(ink[mask]) + color[mask] - old[0]

shell_atlas(shell.data)
g.png(root / maps["BaseColor"], out.clip(0,255).astype("uint8"))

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


