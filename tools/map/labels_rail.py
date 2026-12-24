"""Draws the printed things in the rail yard and the factory on one sheet:
wagon numbers, stencils, dials, warning signs. Every name on them is made up.

    python tools/map/labels_rail.py <out folder>

Writes prints.png with prints.json (where each picture sits, as in labels.py).
"""
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

from labels import CREAM, INK, Sheet, text

WHITE = (222, 222, 214)
YELLOW, RED, ORANGE = (222, 176, 40), (164, 40, 32), (222, 118, 34)
BLUE, GREEN, STEEL = (44, 78, 118), (50, 122, 76), (150, 154, 156)


def words(w, h, ground, lines, face="Inter-ExtraBold"):
    """lines: (text, x share, y share, size, colour[, anchor]). No ground: only the letters."""
    im = Image.new("RGB", (w, h), ground or lines[0][4])
    mask = Image.new("L", (w, h), 0)
    for t, x, y, size, ink, *anchor in lines:
        text(ImageDraw.Draw(im), (w * x, h * y), t, size, ink, face, *(anchor or ["mm"]))
        text(ImageDraw.Draw(mask), (w * x, h * y), t, size, 255, face, *(anchor or ["mm"]))
    if ground is None:  # a stencil: only the letters show
        im.putalpha(mask)
    return im


def dial(size, seed):
    im = Image.new("RGB", (size, size), (52, 54, 56))
    d = ImageDraw.Draw(im)
    c, r = size / 2, size * 0.46
    d.ellipse([c - r, c - r, c + r, c + r], fill=(228, 226, 214))
    rand = np.random.default_rng(seed)
    red = rand.uniform(0.62, 0.85)
    d.arc([c - r * 0.9, c - r * 0.9, c + r * 0.9, c + r * 0.9], 135 + 270 * red, 405, fill=RED, width=max(2, size // 16))
    for i in range(11):
        a = math.radians(135 + 27 * i)
        d.line([c + r * 0.72 * math.cos(a), c + r * 0.72 * math.sin(a), c + r * 0.9 * math.cos(a), c + r * 0.9 * math.sin(a)], fill=INK, width=max(1, size // 40))
    a = math.radians(135 + 270 * rand.uniform(0, 0.5))
    d.line([c, c, c + r * 0.74 * math.cos(a), c + r * 0.74 * math.sin(a)], fill=INK, width=max(2, size // 24))
    d.ellipse([c - size * 0.06, c - size * 0.06, c + size * 0.06, c + size * 0.06], fill=INK)
    return im


def triangle(mark):
    im = Image.new("RGB", (150, 150), YELLOW)
    d = ImageDraw.Draw(im)
    d.polygon([(75, 14), (142, 130), (8, 130)], outline=INK, width=9)
    if mark == "bolt":
        d.polygon([(82, 42), (56, 90), (74, 88), (64, 120), (94, 74), (76, 76)], fill=INK)
    elif mark == "drop":  # something eating a surface
        for x in (56, 88):
            d.polygon([(x, 58), (x + 8, 80), (x - 8, 80)], fill=INK)
            d.ellipse([x - 8, 72, x + 8, 88], fill=INK)
        d.rectangle([40, 98, 110, 108], fill=INK)
        d.rectangle([50, 92, 62, 104], fill=YELLOW)
        d.rectangle([84, 92, 98, 104], fill=YELLOW)
    else:
        text(d, (75, 92), "!", 74, INK)
    return im


def diamond(number, ground, ink):
    """A goods label for wagons and drums."""
    im = Image.new("RGB", (150, 150), ground)
    d = ImageDraw.Draw(im)
    d.polygon([(75, 8), (142, 75), (75, 142), (8, 75)], outline=ink, width=4)
    d.polygon([(75, 26), (96, 62), (54, 62)], fill=ink)
    d.ellipse([54, 42, 96, 80], fill=ink)
    text(d, (75, 112), number, 30, ink)
    return im


def cross(ground, ink):
    im = Image.new("RGB", (160, 160), ground)
    d = ImageDraw.Draw(im)
    d.rectangle([60, 18, 100, 142], fill=ink)
    d.rectangle([18, 60, 142, 100], fill=ink)
    return im


def buttons():
    """A strip of a control desk: lamps, switches, name plates."""
    im = Image.new("RGB", (512, 220), (124, 134, 128))
    d = ImageDraw.Draw(im)
    r = np.random.default_rng(7)
    for row in range(3):
        for i in range(12):
            x, y = 24 + i * 42, 22 + row * 70
            c = [(60, 40, 38), (40, 58, 44), (66, 58, 34), (186, 60, 44)][int(r.choice(4, p=[0.4, 0.3, 0.2, 0.1]))]
            d.rectangle([x - 14, y + 34, x + 14, y + 43], fill=(216, 212, 198))
            if row == 1:
                d.ellipse([x - 13, y - 13, x + 13, y + 13], fill=(34, 35, 36))
                a = r.uniform(-0.8, 0.8)
                d.line([x, y, x + 12 * math.sin(a), y - 12 * math.cos(a)], fill=(220, 220, 214), width=4)
            else:
                d.ellipse([x - 12, y - 12, x + 12, y + 12], fill=(70, 72, 72))
                d.ellipse([x - 9, y - 9, x + 9, y + 9], fill=c)
    return im


def scheme():
    """The wall diagram over a control desk: lines, valves and lamps."""
    im = Image.new("RGB", (512, 256), (56, 74, 70))
    d = ImageDraw.Draw(im)
    r = np.random.default_rng(12)
    inks = [(206, 196, 150), (112, 160, 176), (190, 98, 70)]
    for i in range(9):
        y, x = 24 + i * 26, 20
        while x < 470:
            n = x + r.integers(30, 110)
            d.line([x, y, min(n, 490), y], fill=inks[i % 3], width=4)
            if r.random() < 0.6 and i < 8:
                d.line([min(n, 490), y, min(n, 490), y + 26], fill=inks[i % 3], width=4)
            if r.random() < 0.6:
                d.polygon([(n - 9, y - 7), (n + 9, y + 7), (n + 9, y - 7), (n - 9, y + 7)], fill=(222, 218, 200))
            else:
                d.ellipse([n - 6, y - 6, n + 6, y + 6], fill=[(200, 70, 50), (90, 150, 90)][int(r.integers(2))])
            x = n + 8
    return im


def arrows():
    im = Image.new("RGBA", (150, 190), (*INK, 0))
    d = ImageDraw.Draw(im)
    for x in (46, 104):
        d.polygon([(x, 22), (x + 24, 58), (x + 9, 58), (x + 9, 118), (x - 9, 118), (x - 9, 58), (x - 24, 58)], fill=INK)
    d.rectangle([20, 128, 130, 134], fill=INK)
    text(d, (75, 160), "THIS SIDE UP", 18, INK)
    return im


def stripes():
    im = Image.new("RGB", (256, 64), YELLOW)
    d = ImageDraw.Draw(im)
    for x in range(-64, 256, 64):
        d.polygon([(x, 64), (x + 32, 64), (x + 96, 0), (x + 64, 0)], fill=INK)
    return im


def paper(seed):
    im = Image.new("RGB", (120, 160), (220, 218, 206))
    d = ImageDraw.Draw(im)
    r = np.random.default_rng(seed)
    d.rectangle([14, 14, 70, 22], fill=(60, 62, 64))
    for i in range(14):
        d.rectangle([14, 36 + i * 8, 14 + r.integers(40, 92), 38 + i * 8], fill=(120, 122, 124))
    return im


def sheet(folder):
    s = Sheet()
    s.im = s.im.convert("RGBA")
    for i, n in enumerate(("21 50 143 0 827-4", "21 50 143 0 391-6", "21 50 143 1 066-2")):
        s.place(f"wagon{i}", words(420, 120, None, [(n, 0.04, 0.34, 40, WHITE, "lm"), ("HAL  Gbs", 0.04, 0.74, 28, WHITE, "lm"), ("REV 11.88", 0.96, 0.74, 20, WHITE, "rm")]))
    table = words(220, 150, None, [("A    B    C", 0.56, 0.16, 18, WHITE)] + [(f"{k}   {v}", 0.08, 0.42 + i * 0.26, 20, WHITE, "lm") for i, (k, v) in enumerate((("90", "17.5  21.5  25.5"), ("120", "00.0")))], "Inter-Bold")
    s.place("wagon_table", table)
    s.place("flat_no", words(420, 60, None, [("31 50 390 2 118-7   Ks", 0.03, 0.5, 30, WHITE, "lm")]))
    s.place("tank_no", words(420, 70, None, [("33 50 783 5 240-1", 0.03, 0.5, 36, INK, "lm")]))
    s.place("tank_brand", words(620, 130, None, [("NORDAL", 0.03, 0.42, 92, (30, 84, 110), "lm"), ("CHEMICAL WORKS", 0.03, 0.86, 26, (30, 84, 110), "lm")]))
    plate = words(160, 116, ORANGE, [("30", 0.5, 0.27, 46, INK), ("1202", 0.5, 0.74, 46, INK)])
    ImageDraw.Draw(plate).rectangle([0, 0, 159, 115], outline=INK, width=5)
    ImageDraw.Draw(plate).line([0, 58, 160, 58], fill=INK, width=5)
    s.place("tank_plate", plate)
    s.place("loco_no", words(360, 90, None, [("V 84 012", 0.5, 0.5, 60, CREAM)]))
    s.place("lorry_side", words(900, 220, None, [("HALVARD", 0.03, 0.42, 130, BLUE, "lm"), ("HAULAGE  &  STORAGE", 0.035, 0.84, 44, BLUE, "lm"), ("TEL 20 41", 0.97, 0.84, 36, BLUE, "rm")]))
    s.place("lorry_plate", words(200, 50, WHITE, [("HV 41-26", 0.5, 0.5, 36, INK)]))
    s.place("fuel_side", words(760, 130, None, [("HEATING OIL", 0.03, 0.4, 74, RED, "lm"), ("NO FLAME WITHIN 20 m", 0.03, 0.85, 26, INK, "lm")]))
    s.place("forklift", words(300, 80, None, [("BALKO 2500", 0.5, 0.5, 42, INK)]))
    s.place("gun_crate", words(480, 130, None, [("RIFLES 7.62  x 10", 0.04, 0.32, 38, (210, 204, 170), "lm"), ("LOT 114-88   41 kg", 0.04, 0.74, 28, (210, 204, 170), "lm")]))
    s.place("green_cross", cross(WHITE, GREEN))
    s.place("medical", words(260, 70, WHITE, [("MEDICAL STORES", 0.5, 0.5, 27, GREEN)]))
    s.place("this_way_up", arrows())
    s.place("crate_from", words(360, 170, None, [("NORDAL WORKS", 0.05, 0.2, 38, INK, "lm"), ("HALVARD  STN.", 0.05, 0.5, 32, INK, "lm"), ("GROSS 640 kg", 0.05, 0.8, 28, INK, "lm")]))
    s.place("rack_load", words(300, 80, WHITE, [("MAX 1000 kg / SHELF", 0.5, 0.5, 25, RED)]))
    s.place("stripes", stripes())
    for i in range(6):
        s.place(f"dial{i}", dial(120, i))
    s.place("buttons", buttons())
    s.place("scheme", scheme())
    for k in ("bolt", "drop", "mark"):
        s.place(f"warn_{k}", triangle(k))
    s.place("goods3", diamond("3", RED, WHITE))
    s.place("goods8", diamond("8", WHITE, INK))
    for i in range(3):
        s.place(f"paper{i}", paper(i))
    s.place("parcel", words(150, 100, WHITE, [("HALVARD POST", 0.5, 0.2, 16, INK), ("No 4471 902", 0.5, 0.5, 18, INK), ("|||  || ||| | ||", 0.5, 0.8, 20, INK)]))
    for i in range(1, 9):
        s.place(f"no{i}", words(120, 120, WHITE, [(str(i), 0.5, 0.52, 96, INK)]))
    for i in range(1, 7):  # painted on the ends of the sheds
        s.place(f"shed{i}", words(150, 170, None, [(str(i), 0.5, 0.52, 160, WHITE)]))
    s.place("yard_board", words(760, 130, (32, 52, 74), [("HALVARD  GOODS YARD", 0.5, 0.4, 58, WHITE), ("ALL VISITORS REPORT TO THE SIGNAL BOX", 0.5, 0.8, 25, WHITE)]))
    s.place("tunnel_board", words(520, 110, YELLOW, [("TUNNEL 1.2 km", 0.5, 0.34, 48, INK), ("NO WAY OUT ON FOOT", 0.5, 0.76, 32, RED)]))
    s.place("vat_name", words(340, 120, WHITE, [("REACTOR", 0.05, 0.3, 38, INK, "lm"), ("18 m³   6 bar   140 °C", 0.05, 0.72, 25, INK, "lm")]))
    s.place("acid", words(340, 90, YELLOW, [("SULPHURIC ACID", 0.5, 0.34, 34, INK), ("WEAR EYE PROTECTION", 0.5, 0.76, 22, INK)]))
    s.place("solvent", words(340, 90, (188, 60, 46), [("SOLVENT", 0.5, 0.36, 42, WHITE), ("NO OPEN FLAME", 0.5, 0.78, 24, WHITE)]))
    s.place("samples", words(260, 80, BLUE, [("SAMPLES  -20 °C", 0.5, 0.5, 29, WHITE)]))
    s.place("maker", words(260, 80, (40, 42, 44), [("VOLDEN", 0.5, 0.36, 40, STEEL), ("MACHINE WORKS", 0.5, 0.78, 19, STEEL)]))
    s.place("works_board", words(900, 150, (36, 74, 62), [("KESTNER CHEMICAL WORKS", 0.5, 0.36, 62, WHITE), ("HALVARD PLANT   ALL DELIVERIES REPORT TO THE GATE", 0.5, 0.78, 26, WHITE)]))
    for id, name in (("process", "PROCESS HALL"), ("laboratory", "LABORATORY"), ("offices", "WORKS OFFICE"), ("workshop", "PRESS SHOP"), ("boilers", "BOILER HOUSE")):
        s.place(f"name_{id}", words(500, 84, (36, 74, 62), [(name, 0.5, 0.52, 50, WHITE)]))
    s.place("no_smoking", words(300, 110, (188, 40, 34), [("NO SMOKING", 0.5, 0.36, 42, WHITE), ("NO MATCHES  NO LIGHTERS", 0.5, 0.76, 20, WHITE)]))
    s.place("hard_hats", words(300, 110, BLUE, [("HELMET AND GOGGLES", 0.5, 0.36, 25, WHITE), ("BEYOND THIS DOOR", 0.5, 0.7, 25, WHITE)]))
    s.place("edge_mines", words(250, 158, (222, 214, 196), [("DANGER", 0.5, 0.26, 50, RED), ("MINES", 0.5, 0.58, 50, RED), ("END OF THE CLEARED AREA", 0.5, 0.87, 15, INK)]))
    s.place("edge_snipers", words(250, 158, (214, 172, 44), [("STOP", 0.5, 0.27, 56, INK), ("BORDER ZONE", 0.5, 0.58, 29, INK), ("YOU WILL BE SHOT AT", 0.5, 0.84, 20, INK)]))
    s.place("weir", words(250, 96, WHITE, [("CANAL WEIR", 0.5, 0.32, 35, BLUE), ("ONE HOLDS THE GATE", 0.5, 0.66, 16, INK), ("THE OTHERS CROSS", 0.5, 0.85, 16, INK)]))
    s.im.save(folder / "prints.png")
    (folder / "prints.json").write_text(json.dumps(s.at, indent=1))
    print("prints reach down to", s.y + s.row, "of", s.im.size[1])


if __name__ == "__main__":
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    sheet(out)
