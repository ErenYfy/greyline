"""Build the batch 4 previews, contact sheet and first-person fabrics."""
import json

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from _camo4 import SETS, make, textile
from _template import LAYOUT, field
from _uniform import ROOT, existing


def sleeves(name):
    key = SETS[name][1]
    rng = np.random.default_rng(list(key.encode()))
    rgb = np.asarray(textile(key, rng, 512, 512, tile=True), float)
    noise = lambda size: field(rng, 512, 512, size, tile=True)
    y, x = np.mgrid[:512, :512]
    u, v = x + .17*noise(10), y + .17*noise(10)
    over = np.sin(np.pi*(u-v)/4)
    light = 5*noise(68) + 3*noise(17) + 1.6*noise(5)
    light += 5*((1+over)*np.cos(np.pi*u/2) + (1-over)*np.cos(np.pi*v/2))
    if name.startswith("drifter"):
        dust = np.clip(noise(34)+.45*noise(10)-.55,0,1)
        rgb += (np.array([142,115,84])-rgb)*.36*dust[...,None]
    rgb += light[...,None]*(.42+rgb/218)
    tile = Image.fromarray(np.clip(rgb,0,255).astype("uint8"))
    tile.save(ROOT / name / f"{name}_sleeve.png")
    shirt = np.asarray(existing(name, "shirt").convert("RGB"))
    bands = []
    for arm in "RL":
        for side in "FLBR":
            x, y = LAYOUT[arm][side]
            bands.append(shirt[y+106:y+128, x:x+64])
    mean = np.vstack(bands).mean(axis=(0, 1))
    cuff = np.asarray(tile).mean(axis=(0, 1))*.65
    return dict(glove=mean.round().astype(int).tolist(),
                cuff=cuff.round().astype(int).tolist(), gloveId=None)


def main():
    manifest = ROOT / "sleeves.json"
    data = json.loads(manifest.read_text(encoding="utf-8"))
    sheet = Image.new("RGB", (2400, 1830), "#16191b")
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.load_default(size=23)
    for i, name in enumerate(SETS):
        make(ROOT / name / f"make_{name}.py")
        data[name] = sleeves(name)
        x, y = 8+600*(i%4)+(300 if i >= 8 else 0), 610*(i//4)
        draw.text((x+10, y+12), name, "#e4decb", font)
        with Image.open(ROOT / name / f"{name}_preview.png") as preview:
            for j, center in enumerate((340, 830)):
                view = preview.crop((center-146, 6, center+146, 290))
                sheet.paste(view, (x+292*j, y+46))
            maps = preview.crop((0, 296, 1170, 855))
            sheet.paste(maps.resize((584, 279), Image.Resampling.LANCZOS), (x, y+330))
    sheet.save(ROOT / "outfits-batch4.jpg", quality=96, subsampling=0)
    manifest.write_text(json.dumps(data, indent=2)+"\n", encoding="utf-8")


if __name__ == "__main__":
    main()
