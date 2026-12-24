"""Draws the printed and painted things at the docks and the canal bridge on one
sheet: signs, boat names, depth marks. Every name on them is made up.

    python tools/map/labels_water.py <out folder>

Writes notices.png with notices.json (where each picture sits, as in labels.py).
"""
import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw

from labels import CREAM, INK, Sheet, text
from labels_rail import BLUE, RED, WHITE, YELLOW, paper, words

NAVY, CHALK, SLATE = (28, 46, 66), (206, 208, 200), (44, 52, 50)


def framed(im, ink, width=6):
    w, h = im.size
    ImageDraw.Draw(im).rectangle([width, width, w - width - 1, h - width - 1], outline=ink, width=width // 2 + 1)
    return im


def auction():
    """The blackboard in the fish hall with the last day's catch."""
    im = Image.new("RGB", (620, 400), SLATE)
    d = ImageDraw.Draw(im)
    text(d, (310, 40), "TODAY'S LANDINGS", 40, CHALK, "Inter-SemiBold")
    d.line([30, 72, 590, 72], fill=CHALK, width=3)
    rows = (("PERCH", "HV 31", "118 kg", "4.20"), ("PIKE", "HV 48", "64 kg", "3.80"), ("ZANDER", "HV 31", "92 kg", "6.50"), ("EEL", "HV 07", "23 kg", "9.10"), ("ROACH", "HV 48", "140 kg", "1.10"))
    for i, row in enumerate(rows):
        for x, t in zip((34, 230, 370, 520), row):
            text(d, (x, 108 + i * 46), t, 29, CHALK, "Inter-Medium", "lm")
    d.line([34, 246, 200, 252], fill=CHALK, width=4)
    text(d, (310, 362), "NO SALES UNTIL FURTHER NOTICE", 29, (222, 150, 120), "Inter-SemiBold")
    return im


def swimmer():
    im = Image.new("RGB", (220, 300), WHITE)
    d = ImageDraw.Draw(im)
    d.ellipse([20, 14, 200, 194], outline=RED, width=17)
    d.ellipse([122, 72, 148, 98], fill=INK)
    d.line([62, 112, 116, 96, 138, 118], fill=INK, width=13)
    for y in (128, 146):
        d.line([(48 + i * 12, y + (6 if i % 2 else 0)) for i in range(12)], fill=BLUE, width=6)
    d.line([48, 44, 172, 166], fill=RED, width=15)
    text(d, (110, 226), "DEEP WATER", 31, RED)
    text(d, (110, 264), "STEEP BANKS", 25, INK)
    return im


def depth():
    """Draught marks: read from the water up."""
    im = Image.new("RGBA", (90, 520), (*WHITE, 0))
    d = ImageDraw.Draw(im)
    for i in range(8):
        y = 486 - i * 62
        text(d, (30, y), str(i + 1), 44, (*WHITE, 255))
        d.rectangle([56, y - 3, 86, y + 3], fill=(*WHITE, 255))
    return im


def limit():
    im = Image.new("RGB", (200, 200), WHITE)
    d = ImageDraw.Draw(im)
    d.ellipse([6, 6, 194, 194], fill=RED)
    d.ellipse([28, 28, 172, 172], fill=WHITE)
    text(d, (100, 102), "24t", 62, INK)
    return im


def sheet(folder):
    s = Sheet()
    s.im = s.im.convert("RGBA")
    s.place("fish_hall", framed(words(1100, 170, NAVY, [("HALVARD  FISH  HALL", 0.5, 0.42, 92, CREAM), ("LANDINGS AND AUCTION DAILY FROM 5", 0.5, 0.82, 27, CREAM)]), CREAM))
    s.place("boat_yard", words(1100, 190, None, [("HALVARD BOATYARD", 0.5, 0.4, 108, WHITE), ("REPAIRS    WINTER STORAGE    ENGINES", 0.5, 0.85, 34, WHITE)]))
    s.place("dock_board", words(760, 170, NAVY, [("HALVARD  DOCKS", 0.05, 0.34, 68, WHITE, "lm"), ("ALL GOODS TO BE WEIGHED AND ENTERED", 0.05, 0.7, 25, WHITE, "lm"), ("HARBOUR MASTER  TEL 20 17", 0.05, 0.87, 22, WHITE, "lm")]))
    for name, title, no in (("astrid", "ASTRID", "HV 207"), ("marta", "MARTA", "HV 113"), ("tern", "TERN", "HV 31"), ("hedda", "HEDDA", "HV 48")):
        s.place(name, words(420, 150, None, [(title, 0.5, 0.36, 78, WHITE), (no, 0.5, 0.82, 34, WHITE)]))
    s.place("depth", depth())
    s.place("auction", auction())
    s.place("deep_water", swimmer())
    s.place("limit", limit())
    s.place("landing", words(520, 150, YELLOW, [("BARGE LANDING", 0.5, 0.32, 56, INK), ("ASK THE SKIPPER.  PAY ON BOARD.", 0.5, 0.74, 24, INK)]))
    s.place("cage", words(420, 200, RED, [("ENGINE STORE", 0.5, 0.3, 48, WHITE), ("KEEP THIS GATE LOCKED", 0.5, 0.62, 28, WHITE), ("KEY WITH THE YARD MASTER", 0.5, 0.82, 22, WHITE)]))
    s.place("hygiene", words(360, 220, WHITE, [("CLEAN BOOTS", 0.5, 0.2, 38, BLUE), ("CLEAN HANDS", 0.5, 0.42, 38, BLUE), ("CLEAN KNIVES", 0.5, 0.64, 38, BLUE), ("FISH HALL RULES", 0.5, 0.87, 20, INK)]))
    s.place("crane_no", words(300, 220, None, [("2", 0.5, 0.42, 170, WHITE), ("5 t  AT  9 m", 0.5, 0.92, 30, WHITE)]))
    s.place("box_mark", words(260, 60, None, [("HALVARD FISH", 0.5, 0.5, 32, WHITE)]))
    s.place("engine", words(220, 70, None, [("VOLDEN 25", 0.5, 0.5, 38, WHITE)]))
    s.place("ice", words(420, 120, None, [("FLAKE  ICE", 0.5, 0.5, 66, BLUE)]))
    s.place("plaque", framed(words(400, 200, (122, 100, 62), [("HALVARD BRIDGE", 0.5, 0.32, 40, (232, 216, 170)), ("OPENED 1934", 0.5, 0.66, 32, (232, 216, 170))]), (232, 216, 170)))
    s.place("halt", words(520, 200, WHITE, [("HALT", 0.5, 0.36, 100, RED), ("BRIDGE CLOSED.  TURN BACK.", 0.5, 0.82, 30, INK)]))
    for i in range(2):
        s.place(f"list{i}", paper(20 + i))
    s.im.save(folder / "notices.png")
    (folder / "notices.json").write_text(json.dumps(s.at, indent=1))
    print("notices reach down to", s.y + s.row, "of", s.im.size[1])


if __name__ == "__main__":
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    sheet(out)
