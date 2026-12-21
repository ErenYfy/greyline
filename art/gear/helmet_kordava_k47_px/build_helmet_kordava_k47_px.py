"""Kordava K-47 Helmet (pixel green camo). Run with Blender 5.3 -b -P."""
from pathlib import Path
import shutil
import sys
import numpy as np

sys.dont_write_bytecode = True
root = Path(__file__).resolve().parent
base = root.with_name("helmet_kordava_k47")
source = (base / f"build_{base.name}.py").read_text(encoding="utf-8")
setup, marker, tail = source.partition("g.bake(root,obs,uv,palette,finish)")
assert marker and tail.startswith("\ntris=g.export") and "def mannequin():" in tail
# The base setup resolves __file__ to this script. Stop before bake and export.
exec(setup)
assert root != base

def pixel_finish(x, y, z, d, idx, pal):
    maps = finish(x, y, z, d, idx, pal)
    mask = idx == shell
    # Solid projection keeps the small stepped clusters continuous across UV seams.
    cells = np.floor(np.stack((x, y, z - 392), axis=1)[mask] / 6).astype(int)
    rng = np.random.default_rng(47014)
    def layer(span):
        grid = rng.standard_normal((96, 96, 96))
        offset = rng.integers(0, span, 3)
        return grid[tuple(((cells + offset) // span % 96).T)]
    field = .76*layer(8) + .58*layer(4) + .47*layer(2) + .40*layer(1)
    colours = ["1C211B", "32462C", "64783F", "A69C68"]
    rgb = np.array([list(bytes.fromhex(c)) for c in colours], dtype=float)
    tone = np.digitize(field, [-1.77, -.31, 1.15])
    maps[mask, :3] += rgb[tone] - list(bytes.fromhex(pal[shell]))
    return maps

g.bake(root, obs, uv, palette, pixel_finish)
for channel in ("Normal", "Roughness", "Metalness"):
    def texture(folder):
        return folder / "textures_pbr" / f"{folder.name}_{channel}.png"
    assert texture(root).read_bytes() == texture(base).read_bytes(), channel

for filename in (base.name + ".fbx", "rig.json"):
    src = base / filename
    dst = root / filename.replace(base.name, root.name)
    shutil.copyfile(src, dst)
    assert src.read_bytes() == dst.read_bytes()

exec(tail[tail.index("def mannequin():"):])
