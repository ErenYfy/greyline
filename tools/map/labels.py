"""Draws the printed things on the map (signs, packets, pump fronts) on one
sheet, plus the see-through overlays (cracks, stains) and the leaves.

    python tools/map/labels.py <out folder>

Every name on them is made up. Writes labels.png with labels.json (where each
picture sits, as u0 v0 u1 v1 with v up), overlays/*.png and leaves/*.png.
"""
import json
import math
import sys
from pathlib import Path
from types import SimpleNamespace

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

from textures import cloud, noise, smooth

INTER = "/usr/share/fonts/opentype/inter/"
TEAL, CREAM, ORANGE, INK = (26, 84, 78), (232, 224, 202), (212, 112, 38), (28, 30, 30)
SIZE = 2048


def font(size, face="Inter-ExtraBold"):
    return ImageFont.truetype(f"{INTER}{face}.otf", int(size))


class Sheet:
    def __init__(self):
        self.im = Image.new("RGB", (SIZE, SIZE), (120, 120, 118))
        self.at, self.x, self.y, self.row = {}, 4, 4, 0

    def place(self, name, picture):
        w, h = picture.size
        if self.x + w + 4 > SIZE:
            self.x, self.y, self.row = 4, self.y + self.row + 6, 0
        assert self.y + h < SIZE, f"no room for {name}"
        # A one pixel frame of the picture's own edge stops colours bleeding in.
        self.im.paste(picture.resize((w + 4, h + 4)), (self.x - 2, self.y - 2))
        self.im.paste(picture, (self.x, self.y))
        self.at[name] = [self.x / SIZE, 1 - (self.y + h) / SIZE, (self.x + w) / SIZE, 1 - self.y / SIZE]
        self.x += w + 6
        self.row = max(self.row, h)


def text(d, at, words, size, fill, face="Inter-ExtraBold", anchor="mm"):
    d.text(at, words, font=font(size, face), fill=fill, anchor=anchor)


def tarn(w, h, ground=TEAL, ink=CREAM):
    """The fuel brand: TARN with a drop over water lines."""
    im = Image.new("RGB", (w, h), ground)
    d = ImageDraw.Draw(im)
    s = h * 0.62
    cx, cy = h * 0.62, h * 0.5
    d.polygon([(cx, cy - s * 0.55), (cx + s * 0.34, cy + s * 0.12), (cx - s * 0.34, cy + s * 0.12)], fill=ORANGE)
    d.ellipse([cx - s * 0.385, cy - s * 0.2, cx + s * 0.385, cy + s * 0.55], fill=ORANGE)
    for i in range(2):
        y = cy + s * (0.16 + 0.17 * i)
        d.line([(cx - s * 0.24, y), (cx + s * 0.24, y)], fill=ground, width=max(2, int(s * 0.06)))
    text(d, (h * 1.22, h * 0.51), "TARN", h * 0.74, ink, "InterDisplay-Bold", "lm")
    return im


def price_board():
    im = Image.new("RGB", (420, 900), CREAM)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 420, 170], fill=TEAL)
    im.paste(tarn(380, 112), (28, 30))
    d.rectangle([0, 170, 420, 182], fill=ORANGE)
    for i, (kind, price) in enumerate([("95", "14.89"), ("98", "15.64"), ("DIESEL", "13.20"), ("AUTOGAS", "7.95")]):
        y = 215 + i * 140
        d.rounded_rectangle([22, y, 398, y + 118], 8, fill=INK)
        text(d, (38, y + 60), kind, 44 if len(kind) < 4 else 25, CREAM, anchor="lm")
        text(d, (384, y + 60), price, 66, (238, 196, 70), "Inter-Bold", "rm")
    d.rectangle([0, 790, 420, 900], fill=TEAL)
    text(d, (210, 830), "SHOP  ·  WORKSHOP", 34, CREAM)
    text(d, (210, 870), "OPEN 06 - 23", 26, CREAM, "Inter-Bold")
    return im


def pump_face():
    im = Image.new("RGB", (300, 420), CREAM)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 300, 64], fill=TEAL)
    im.paste(tarn(180, 52), (60, 6))
    d.rounded_rectangle([22, 82, 278, 232], 10, fill=(38, 42, 40))
    for i, (name, value) in enumerate([("TOTAL", "0041.70"), ("LITRES", "02.80")]):
        y = 94 + i * 66
        d.rectangle([36, y + 16, 264, y + 58], fill=(128, 142, 116))
        text(d, (256, y + 37), value, 36, (34, 40, 32), "Inter-Bold", "rm")
        text(d, (38, y + 8), name, 13, CREAM, "Inter-Bold", "lm")
    for i, (name, c) in enumerate([("95", (60, 128, 70)), ("98", (44, 84, 150)), ("D", (30, 30, 32))]):
        x = 24 + i * 88
        d.rounded_rectangle([x, 250, x + 76, 322], 8, fill=c)
        text(d, (x + 38, 286), name, 40, CREAM)
    text(d, (150, 350), "SWITCH ENGINE OFF", 21, INK)
    text(d, (150, 376), "NO OPEN FLAME  ·  NO PHONES", 14, (170, 40, 32), "Inter-Bold")
    text(d, (150, 400), "PAY INSIDE", 17, INK, "Inter-Bold")
    return im


def packet(name, ground, ink, band, kind, seed):
    im = Image.new("RGB", (150, 190), ground)
    d = ImageDraw.Draw(im)
    r = np.random.default_rng(seed)
    if kind == 0:
        d.ellipse([20, 76, 130, 186], fill=band)
        for _ in range(9):
            x, y = r.uniform(42, 104), r.uniform(100, 160)
            d.ellipse([x - 9, y - 7, x + 9, y + 7], fill=tuple(int(c * 0.72) for c in band))
    elif kind == 1:
        d.polygon([(0, 190), (150, 95), (150, 190)], fill=band)
        d.rectangle([14, 150, 60, 176], fill=ink)
    else:
        for i in range(4):
            d.rectangle([0, 100 + i * 24, 150, 111 + i * 24], fill=band)
    text(d, (75, 46), name, 168 / max(len(name), 4), ink, "InterDisplay-Bold")
    text(d, (75, 72), r.choice(["ORIGINAL", "CLASSIC", "500 g", "FAMILY PACK"]), 13, ink, "Inter-Bold")
    return im


PACKETS = [
    ("KORNI", (196, 52, 38), CREAM, (238, 190, 80)), ("Fjell", (232, 226, 206), TEAL, (108, 160, 150)),
    ("SALTO", (238, 184, 56), INK, (196, 60, 40)), ("Havre", (120, 82, 50), CREAM, (226, 200, 150)),
    ("BRUSK", (34, 74, 122), CREAM, (220, 224, 226)), ("Moltu", (222, 118, 42), CREAM, (250, 204, 110)),
    ("KNEK", (60, 104, 62), CREAM, (220, 196, 112)), ("Vaska", (222, 228, 232), (30, 78, 140), (90, 150, 200)),
    ("RUGA", (92, 46, 44), CREAM, (200, 150, 100)), ("Smør+", (246, 226, 140), (120, 60, 30), (220, 160, 60)),
    ("TINDE", (226, 226, 222), (170, 36, 40), (190, 50, 50)), ("Natt", (36, 38, 58), (236, 210, 130), (92, 92, 140)),
]


def poster(lines, ground, ink, w=300, h=420, bar=None):
    im = Image.new("RGB", (w, h), ground)
    d = ImageDraw.Draw(im)
    if bar:
        d.rectangle([0, 0, w, h * 0.17], fill=bar[0])
        text(d, (w / 2, h * 0.087), bar[1], h * bar[2], bar[3])
    for y, words, size, face in lines:
        text(d, (w / 2, h * y), words, h * size, ink, face)
    return im


def sheet(folder):
    s = Sheet()
    s.place("price", price_board())
    s.place("pump", pump_face())
    notice = poster(
        [(0.27, "QUARANTINE LINE", 0.062, "Inter-ExtraBold"), (0.35, "HALVARD DISTRICT", 0.045, "Inter-Bold")]
        + [(0.45 + i * 0.05, t, 0.032, "Inter-Medium") for i, t in enumerate([
            "Entry and exit are closed until", "further notice. Do not drink the", "water. Do not enter the plant.",
            "Report anyone who is sick to the", "checkpoint on the south road."])]
        + [(0.82, "STAY INDOORS", 0.075, "Inter-ExtraBold"), (0.92, "Order 14 / Civil Protection", 0.03, "Inter-Medium")],
        (236, 226, 188), INK, bar=((196, 52, 36), "WARNING", 0.1, CREAM))
    s.place("notice", notice)
    coffee = poster([(0.8, "FRESH COFFEE", 0.085, "Inter-ExtraBold"), (0.9, "and a bun  25,-", 0.06, "Inter-Bold")], (70, 42, 30), CREAM)
    d = ImageDraw.Draw(coffee)
    d.rounded_rectangle([85, 130, 200, 270], 18, fill=CREAM)
    d.arc([180, 155, 245, 230], -90, 90, fill=CREAM, width=14)
    d.rectangle([97, 142, 188, 156], fill=(40, 24, 18))
    for i in range(3):
        d.line([(115 + i * 28 + 7 * math.sin(k / 3), 118 - k * 3) for k in range(20)], fill=(170, 140, 120), width=6)
    s.place("coffee", coffee)
    tyre = poster([(0.1, "WINTER TYRES", 0.085, "Inter-ExtraBold"), (0.9, "FITTED WHILE YOU WAIT", 0.052, "Inter-Bold")], (232, 190, 60), INK)
    d = ImageDraw.Draw(tyre)
    d.ellipse([50, 105, 250, 305], fill=INK)
    d.ellipse([98, 153, 202, 257], fill=(200, 200, 196))
    for i in range(24):
        a = i * math.pi / 12
        d.line([(150 + 92 * math.cos(a), 205 + 92 * math.sin(a)), (150 + 101 * math.cos(a), 205 + 101 * math.sin(a))], fill=(232, 190, 60), width=6)
    s.place("tyres", tyre)
    for i, p in enumerate(PACKETS):
        s.place(f"packet{i}", packet(*p, i % 3, i))
    s.place("fascia", tarn(760, 150))
    s.place("fridge", poster([(0.5, "COLD DRINKS", 0.62, "Inter-ExtraBold")], (36, 86, 140), CREAM, 620, 96))
    s.place("workshop", poster([(0.5, "WORKSHOP", 0.66, "Inter-ExtraBold")], CREAM, TEAL, 560, 100))
    s.place("exit", poster([(0.5, "EXIT", 0.62, "Inter-ExtraBold")], (30, 120, 66), (240, 244, 238), 220, 90))
    town = Image.new("RGB", (640, 200), (238, 196, 60))
    d = ImageDraw.Draw(town)
    d.rounded_rectangle([8, 8, 632, 192], 16, outline=INK, width=8)
    text(d, (320, 104), "HALVARD", 104, INK, "InterDisplay-Bold")
    s.place("town", town)
    for name, words in (("speed", "50"), ("stop", "")):
        im = Image.new("RGB", (220, 220), (238, 236, 228))
        d = ImageDraw.Draw(im)
        d.ellipse([4, 4, 216, 216], fill=(188, 36, 32))
        d.ellipse([30, 30, 190, 190], fill=(238, 236, 228))
        if words:
            text(d, (110, 112), words, 96, INK)
        s.place(name, im)
    flame = Image.new("RGB", (200, 200), (196, 52, 36))
    d = ImageDraw.Draw(flame)
    d.polygon([(100, 18), (182, 100), (100, 182), (18, 100)], outline=CREAM, width=5)
    d.polygon([(100, 44), (128, 92), (124, 122), (76, 122), (72, 92), (88, 78)], fill=CREAM)
    d.line([(70, 134), (130, 134)], fill=CREAM, width=7)
    s.place("flammable", flame)
    match = Image.new("RGB", (200, 200), (238, 236, 228))
    d = ImageDraw.Draw(match)
    d.rectangle([94, 84, 106, 156], fill=INK)  # a burning match
    d.polygon([(100, 34), (118, 66), (112, 86), (88, 86), (82, 66)], fill=(196, 52, 36))
    d.ellipse([16, 16, 184, 184], outline=(188, 36, 32), width=18)
    d.line([(44, 44), (156, 156)], fill=(188, 36, 32), width=18)
    s.place("noflame", match)
    for i, plate in enumerate(["HV 40718", "KD 22963"]):
        im = Image.new("RGB", (330, 74), (238, 238, 232))
        d = ImageDraw.Draw(im)
        d.rounded_rectangle([2, 2, 328, 72], 8, outline=INK, width=3)
        text(d, (165, 39), plate, 54, INK, "Inter-Bold")
        s.place(f"plate{i}", im)
    keys = Image.new("RGB", (220, 140), (58, 60, 62))
    d = ImageDraw.Draw(keys)
    for i in range(7):
        for j in range(4):
            c = ORANGE if (i, j) == (6, 3) else ((214, 210, 198) if i < 4 else (120, 140, 150))
            d.rounded_rectangle([8 + i * 30, 8 + j * 33, 32 + i * 30, 35 + j * 33], 4, fill=c)
    s.place("keys", keys)
    clock = Image.new("RGB", (200, 200), (236, 234, 226))
    d = ImageDraw.Draw(clock)
    for i in range(12):
        a = i * math.pi / 6
        d.line([(100 + 74 * math.cos(a), 100 + 74 * math.sin(a)), (100 + 88 * math.cos(a), 100 + 88 * math.sin(a))], fill=INK, width=6)
    d.line([(100, 100), (62, 66)], fill=INK, width=8)
    d.line([(100, 100), (112, 28)], fill=INK, width=5)
    s.place("clock", clock)
    for i in range(6):
        r = np.random.default_rng(300 + i)
        ground = tuple(int(v) for v in r.integers(40, 220, 3))
        im = Image.new("RGB", (150, 200), ground)
        d = ImageDraw.Draw(im)
        d.rectangle([0, 60, 150, 200], fill=tuple(int(v * 0.7) for v in ground))
        d.ellipse([45, 78, 105, 138], fill=(206, 170, 140))
        d.rectangle([30, 138, 120, 200], fill=tuple(int(v) for v in r.integers(30, 200, 3)))
        text(d, (75, 30), ["MOTOR", "Hjem", "FISKE", "Radio", "JAKT", "Uka"][i], 34, CREAM)
        s.place(f"magazine{i}", im)
    s.im.save(folder / "labels.png")
    (folder / "labels.json").write_text(json.dumps(s.at, indent=1))


SIGNS = [  # name, words, ground, ink, width, height, size of the letters
    ("hotel", "HOTEL FJELLHEIM", (92, 34, 34), (236, 214, 160), 1100, 130, 0.7),
    ("hotel_tall", "HOTEL", (92, 34, 34), (236, 214, 160), 560, 150, 0.8),
    ("grocer", "DAGMAR'S MARKET", (178, 52, 38), CREAM, 1000, 130, 0.7),
    ("hardware", "BOLT & SPADE  HARDWARE", (36, 62, 92), (240, 196, 70), 1300, 130, 0.62),
    ("police", "POLICE", (24, 44, 84), (240, 242, 244), 620, 150, 0.78),
    ("cafe", "ANCHOR CAFÉ", (30, 38, 34), (226, 178, 84), 760, 130, 0.7),
    ("laundry", "LAUNDRETTE", (222, 228, 230), (30, 90, 150), 760, 130, 0.66),
    ("townhall", "HALVARD TOWN HALL", (168, 160, 142), (52, 48, 42), 1300, 110, 0.7),
    ("kiosk", "NEWS  MAPS  SWEETS", (226, 190, 60), INK, 1000, 110, 0.62),
    ("bus", "BUS", (40, 92, 160), (240, 242, 244), 240, 110, 0.72),
    ("busname", "14  HALVARD  PLANT", INK, (238, 178, 60), 760, 100, 0.68),
    ("phone", "TELEPHONE", (150, 32, 28), CREAM, 520, 90, 0.68),
    ("danger", "DANGER  HIGH VOLTAGE", (238, 196, 60), INK, 760, 100, 0.6),
    ("livery", "POLICE", (238, 238, 232), (24, 44, 84), 520, 110, 0.82),
    ("timber", "HALVARD TIMBER", (40, 74, 58), (232, 222, 190), 680, 84, 0.7),
    ("quarantine", "QUARANTINE LINE", (196, 48, 38), (240, 240, 234), 560, 69, 0.66),
    ("restricted", "NO ENTRY  ARMY AREA", (236, 232, 218), (150, 32, 26), 500, 66, 0.56),
    ("tent", "FIELD POST 3", (92, 98, 74), (216, 214, 190), 620, 100, 0.68),
]


def signs(folder):
    """The town's signs, on a sheet of their own."""
    waiting = {}
    s = SimpleNamespace(place=waiting.__setitem__)
    cross = Image.new("RGB", (1200, 130), (232, 236, 230))
    d = ImageDraw.Draw(cross)
    d.rectangle([40, 50, 130, 80], fill=(30, 122, 70))
    d.rectangle([70, 20, 100, 110], fill=(30, 122, 70))
    text(d, (660, 66), "HALVARD PHARMACY", 88, (30, 100, 62), "InterDisplay-Bold")
    s.place("pharmacy", cross)
    for name, words, ground, ink, w, h, size in SIGNS:
        im = Image.new("RGB", (w, h), ground)
        d = ImageDraw.Draw(im)
        if name in ("hotel", "cafe", "phone"):
            d.rectangle([7, 7, w - 8, h - 8], outline=ink, width=4)
        text(d, (w / 2, h * 0.51), words, h * size, ink, "InterDisplay-Bold")
        s.place(name, im)
    for i, words in enumerate("ABCD"):
        im = Image.new("RGB", (200, 200), (38, 60, 92))
        d = ImageDraw.Draw(im)
        text(d, (100, 78), words, 130, (238, 240, 236), "InterDisplay-Bold")
        text(d, (100, 170), "ELM COURT", 28, (238, 240, 236), "Inter-Bold")
        s.place(f"block{i}", im)
    # Papers for the kiosk, notes for doors, a bus timetable and a street map.
    for i, head in enumerate(["PLANT CLOSED", "ARMY AT BRIDGE", "WHERE ARE THEY?", "STAY HOME"]):
        im = Image.new("RGB", (260, 340), (222, 216, 200))
        d = ImageDraw.Draw(im)
        text(d, (130, 26), ["HALVARD POST", "Morning Bell"][i % 2], 28, INK, "InterDisplay-Bold")
        d.line([(10, 46), (250, 46)], fill=INK, width=2)
        text(d, (130, 76), head, 236 / max(7, len(head)) * 1.5, INK)
        d.rectangle([14, 100, 150, 210], fill=(120 + 14 * i, 118, 112))
        for k in range(26):
            x = 160 if k < 12 else 14 + (k % 2) * 120
            y = 104 + k * 9 if k < 12 else 220 + (k // 2 - 6) * 14
            d.rectangle([x, y, x + (86 if k < 12 else 108), y + 3], fill=(120, 116, 106))
        s.place(f"paper{i}", im)
    note = poster([(0.3, "CLOSED", 0.12, "Inter-ExtraBold"), (0.5, "BY ORDER OF THE", 0.05, "Inter-Bold"), (0.58, "HEALTH OFFICE", 0.06, "Inter-ExtraBold"), (0.75, "Do not break the seal", 0.045, "Inter-Medium")], (232, 226, 206), (150, 32, 26))
    s.place("closed", note)
    times = Image.new("RGB", (300, 420), (236, 236, 230))
    d = ImageDraw.Draw(times)
    d.rectangle([0, 0, 300, 60], fill=(40, 92, 160))
    text(d, (150, 31), "TIMETABLE", 32, (240, 242, 244))
    for i in range(14):
        text(d, (40, 86 + i * 23), f"{6 + i:02d}", 17, INK, "Inter-Bold")
        for k in range(4):
            text(d, (100 + k * 48, 86 + i * 23), f"{(k * 15 + i * 7) % 60:02d}", 15, (70, 70, 70), "Inter-Medium")
    s.place("times", times)
    r = np.random.default_rng(77)
    for i, (ground, words, ink) in enumerate([((186, 212, 220), "FLY SOUTH", (30, 70, 110)), ((206, 84, 48), "FJELL TEA", CREAM)]):
        im = Image.new("RGB", (310, 600), ground)
        d = ImageDraw.Draw(im)
        for k in range(5):
            x = r.uniform(0, 310)
            d.polygon([(x - 160, 600), (x, r.uniform(240, 420)), (x + 170, 600)], fill=tuple(int(v * (0.62 + 0.06 * k)) for v in ground))
        text(d, (155, 90), words, 54, ink, "InterDisplay-Bold")
        s.place(f"advert{i}", im)
    # Drum fronts and dials used on machines.
    dial = Image.new("RGB", (240, 80), (206, 208, 206))
    d = ImageDraw.Draw(dial)
    for i in range(3):
        d.ellipse([12 + i * 54, 18, 56 + i * 54, 62], fill=(70, 72, 74))
        d.line([(34 + i * 54, 40), (34 + i * 54 + 14, 26)], fill=(230, 230, 226), width=4)
    d.rectangle([178, 22, 230, 58], fill=(120, 40, 34))
    s.place("dials", dial)
    files = Image.new("RGB", (640, 150), (60, 58, 54))
    d = ImageDraw.Draw(files)
    x = 2
    while x < 630:
        w = int(r.integers(12, 30))
        c = [(150, 60, 48), (70, 96, 120), (190, 176, 140), (84, 104, 78), (40, 42, 44), (206, 198, 176)][r.integers(6)]
        top = int(r.integers(2, 26))
        d.rectangle([x, top, x + w - 2, 150], fill=c)
        d.rectangle([x + 3, top + 24, x + w - 5, top + 54], fill=(226, 222, 206))
        x += w
    s.place("files", files)
    cloth = Image.new("RGB", (400, 260), (150, 60, 52))
    d = ImageDraw.Draw(cloth)
    for i in range(0, 400, 40):
        d.rectangle([i, 0, i + 12, 260], fill=(196, 150, 96))
    for i in range(0, 260, 40):
        d.rectangle([0, i, 400, i + 6], fill=(70, 40, 44))
    s.place("rug", cloth)
    s = Sheet()
    for name, picture in sorted(waiting.items(), key=lambda w: -w[1].size[1]):
        w, h = picture.size
        if w > 1010:  # two of the long ones go side by side
            picture = picture.resize((1010, h * 1010 // w), Image.LANCZOS)
        s.place(name, picture)
    s.im.save(folder / "signs.png")
    (folder / "signs.json").write_text(json.dumps(s.at, indent=1))


def rgba(folder, name, rgb, alpha):
    out = np.dstack([np.broadcast_to(rgb, (*alpha.shape, 3)), alpha])
    folder.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.clip(out * 255, 0, 255).astype(np.uint8), "RGBA").save(folder / f"{name}.png")


def overlays(folder):
    n = 1024
    yy, xx = np.mgrid[0:n, 0:n] / n
    edge = np.clip(np.minimum(np.minimum(xx, 1 - xx), np.minimum(yy, 1 - yy)) * 6, 0, 1)
    dist = np.hypot(xx - 0.5, yy - 0.5) * 2

    def cracks(seed, starts):
        im = Image.new("L", (n * 2, n * 2), 0)
        d = ImageDraw.Draw(im)
        r = np.random.default_rng(seed)
        def grow(x, y, a, width, left):
            while left > 0 and 0 < x < 2 * n and 0 < y < 2 * n:
                step = r.uniform(10, 26)
                a += r.normal(0, 0.33)
                x2, y2 = x + math.cos(a) * step, y + math.sin(a) * step
                d.line([(x, y), (x2, y2)], fill=255, width=max(1, int(width + r.normal(0, 1.1))))
                if r.random() < 0.055 and width > 2:
                    grow(x2, y2, a + r.choice([-1, 1]) * r.uniform(0.6, 1.3), width * 0.6, left * 0.5)
                x, y, left = x2, y2, left - step
                width = max(1, width * 0.996)
        for x, y, a, w in starts:
            grow(x * 2 * n, y * 2 * n, a, w, 2600)
        return np.asarray(im.resize((n, n), Image.LANCZOS)) / 255

    for i, starts in enumerate([
        [(0.03, 0.4, 0.1, 8), (0.97, 0.62, 3.2, 7)], [(0.5, 0.52, 0.4, 6), (0.5, 0.52, 2.4, 6), (0.5, 0.52, 4.4, 5)],
    ]):
        line = cracks(7 + i, starts)
        rgba(folder, f"crack{i}", np.array((0.1, 0.095, 0.085)), np.clip(line, 0, 1) * 0.85 * np.clip(edge * 2, 0, 1))
    blot = smooth(1.0 - dist + noise(301, 7, 2.6) * 0.13, 0.3, 0.62)
    spots = smooth(noise(302, 26), 2.0, 2.5) * smooth(1 - dist, 0.03, 0.2)
    rgba(folder, "oil", np.array((0.06, 0.055, 0.05)), np.clip(blot * (0.5 + 0.3 * cloud(303, 5)) + spots * 0.5, 0, 0.8) * edge)
    streak = np.clip(noise(304, 60, aspect=(1, 22)) * 0.4 + noise(305, 14, aspect=(1, 12)) * 0.35, 0, 1)
    fade = (1 - yy) ** 1.4 * np.clip(np.minimum(xx, 1 - xx) * 7, 0, 1)
    rgba(folder, "leak", np.array((0.2, 0.165, 0.12)), streak * fade * 0.62)
    rise = np.clip(noise(306, 24, 2.2) * 0.16 + (yy - 0.45) * 1.7, 0, 1) ** 1.3
    rgba(folder, "splash", np.array((0.24, 0.21, 0.155)), rise * 0.7 * np.clip(np.minimum(xx, 1 - xx) * 7, 0, 1))
    dirt = smooth(noise(307, 5, 2.4) * 0.3 + 0.75 - dist, 0.05, 0.75) * (0.62 + 0.38 * smooth(noise(308, 60), -0.5, 1))
    rgba(folder, "dirt", np.array((0.27, 0.23, 0.17)), dirt * 0.62)
    worn = smooth(noise(309, 60, 2.0), -1.35, -0.75) * smooth(noise(310, 200), -1.9, -1.1)
    rgba(folder, "line", np.array((0.8, 0.79, 0.75)), worn * 0.86)
    rgba(folder, "yellow", np.array((0.76, 0.58, 0.16)), worn * 0.86)
    skid = np.zeros((n, n))
    for c in (0.3, 0.7):
        w = c + 0.03 * np.sin(yy * 3.2)
        skid += smooth(0.065 - np.abs(xx - w), 0, 0.02) * (0.65 + 0.35 * np.sin((xx - w) * 420))
    rgba(folder, "skid", np.array((0.05, 0.05, 0.05)), skid * (0.5 + 0.2 * noise(311, 20, aspect=(1, 5))) * np.clip(np.minimum(yy, 1 - yy) * 4, 0, 1) * 0.7)
    r = np.random.default_rng(312)
    im = Image.new("RGBA", (n * 2, n * 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for _ in range(330):
        rad, a = abs(r.normal(0, 0.42)), r.uniform(0, 6.3)
        if rad > 0.96:
            continue
        x, y, t, s = n + n * rad * math.cos(a), n + n * rad * math.sin(a), r.uniform(0, 6.3), r.uniform(15, 30)
        c = [(150, 112, 48), (118, 78, 38), (92, 64, 36), (168, 138, 62)][r.integers(4)]
        pts = [(x + s * math.cos(q) * math.cos(t) - s * 0.5 * math.sin(q) * math.sin(t), y + s * math.cos(q) * math.sin(t) + s * 0.5 * math.sin(q) * math.cos(t)) for q in np.linspace(0, 6.28, 10)]
        d.polygon(pts, fill=c + (255,))
        d.line([(x - s * math.cos(t), y - s * math.sin(t)), (x + s * math.cos(t), y + s * math.sin(t))], fill=tuple(int(v * 0.7) for v in c) + (255,), width=3)
    im.resize((n, n), Image.LANCZOS).save(folder / "leaves.png")


def spread(im):
    """Fills the clear pixels with nearby leaf colour, so edges never look white."""
    a = np.asarray(im).astype(float) / 255
    rgb, al = a[..., :3] * a[..., 3:], a[..., 3]
    out, w = rgb.copy(), al.copy()
    from scipy import ndimage
    for s in (2, 6, 20, 60):
        g = np.dstack([ndimage.gaussian_filter(rgb[..., k], s) for k in range(3)])
        gw = ndimage.gaussian_filter(al, s)
        need = np.clip(1 - w, 0, 1)[..., None]
        out += need * g / np.maximum(gw, 1e-4)[..., None] * (gw > 1e-3)[..., None]
        w = np.maximum(w, (gw > 1e-3) * 1.0)
    return Image.fromarray(np.clip(np.dstack([out, al]) * 255, 0, 255).astype(np.uint8), "RGBA")


def leaves(folder):
    folder.mkdir(parents=True, exist_ok=True)
    S = 2048

    def shade(c, k):
        return tuple(int(np.clip(v * k, 0, 255)) for v in c) + (255,)

    # Spruce bough: a stem with side twigs, each covered in needles. Stem at the bottom.
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    r = np.random.default_rng(401)
    def twig(x, y, a, length, width):
        steps = int(length / 7)
        curl = r.normal(0, 0.004)
        pts = []
        for i in range(steps):
            pts.append((x, y, a))
            x, y, a = x + 7 * math.cos(a), y + 7 * math.sin(a), a + curl
        d.line([p[:2] for p in pts], fill=(74, 54, 38, 255), width=width)
        for layer in range(2):
            for i, (px, py, pa) in enumerate(pts):
                t = i / max(1, steps)
                for side in (-1, 1):
                    for _ in range(2):
                        ang = pa + side * r.uniform(0.4, 1.0) * (1 - 0.4 * t)
                        ln = r.uniform(30, 52) * (1 - 0.35 * t)
                        base = (72, 90, 56) if t < 0.75 else (100, 118, 68)
                        d.line([(px, py), (px + ln * math.cos(ang), py + ln * math.sin(ang))], fill=shade(base, r.uniform(0.5, 1.0) + 0.22 * layer), width=4)
    up = -math.pi / 2
    for i in range(26):
        t = i / 26
        y = S * (0.97 - 0.86 * t)
        reach = S * 0.47 * math.sin(math.pi * min(1, (t * 0.86 + 0.18))) ** 0.8 * (1 - 0.45 * t)
        for side in (-1, 1):
            twig(S / 2, y, up + side * r.uniform(0.85, 1.12), reach * r.uniform(0.78, 1.08), 6)
    twig(S / 2, S * 0.98, up, S * 0.93, 14)
    spread(im.resize((1024, 1024), Image.LANCZOS)).save(folder / "spruce.png")

    def leafy(name, seed, leaf, count, tints, stem, droop=0.0):
        im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        r = np.random.default_rng(seed)
        ends = []
        def branch(x, y, a, length, w):
            n = int(length / 16)
            for i in range(n):
                x2, y2 = x + 16 * math.cos(a), y + 16 * math.sin(a)
                d.line([(x, y), (x2, y2)], fill=stem + (255,), width=max(2, int(w)))
                x, y, a, w = x2, y2, a + r.normal(0, 0.09) + droop * math.cos(a) * 0.05, w * 0.985
                if i > n * 0.12:
                    ends.append((x, y, a))
                if r.random() < 0.16 and length > 260:
                    branch(x, y, a + r.choice([-1, 1]) * r.uniform(0.4, 0.95), length * r.uniform(0.35, 0.6), w * 0.6)
        branch(S / 2, S * 0.99, up, S * 0.8, 15)
        for a in (-0.62, 0.62, -0.32, 0.32):
            branch(S / 2, S * r.uniform(0.7, 0.93), up + a, S * 0.62, 10)
        for k in range(count):
            x, y, a = ends[r.integers(len(ends))]
            t = a + r.choice([-1, 1]) * r.uniform(0.3, 1.5)
            s = leaf * r.uniform(0.65, 1.2)
            x, y = x + s * 0.8 * math.cos(t), y + s * 0.8 * math.sin(t)
            # Keep the outline ragged and round, never a square of leaves.
            if math.hypot(x / S - 0.5, y / S - 0.48) > 0.47 + 0.05 * math.sin(7 * math.atan2(y - S / 2, x - S / 2)):
                continue
            c = tints[r.integers(len(tints))]
            k = r.uniform(0.6, 1.12)
            pts = []
            for q in np.linspace(0, 2 * math.pi, 14):
                u, v = math.cos(q), math.sin(q) * 0.62 * (1 - 0.35 * math.cos(q))
                pts.append((x + s * (u * math.cos(t) - v * math.sin(t)), y + s * (u * math.sin(t) + v * math.cos(t))))
            d.polygon(pts, fill=shade(c, k))
            d.polygon(pts[:8], fill=shade(c, k * 1.14))
            d.line([pts[0], pts[7]], fill=shade(c, k * 0.72), width=3)
        spread(im.resize((1024, 1024), Image.LANCZOS)).save(folder / f"{name}.png")

    leafy("birch", 411, 27, 2300, [(126, 128, 48), (158, 142, 50), (104, 116, 48), (178, 146, 52)], (66, 48, 40), 0.5)
    leafy("shrub", 421, 32, 2000, [(76, 94, 48), (92, 108, 52), (104, 104, 52), (66, 84, 46)], (72, 56, 42))

    # Tall autumn grass: a strip of blades growing from the bottom edge.
    for name, seed, count, tints, tall in (
        ("grass", 431, 230, [(84, 98, 50), (112, 112, 64), (74, 90, 46), (138, 128, 84), (96, 102, 56)], 0.95),
        ("weed", 441, 80, [(86, 104, 52), (100, 114, 58), (120, 116, 62)], 0.75),
    ):
        im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        r = np.random.default_rng(seed)
        for k in range(count):
            x = S * (0.5 + 0.46 * r.uniform(-1, 1))
            h = S * tall * r.uniform(0.4, 1.0) * (1 - 0.45 * abs(x / S - 0.5) * 2)
            lean, w = r.normal(0, 0.24) * h, r.uniform(9, 19)
            c, lit = tints[r.integers(len(tints))], 0.72 + 0.5 * k / count
            pts = [(x + lean * t**2.1, S - h * (t - 0.12 * abs(lean) / h * t**3), t) for t in np.linspace(0, 1, 16)]
            for (x0, y0, t0), (x1, y1, t1) in zip(pts, pts[1:]):
                w0, w1 = w * (1 - t0**1.6), w * (1 - t1**1.6)
                col = shade(c, lit * (0.62 + 0.55 * t0))
                d.polygon([(x0 - w0, y0), (x0 + w0, y0), (x1 + w1, y1), (x1 - w1, y1)], fill=col)
                d.polygon([(x0, y0), (x0 + w0, y0), (x1 + w1, y1), (x1, y1)], fill=shade(col[:3], 0.84))
            if name == "grass" and r.random() < 0.3:
                hx, hy = pts[-1][:2]
                for j in range(26):
                    q = r.uniform(-1, 1)
                    d.ellipse([hx + q * 9 - 5, hy - 40 + j * 5, hx + q * 9 + 5, hy - 26 + j * 5], fill=shade((168, 146, 98), r.uniform(0.7, 1.1)))
        spread(im.resize((1024, 1024), Image.LANCZOS)).save(folder / f"{name}.png")


def netting(folder):
    """The wire netting, 0.62 stud diamonds; one picture covers one stud square."""
    n = 512
    im = Image.new("RGBA", (n, n), (255, 255, 255, 0))
    d = ImageDraw.Draw(im)
    for i in range(-n, 2 * n, n // 2):
        d.line([(i, 0), (i + n, n)], fill=(255, 255, 255, 255), width=26)
        d.line([(i + n, 0), (i, n)], fill=(255, 255, 255, 255), width=26)
    im.save(folder / "netting.png")


if __name__ == "__main__":
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    sheet(out)
    signs(out)
    netting(out)
    overlays(out / "overlays")
    leaves(out / "leaves")
