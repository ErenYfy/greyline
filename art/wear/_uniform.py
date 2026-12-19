"""Batch 3 solid fabrics and assembly on the original classic atlas."""
from pathlib import Path

import numpy as np
from PIL import Image

from _template import LAYOUT, face

ROOT = Path(__file__).resolve().parent


def existing(name, kind):
    with Image.open(ROOT / name / f"{name}_{kind}.png") as atlas:
        return atlas.copy()


def solid(name, color, trim, *, pants=False, detail=None, sleeves=None):
    rng = np.random.default_rng(list(name.encode()) + [int(pants)])
    atlas = sleeves if sleeves is not None else Image.new("RGBA", (585, 559))
    for part, faces in LAYOUT.items():
        if sleeves is not None and part != "T":
            continue
        for side, xy in faces.items():
            width = 128 if part == "T" and side in "UFBD" else 64
            height = 64 if side in "UD" else 128
            base = Image.new("RGB", (width, height), color)
            panel = face(trim, part, side, pants, base, rng)
            if detail:
                detail(panel, part, side, rng)
            atlas.paste(panel, xy)
    return atlas


def save(script, shirt, pants):
    folder = Path(script).resolve().parent
    preview = Image.new("RGB", (1170, 855), (33, 36, 37))
    for kind, atlas in (("shirt", shirt), ("pants", pants)):
        atlas.save(folder / f"{folder.name}_{kind}.png")
        preview.paste(atlas, (0 if kind == "shirt" else 585, 296), atlas)
        for side, center, order in (("F", 340, "RTL"), ("B", 830, "LTR")):
            parts = order if kind == "shirt" else order.replace("T", "")
            x, y = (center-128, 20) if kind == "shirt" else (center-64, 148)
            for part in parts:
                u, v = LAYOUT[part][side]
                width = 128 if part == "T" else 64
                preview.paste(atlas.crop((u, v, u+width, v+128)), (x, y))
                x += width
    preview.save(folder / f"{folder.name}_preview.png")
