import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from _uniform import existing, save, solid
from _template import finish

TOP = (36, 54, 80)
SKIN = (204, 160, 128)  # Default preset in src/server/Operator.luau
CUFF = (21, 33, 54)
STITCH = (92, 109, 128)


def work_shirt(panel, part, side, rng):
    if side == "D":
        return
    fabric = Image.new("RGB", panel.size, TOP)
    d = ImageDraw.Draw(fabric)
    w, h = panel.size
    if part == "T":
        if side == "U":
            d.ellipse((24, 1, 103, 63), CUFF)
            d.ellipse((30, 6, 97, 60), (16, 20, 28), STITCH)
        else:
            d.line((0, 115, w, 115), CUFF, 3)
            d.line((0, 116, w, 116), STITCH)
            if side == "B":
                d.line((0, 19, 64, 27, 127, 19), CUFF, 4)
                d.line((0, 20, 64, 28, 127, 20), STITCH)
            if side == "F":
                d.rectangle((57, 0, 70, 114), (32, 48, 73), CUFF, 2)
                for x in (59, 68):
                    for y in range(24, 114, 4):
                        d.line((x, y, x, y+1), STITCH)
                d.polygon([(34, 0), (93, 0), (64, 26)], (16, 20, 28))
                for x, a in ((33, 51), (94, 76)):
                    collar = [(x, 0), (a, 0), (64, 23), (x, 15)]
                    d.polygon(collar, CUFF)
                    d.line(collar[1:], STITCH)
                d.rectangle((81, 34, 114, 68), (34, 51, 76), CUFF, 2)
                d.line((82, 39, 113, 39), STITCH)
                for y in range(29, 114, 19):
                    d.ellipse((61, y, 66, y+5), (15, 21, 31), STITCH)
                    d.point((63, y+2), STITCH)
    else:
        d.line((3, 0, 3, h), CUFF, 2)
        d.line((4, 0, 4, h), STITCH)
        if h == 128:
            for y in (54, 61):
                d.rounded_rectangle((-4, y, 68, y+10), 4, CUFF, (11, 19, 31), 2)
                d.line((0, y+2, 63, y+2), STITCH)
            for x in range(0, 64, 4):
                d.line((x, 68, x+1, 68), STITCH)
    cloth = finish(fabric, rng, False, part != "T")
    if part != "T" and h == 128:
        # Keep the template glove, with soft contact shadows on bare skin.
        y, x = np.mgrid[:34, :64]
        light = -35*np.exp(-y/3) - 25*np.exp(-(33-y)/3)
        light += 4*np.sin(np.pi*x/63) + rng.normal(0, 1.4, y.shape)
        skin = Image.fromarray(np.uint8(SKIN + light[:, :, None]))
        panel.paste(cloth.crop((0, 0, 64, 72)), (0, 0))
        panel.paste(skin, (0, 72))
    else:
        panel.paste(cloth, (0, 0))


if __name__ == "__main__":
    shirt = solid("op_rolled", TOP, "grey", detail=work_shirt)
    save(__file__, shirt, existing("op_tan", "pants"))
