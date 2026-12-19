import sys
from pathlib import Path

from PIL import ImageDraw, ImageOps

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from _uniform import save, solid

TOP = (66, 70, 74)
BOTTOM = (166, 133, 90)


def jacket(panel, part, side, rng):
    if part != "T" and side != "U":
        y = 0 if side == "D" else 106
        glove = panel.crop((0, y, 64, panel.height))
        panel.paste(ImageOps.colorize(glove.convert("L"), "#030405", "#90949a"), (0, y))
    elif part == "T" and side == "F":
        d = ImageDraw.Draw(panel, "RGBA")
        for x, step in ((45, -1), (82, 1)):
            end = x + 7*step
            for offset, width, color in ((0, 9, (12, 14, 17, 128)),
                                         (3, 1, (174, 178, 181, 130)),
                                         (0, 3, (19, 21, 24))):
                d.line((x+offset, 32, end+offset, 72), color, width)
            for i in range(0, 40, 3):
                u = x + round(step*7*i/40)
                d.line((u-1, 32+i, u+1, 33+i), (119, 124, 128, 165))
            d.rounded_rectangle((x-3, 30, x+3, 37), 2, "#24272a", "#929698")
            d.line((x, 35, x+3*step, 46), "#121416", 4)
            d.line((x, 35, x+3*step, 44), "#858689")


if __name__ == "__main__":
    shirt = solid("op_softshell", TOP, "grey", detail=jacket)
    save(__file__, shirt, solid("op_softshell", BOTTOM, "tan", pants=True))
