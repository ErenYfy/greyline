"""Draws the hideout's printed things on one sheet: room signs, dials, screens,
posters, the wall map and the paper targets.

    python tools/map/panels.py <out folder>

Writes panels.png and panels.json, the same way labels.py does.
"""
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from labels import CREAM, INK, Sheet, poster, text

ROOT = Path(__file__).resolve().parents[2]
ENAMEL, AMBER, LIME, STEEL = (34, 52, 62), (240, 176, 66), (126, 226, 132), (62, 66, 68)


def plate(words, number, w=500, h=118):
    """An enamel sign: the room's number in a square, then its name."""
    im = Image.new("RGB", (w, h), ENAMEL)
    d = ImageDraw.Draw(im)
    d.rectangle([6, 6, w - 7, h - 7], outline=CREAM, width=5)
    d.rectangle([6, 6, h, h - 7], fill=CREAM)
    text(d, (h / 2 + 3, h / 2 + 2), number, h * 0.72, ENAMEL)
    text(d, (h + (w - h) / 2, h / 2 + 2), words, h * 0.44, CREAM)
    return im


def dial(value, unit, red=0.8, size=200):
    im = Image.new("RGB", (size, size), (30, 31, 32))
    d = ImageDraw.Draw(im)
    c, r = size / 2, size * 0.46
    d.ellipse([c - r, c - r, c + r, c + r], fill=(228, 226, 214), outline=(120, 122, 122), width=7)
    angle = lambda t: math.radians(140 + 260 * t)
    d.arc([c - r * 0.82, c - r * 0.82, c + r * 0.82, c + r * 0.82], 140 + 260 * red, 400, fill=(186, 44, 34), width=9)
    for i in range(11):
        a, k = angle(i / 10), 0.66 if i % 5 else 0.56
        d.line([(c + r * k * math.cos(a), c + r * k * math.sin(a)), (c + r * 0.8 * math.cos(a), c + r * 0.8 * math.sin(a))], fill=INK, width=5)
    a = angle(value)
    d.line([(c - 18 * math.cos(a), c - 18 * math.sin(a)), (c + r * 0.72 * math.cos(a), c + r * 0.72 * math.sin(a))], fill=INK, width=8)
    d.ellipse([c - 12, c - 12, c + 12, c + 12], fill=INK)
    text(d, (c, c + r * 0.5), unit, size * 0.13, INK, "Inter-Bold")
    return im


def screen(kind, seed, ink, w=440, h=330):
    im = Image.new("RGB", (w, h), (9, 14, 12))
    d = ImageDraw.Draw(im)
    r = np.random.default_rng(seed)
    dim = tuple(int(v * 0.4) for v in ink)
    if kind == "text":
        y = 26
        while y < h - 20:
            x = 20 + 26 * int(r.integers(0, 3))
            while x < w - 60 and r.random() < 0.82:
                n = int(r.integers(18, 84))
                d.rectangle([x, y, min(x + n, w - 16), y + 7], fill=ink if r.random() < 0.7 else dim)
                x += n + 11
            y += 19
        d.rectangle([20, h - 28, 34, h - 14], fill=ink)
    elif kind == "scope":
        for i in range(9):
            d.line([(20 + i * 50, 20), (20 + i * 50, h - 20)], fill=(20, 44, 34), width=2)
        for i in range(7):
            d.line([(20, 20 + i * 48), (w - 20, 20 + i * 48)], fill=(20, 44, 34), width=2)
        d.line([(x, h / 2 + 84 * math.sin(x / 23) * math.exp(-((x - w / 2) / 150) ** 2)) for x in range(20, w - 20, 3)], fill=ink, width=5)
    else:  # bars and a slow line
        for i in range(12):
            k = int(r.integers(30, 150))
            d.rectangle([28 + i * 33, h - 26 - k, 48 + i * 33, h - 26], fill=dim)
        y = h * 0.45 + np.cumsum(r.normal(0, 7, 40))
        d.line([(24 + i * 10, float(v)) for i, v in enumerate(y)], fill=ink, width=5)
        d.rectangle([20, 18, 190, 32], fill=ink)
    glow = im.filter(ImageFilter.GaussianBlur(6))
    return Image.fromarray(np.clip(np.asarray(im) * 0.85 + np.asarray(glow) * 0.6, 0, 255).astype(np.uint8))


def board(w=480, h=560):
    """The front of an electrical cabinet: dials, lamps, switches."""
    im = Image.new("RGB", (w, h), (150, 154, 146))
    d = ImageDraw.Draw(im)
    d.rectangle([10, 10, w - 11, h - 11], outline=(108, 112, 106), width=5)
    for i, (v, u) in enumerate(((0.62, "V"), (0.44, "A"), (0.55, "Hz"))):
        im.paste(dial(v, u, size=130), (32 + i * 144, 34))
    for i in range(8):
        x = 58 + i * 52
        d.ellipse([x - 13, 192, x + 13, 218], fill=[(64, 190, 90), (226, 160, 40), (196, 44, 34)][(0, 0, 1, 0, 0, 2, 0, 1)[i]], outline=INK, width=3)
        d.rectangle([x - 17, 228, x + 17, 238], fill=CREAM)
    for row in range(3):
        for i in range(8):
            x, y = 58 + i * 52, 270 + row * 78
            d.rounded_rectangle([x - 18, y, x + 18, y + 54], 4, fill=(40, 42, 42))
            up = (i * 7 + row * 3) % 5
            d.rounded_rectangle([x - 9, y + (6 if up else 28), x + 9, y + (26 if up else 48)], 3, fill=(206, 204, 194) if up else (186, 52, 38))
    d.rectangle([28, h - 48, w - 29, h - 24], fill=(238, 196, 60))
    text(d, (w / 2, h - 35), "MAINS  400 V", 20, INK)
    return im


def target(w=330, h=560):
    im = Image.new("RGB", (w, h), (214, 204, 178))
    d = ImageDraw.Draw(im)
    d.ellipse([w / 2 - 44, 34, w / 2 + 44, 140], fill=(38, 40, 40))
    d.rounded_rectangle([44, 128, w - 45, h - 36], 60, fill=(38, 40, 40))
    for i in range(5):
        r = 28 + i * 26
        d.ellipse([w / 2 - r, 280 - r * 1.25, w / 2 + r, 280 + r * 1.25], outline=(214, 204, 178), width=3)
    text(d, (w / 2, 280), "10", 26, (214, 204, 178))
    r = np.random.default_rng(5)
    for _ in range(13):
        x, y = w / 2 + r.normal(0, 46), 280 + r.normal(0, 62)
        d.ellipse([x - 6, y - 6, x + 6, y + 6], fill=(236, 230, 210), outline=(90, 84, 70))
    return im


def sheet(folder):
    s = Sheet()
    for number, (name, words) in enumerate((("stash", "STASH"), ("workbench", "WORKBENCH"), ("generator", "GENERATOR"), ("medical", "MEDICAL"), ("water", "WATER"), ("server", "SERVERS"), ("range", "RANGE")), 1):
        s.place(name, plate(words, str(number)))
    s.place("way_out", plate("WAY UP", "0"))
    s.place("board", board())
    s.place("target", target())
    plan = Image.open(ROOT / "docs/halvard-map-plan.png").convert("RGB")
    k = min(plan.size)
    left, top = 0, (plan.height - k) // 2
    paper = plan.crop((left, top, left + k, top + k)).resize((620, 620), Image.LANCZOS)
    paper = Image.fromarray((np.asarray(paper) * np.array((0.96, 0.92, 0.8))).astype(np.uint8))
    d = ImageDraw.Draw(paper)
    for x, y in ((180, 220), (402, 316), (300, 470)):
        d.ellipse([x - 24, y - 24, x + 24, y + 24], outline=(186, 30, 24), width=6)
    d.line([(180, 220), (300, 470), (402, 316)], fill=(186, 30, 24), width=4)
    s.place("map", paper)
    s.place("lamp_low", poster([(0.62, "KEEP THE", 0.09, "Inter-Bold"), (0.74, "LAMP LOW", 0.12, "Inter-ExtraBold"), (0.9, "Shelter rule 4", 0.05, "Inter-Medium")], (44, 66, 74), CREAM))
    d = ImageDraw.Draw(s.im)
    x0, y0 = int(s.at["lamp_low"][0] * 2048), int((1 - s.at["lamp_low"][3]) * 2048)
    d.polygon([(x0 + 150, y0 + 40), (x0 + 60, y0 + 200), (x0 + 240, y0 + 200)], fill=AMBER)
    d.rectangle([x0 + 128, y0 + 28, x0 + 172, y0 + 62], fill=CREAM)
    s.place("text", screen("text", 3, LIME))
    s.place("text2", screen("text", 8, AMBER))
    s.place("scope", screen("scope", 1, LIME))
    s.place("bars", screen("bars", 4, AMBER))
    s.place("boil", poster([(0.2, "BOIL IT", 0.13, "Inter-ExtraBold"), (0.34, "FILTER IT", 0.115, "Inter-ExtraBold"), (0.48, "THEN DRINK IT", 0.075, "Inter-ExtraBold"), (0.88, "Halvard Civil Protection", 0.045, "Inter-Medium")], (226, 220, 196), (34, 84, 120)))
    s.place("hands", poster([(0.18, "CLEAN HANDS", 0.09, "Inter-ExtraBold"), (0.3, "CLOSED WOUNDS", 0.078, "Inter-ExtraBold"), (0.9, "First aid post", 0.05, "Inter-Medium")], (232, 232, 224), (30, 112, 70)))
    d = ImageDraw.Draw(s.im)
    x0, y0 = int(s.at["hands"][0] * 2048), int((1 - s.at["hands"][3]) * 2048)
    d.rectangle([x0 + 126, y0 + 170, x0 + 174, y0 + 330], fill=(30, 112, 70))
    d.rectangle([x0 + 70, y0 + 226, x0 + 230, y0 + 274], fill=(30, 112, 70))
    s.place("volt", poster([(0.72, "DANGER", 0.13, "Inter-ExtraBold"), (0.86, "400 VOLTS", 0.09, "Inter-ExtraBold")], (238, 196, 60), INK, 300, 340))
    d = ImageDraw.Draw(s.im)
    x0, y0 = int(s.at["volt"][0] * 2048), int((1 - s.at["volt"][3]) * 2048)
    d.polygon([(x0 + 166, y0 + 24), (x0 + 96, y0 + 128), (x0 + 142, y0 + 128), (x0 + 122, y0 + 208), (x0 + 204, y0 + 98), (x0 + 154, y0 + 98)], fill=INK)
    for i, (v, u) in enumerate(((0.55, "BAR"), (0.72, "C"), (0.35, "FUEL"))):
        s.place(f"dial{i}", dial(v, u))
    s.im.save(folder / "panels.png")
    (folder / "panels.json").write_text(json.dumps(s.at, indent=1))


if __name__ == "__main__":
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    sheet(out)
