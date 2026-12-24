"""Draws what tells Halvard's story on one sheet: boards at the roadside, posters,
handwritten notes and words painted on walls. The story is the one in the traders'
quests (shared/Progress/QuestList). Every name is made up.

    python tools/map/labels_story.py <out folder>

Writes stories.png with stories.json (where each picture sits, as in labels.py).
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

from labels import CREAM, INK, Sheet, text
from labels_rail import BLUE, RED, WHITE, YELLOW, words

ARMY, SAND, PAPER, PEN = (74, 82, 58), (206, 196, 164), (224, 218, 198), (38, 48, 84)
BOLD, PLAIN = "Inter-ExtraBold", "Inter-Medium"


def board(w, h, ground, lines, rim=None):
    im = words(w, h, ground, lines)
    if rim:
        ImageDraw.Draw(im).rectangle([7, 7, w - 8, h - 8], outline=rim, width=5)
    return im


def by_hand(im, lines, ink, size, x, y, step, seed, face=PLAIN, lean=3.0):
    """Letters set one by one, none quite straight, so it looks written and not printed."""
    r = np.random.default_rng(seed)
    for row, line in enumerate(lines):
        at, base = x + r.uniform(-4, 6), y + row * step
        for letter in line:
            box = int(size * 1.6)
            tile = Image.new("L", (box, box), 0)
            text(ImageDraw.Draw(tile), (box / 2, box / 2), letter, size * r.uniform(0.93, 1.07), 255, face)
            wide = ImageDraw.Draw(tile).textlength(letter) if letter == " " else tile.getbbox()
            tile = tile.rotate(r.normal(0, lean), Image.BICUBIC)
            if letter != " ":
                im.paste(ink, (int(at - wide[0]), int(base - box / 2 + r.normal(0, size * 0.03))), tile)
                at += wide[2] - wide[0] + size * 0.09
            else:
                at += size * 0.34
    return im


def graffiti(lines, ink, size, w, h, seed):
    im = Image.new("RGB", (w, h), ink)
    mask = Image.new("RGB", (w, h), 0)
    by_hand(mask, lines, (255, 255, 255), size, 24, size * 0.72, size * 1.05, seed, BOLD, 4)
    alpha = np.asarray(mask.convert("L"), float)
    r = np.random.default_rng(seed)
    d = Image.new("L", (w, h), 0)
    pen = ImageDraw.Draw(d)  # paint that ran down before it dried
    for _ in range(w // 45):
        x = int(r.uniform(20, w - 20))
        ys = np.nonzero(alpha[:, x] > 128)[0]
        if len(ys):
            pen.line([x, ys[-1] - 4, x, ys[-1] + r.uniform(size * 0.1, size * 0.45)], fill=230, width=int(r.integers(3, 6)))
    im.putalpha(Image.fromarray(np.maximum(alpha, np.asarray(d)).astype("uint8")))
    return im


def poster(ground, ink, lines, w=300, h=420, art=None):
    im = Image.new("RGB", (w, h), ground)
    if art:
        art(ImageDraw.Draw(im), w, h)
    for t, y, size, *more in lines:
        text(ImageDraw.Draw(im), (w / 2, h * y), t, size, more[0] if more else ink, BOLD if size > 21 else PLAIN)
    return im


def burial():
    im = board(760, 360, SAND, [("HALVARD DISTRICT", 0.5, 0.15, 44, INK), ("TEMPORARY BURIAL GROUND", 0.5, 0.31, 44, INK), ("31 PERSONS", 0.6, 0.6, 92, INK), ("NO FLOWERS.  NO VISITS.", 0.5, 0.87, 30, INK)], INK)
    d = ImageDraw.Draw(im)
    d.line([196, 236, 308, 196], fill=RED, width=16)
    d.line([198, 198, 304, 238], fill=RED, width=16)
    return by_hand(im, ["212"], RED, 96, 16, 226, 0, 4, BOLD, 6)


def note(lines, seed, w=340, h=420, size=27):
    im = Image.new("RGB", (w, h), PAPER)
    d = ImageDraw.Draw(im)
    for y in range(52, h - 10, 36):
        d.line([0, y, w, y], fill=(188, 194, 200), width=1)
    d.line([34, 0, 34, h], fill=(214, 150, 146), width=2)
    return by_hand(im, lines, PEN, size, 44, 38, 36, seed)


def missing():
    im = Image.new("RGB", (420, 420), PAPER)
    d = ImageDraw.Draw(im)
    text(d, (210, 34), "HAVE YOU SEEN THEM?", 34, RED, BOLD)
    r = np.random.default_rng(5)
    for i, name in enumerate(("LISE, 34", "TOMAS, 9", "KARIN, 61", "ERIK, 40", "ANNA, 6", "JON, 28")):
        x, y = 22 + i % 3 * 130, 66 + i // 3 * 164
        tone, k = int(r.uniform(120, 160)), r.uniform(0.7, 1.1)
        d.rectangle([x, y, x + 116, y + 122], fill=(tone, tone - 4, tone - 12))
        d.ellipse([x + 36, y + 22, x + 80, y + 74], fill=(214, 204, 190))
        d.pieslice([x + 34, y + 16, x + 82, y + 62], 180, 360, fill=tuple(int(v * k) for v in ((96, 70, 50), (60, 48, 40), (150, 120, 80))[i % 3]))
        d.pieslice([x + 14, y + 78, x + 102, y + 170], 180, 360, fill=tuple(int(v) for v in r.integers(60, 130, 3)))
        d.rectangle([x, y + 122, x + 116, y + 172], fill=PAPER)
        text(d, (x + 58, y + 138), name, 20, INK, BOLD)
    text(d, (210, 402), "LAST SEEN AT THE NORTH HALT, 3:50", 17, INK, BOLD)
    return im


def horn(d, w, h):
    d.rectangle([0, 0, w, 74], fill=RED)
    d.polygon([(110, 142), (190, 104), (190, 196), (110, 158)], fill=INK)
    d.rectangle([92, 138, 112, 162], fill=INK)
    for k in (0, 1, 2):
        d.arc([176 + k * 14, 110 - k * 10, 226 + k * 14, 190 + k * 10], -50, 50, fill=RED, width=6)


def chimney(d, w, h):
    d.rectangle([0, 210, w, h], fill=(36, 74, 62))
    d.rectangle([40, 150, 260, 210], fill=(228, 222, 200))
    d.rectangle([196, 50, 218, 210], fill=(228, 222, 200))
    d.ellipse([54, 40, 110, 96], fill=(244, 206, 96))
    for x in range(52, 250, 30):
        d.rectangle([x, 168, x + 16, 186], fill=(36, 74, 62))


def sun(d, w, h):
    for k in range(9):
        d.polygon([(150, 236), (150 + 400 * np.cos(np.pi + k * np.pi / 9), 236 + 400 * np.sin(np.pi + k * np.pi / 9)), (150 + 400 * np.cos(np.pi + (k + 0.5) * np.pi / 9), 236 + 400 * np.sin(np.pi + (k + 0.5) * np.pi / 9))], fill=(236, 198, 96))
    d.rectangle([0, 236, w, h], fill=(34, 58, 92))
    d.polygon([(60, 236), (60, 176), (100, 146), (140, 176), (140, 116), (160, 84), (180, 116), (180, 190), (244, 190), (244, 236)], fill=(34, 58, 92))


def sheet(folder):
    s = Sheet()
    s.im = s.im.convert("RGBA")
    waiting = {}
    put = waiting.__setitem__

    def big(name, im):  # boards and painted words are large in the world but simple
        put(name, im.resize((int(im.width * 0.66), int(im.height * 0.66)), Image.LANCZOS))

    # Boards.
    big("burial", burial())
    big("closed_road", board(760, 360, WHITE, [("ROAD CLOSED", 0.5, 0.22, 88, RED), ("STAY IN YOUR HOMES.  THERE IS NO DANGER.", 0.5, 0.5, 31, INK), ("YOU WILL BE WARNED BY SIREN.", 0.5, 0.67, 40, INK), ("KESTNER WORKS  AND  TOWN COUNCIL", 0.5, 0.88, 24, INK)], RED))
    big("halt_name", board(900, 150, BLUE, [("HALVARD NORTH", 0.5, 0.5, 92, WHITE)], WHITE))
    big("special", board(520, 360, YELLOW, [("SPECIAL TRAIN", 0.5, 0.16, 56, INK), ("3:50", 0.5, 0.43, 120, INK), ("NO BOARDING", 0.5, 0.7, 60, RED), ("BY ORDER OF THE MAYOR", 0.5, 0.88, 28, INK)], INK))
    big("sold", board(520, 360, WHITE, [("SOLD", 0.5, 0.3, 150, RED), ("ALL LAND SOUTH OF THIS SIGN", 0.5, 0.6, 28, INK), ("KESTNER CHEMICAL WORKS", 0.5, 0.74, 32, (36, 74, 62)), ("SIGNED FOR THE TOWN: THE MAYOR", 0.5, 0.88, 21, INK)]))
    big("dump", board(520, 260, YELLOW, [("KEEP OUT", 0.5, 0.25, 84, INK), ("PROPERTY OF THE WORKS", 0.5, 0.56, 32, INK), ("DO NOT DIG.  DO NOT DRINK.", 0.5, 0.8, 32, RED)], INK))
    big("reception", board(760, 260, ARMY, [("RECEPTION CAMP 2", 0.5, 0.24, 72, CREAM), ("ONE BAG EACH.  HAVE YOUR PAPERS READY.", 0.5, 0.56, 30, CREAM), ("TRANSPORT LEAVES WHEN THE ROAD IS OPEN", 0.5, 0.8, 27, CREAM)], CREAM))
    big("line", board(520, 260, ARMY, [("SOUTH LINE", 0.5, 0.25, 72, CREAM), ("NOBODY GOES OUT", 0.5, 0.58, 44, CREAM), ("SHOTS WITHOUT WARNING", 0.5, 0.82, 32, YELLOW)], CREAM))
    big("club", board(620, 170, (70, 48, 34), [("HALVARD HUNTING CLUB", 0.5, 0.36, 46, CREAM), ("MEMBERS ONLY    SINCE 1921", 0.5, 0.74, 25, CREAM)], CREAM))
    big("plots", board(620, 260, (52, 84, 58), [("ELM COURT GARDENS", 0.5, 0.24, 54, CREAM), ("PLOTS 1 TO 12", 0.5, 0.5, 34, CREAM), ("WATER FROM THE TANK ONLY", 0.5, 0.76, 28, CREAM)]))
    big("soil", board(520, 200, WHITE, [("DO NOT EAT", 0.5, 0.32, 78, RED), ("SOIL TESTED.  RESULTS WITH THE WORKS.", 0.5, 0.74, 22, INK)], RED))
    big("siren", board(420, 240, YELLOW, [("SIREN  No 1", 0.5, 0.2, 56, INK), ("TEST: FIRST MONDAY, 12 NOON", 0.5, 0.5, 24, INK), ("KEEPER: E. BRANDT", 0.5, 0.68, 27, INK), ("DO NOT TOUCH THE WIRE", 0.5, 0.87, 24, RED)], INK))
    # Posters.
    put("drill", poster(CREAM, INK, [("WHEN THE SIREN SOUNDS", 0.09, 22, CREAM), ("1  CLOSE EVERY WINDOW", 0.56, 20), ("2  WET CLOTHS UNDER THE DOORS", 0.65, 16), ("3  GO TO THE TOP FLOOR", 0.74, 20), ("4  WAIT FOR THE SECOND SIREN", 0.83, 17), ("HALVARD CIVIL DEFENCE", 0.94, 15)], art=horn))
    put("clean", poster((150, 194, 196), CREAM, [("CLEAN WORK.", 0.6, 38), ("SAFE TOWN.", 0.71, 38), ("KESTNER CHEMICAL WORKS", 0.86, 20), ("400 JOBS IN HALVARD", 0.93, 17)], art=chimney))
    put("mayor", poster((246, 224, 158), CREAM, [("I STAY WITH", 0.65, 38), ("HALVARD", 0.76, 50), ("YOUR MAYOR", 0.9, 24)], art=sun))
    put("curfew", poster(WHITE, INK, [("CURFEW", 0.13, 64, RED), ("DUSK TO DAWN", 0.28, 32), ("Lights out. Doors shut.", 0.44, 21), ("Do not gather. Do not ask at the", 0.53, 17), ("works. Do not use the radio.", 0.6, 17), ("THIRTY-ONE PERSONS DIED.", 0.74, 19), ("Any other number is a rumour.", 0.81, 18), ("THE ARMY COMMAND", 0.93, 20)]))
    put("missing", missing())
    # Notes.
    put("log", note(["Night shift, E.B.", "3:40 pulled it.", "No sound.", "Wire is cut.", "Clean. Pliers.", "4:10 fixed. Runs.", "Too late.", "Boys, go to the", "top floor. Papa"], 3))
    put("soup", note(["FORTY OF US", "and one pot.", "Bring cans, any.", "Knock twice.", "Ask for the", "doctor.", "", "Not after dark!"], 4, size=30))
    put("tally", note(["day 1    31", "day 2    58", "day 3    47", "day 4    49", "day 5    27", "= 212", "They told me to", "write 31."], 6, size=31))
    put("watch", note(["He looked at his", "watch, then he", "locked the gate.", "I asked why.", "He said: go home,", "it is only a test."], 8, size=29))
    put("boat", note(["Tuesday night.", "One passenger,", "two big cases.", "Paid double.", "Wore the chain", "under his coat."], 9, size=30))
    # Painted on walls.
    for i, (name, lines, ink, size, w, h) in enumerate((
        ("g_count", ["212", "NOT 31"], (196, 44, 34), 150, 660, 360),
        ("g_time", ["3:40"], (232, 230, 222), 210, 560, 290),
        ("g_who", ["WHO KNEW?"], (232, 230, 222), 130, 900, 190),
        ("g_boat", ["HE LEFT BY BOAT"], (34, 34, 36), 100, 1000, 160),
        ("g_train", ["EVERY SEAT", "WAS EMPTY"], (196, 44, 34), 110, 800, 270),
        ("g_here", ["WE ARE", "STILL HERE"], (232, 230, 222), 110, 780, 270),
        ("g_siren", ["NO SIREN"], (232, 190, 60), 130, 760, 190),
    )):
        big(name, graffiti(lines, ink, size, w, h, 20 + i))
    for name, im in sorted(waiting.items(), key=lambda e: -e[1].height):  # tall ones first wastes the least
        s.place(name, im)
    s.im.save(folder / "stories.png")
    (folder / "stories.json").write_text(json.dumps(s.at, indent=1))
    print("stories reach down to", s.y + s.row, "of", s.im.size[1])


if __name__ == "__main__":
    sheet(Path(sys.argv[1]))
