"""lune run tools/town_sky/colours | python3 tools/town_sky/make.py <folder with bk.jpg and up.jpg of the day> <out>
Colours the town's day sky for every hour. All four sides are one picture."""
import os
import sys

import numpy as np
from PIL import Image

SHARE = {"bk": ("bk", "ft", "lf", "rt"), "up": ("up",), "dn": ("dn",)}
source, out = sys.argv[1:3]
os.makedirs(out, exist_ok=True)
load = lambda name: np.asarray(Image.open(f"{source}/{name}.jpg").convert("RGB")).astype(float)
base = load("bk")[-5].mean(0)  # the colour of the mist by day
for line in sys.stdin:
    name, *fog = line.split()
    fog = np.array([float(x) for x in fog])
    dark = 1 - fog[1] / 165
    for face, sides in SHARE.items():
        clouds = np.ones((64, 64, 3)) if face == "dn" else load(face) / base
        shade = clouds.mean(-1, keepdims=True) ** (1 + 2 * dark)  # clouds stand out more at night
        made = fog * shade + np.random.default_rng(1).normal(0, 0.6, shade.shape) * dark  # no stripes in the dark
        picture = Image.fromarray(np.clip(np.round(made), 0, 255).astype("uint8"))
        if face != "dn":
            picture = picture.resize((512, 512), Image.LANCZOS)
        for side in sides:
            picture.save(f"{out}/{name}_{side}.jpg", quality=92)
