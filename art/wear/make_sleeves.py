"""Build first-person arm materials without re-rendering the clothing atlases."""
import json
from importlib import import_module

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from _template import LAYOUT, cloth, finish
from _uniform import ROOT, existing
from make_batch4 import SETS, sleeves

OUTFITS = (
    "op_olive", "op_tan", "op_grey",
    "op_combat", "op_softshell", "op_rolled",
    "drifter_hoodie", "drifter_tracksuit", "drifter_workwear",
)
SIZE = 512


def fabric(name):
    source = "op_olive" if name == "op_combat" else name
    top = import_module(f"{source}.make_{source}").TOP
    colors = [top] if isinstance(top, tuple) else top
    rng = np.random.default_rng(list(source.encode()))
    # Classic arm faces are 64 px per stud. Keep fibres at output resolution.
    base = cloth(rng, SIZE, SIZE, colors, source == "op_grey", tile_scale=4)
    return finish(base, rng, source.startswith("drifter_"), False, tile=True)


def glove(name):
    shirt = np.asarray(existing(name, "shirt").convert("RGB"))
    bands = []
    for arm in "RL":
        for side in "FLBR":
            x, y = LAYOUT[arm][side]
            bands.append(shirt[y+106:y+128, x:x+64])
    return np.rint(np.median(np.vstack(bands), axis=(0, 1))).astype(int).tolist()


def main():
    span = SIZE * 2
    gap, header = 32, 70
    sheet = Image.new("RGB", (3*(span+gap)+gap, 3*(span+header)+gap), "#191c20")
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.load_default(size=34)
    manifest = ROOT / "sleeves.json"
    metadata = json.loads(manifest.read_text(encoding="utf-8")) if manifest.exists() else {}
    for i, name in enumerate(OUTFITS):
        if name in SETS:
            metadata[name] = sleeves(name)
            tile = existing(name, "sleeve")
        else:
            tile = fabric(name)
            tile.save(ROOT / name / f"{name}_sleeve.png")
            mean = np.asarray(tile).mean(axis=(0, 1))
            metadata.setdefault(name, {}).update(glove=glove(name), cuff=np.rint(.65*mean).astype(int).tolist())

        x = gap + (i % 3)*(span+gap)
        y = (i // 3)*(span+header)
        draw.text((x, y+16), name, fill="#ecede8", font=font)
        for dx in (0, SIZE):
            for dy in (0, SIZE):
                sheet.paste(tile, (x+dx, y+header+dy))

    (ROOT / "sleeves.json").write_text(json.dumps(metadata, indent=2) + "\n", encoding="utf-8")
    sheet.save(ROOT / "sleeves-sheet.jpg", quality=95, subsampling=0)


if __name__ == "__main__":
    main()
