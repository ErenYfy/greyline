"""Draws floor plans of the planned map from tools/map/layout.luau's output.

    python tools/map/floorplan.py <out folder> [zone ...]

Each floor is a cut at one height: walls and tall things the cut goes through are
dark, low things are lighter, window sills are blue.
"""

import json
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"

# Per zone: the heights to cut at, and names to write on the plan (x, z, text, floor).
ZONES = {
    "Factory": {
        "cuts": [("Ground floor", 6.2), ("Upper floor", 22.3)],
        "names": [
            (-110, -690, "REACTION HALL", 0), (0, -650, "PACKING HALL", 0), (180, -748, "LABORATORY", 0),
            (180, -520, "MACHINE HALL", 0), (-130, -486, "CANTEEN + CHANGING", 0), (25, -520, "BOILERS", 0),
            (-207, -690, "CONTROL ROOM", 1), (180, -790, "COLD LAB (key)", 1), (238, -600, "THE FOREMAN", 1),
            (-130, -486, "OFFICES", 1), (180, -510, "GALLERY", 1),
        ],
    },
    "Rail yard": {
        "cuts": [("Ground floor", 7.4), ("Upper floor", 19.0)],
        "names": [
            (540, -380, "GOODS DEPOT", 0), (800, -380, "COLD STORE", 0), (536, -100, "BIG WAREHOUSE", 0),
            (780, -170, "ENGINE SHED", 0), (780, -25, "PARCEL SORTING", 0), (964, -286, "RAIL TUNNEL", 0),
            (640, -210, "SIGNAL BOX", 0), (640, -210, "YARD OFFICE (key)", 1),
        ],
    },
    "Town centre": {
        "cuts": [("Ground floor", 6.2), ("First floor", 20.0), ("Second floor", 32.5)],
        "names": [
            (-85, -48, "PHARMACY", 0), (-85, 126, "GROCER", 0), (90, -48, "TOWN HALL", 0), (-85, 184, "HOTEL", 0),
            (85, 184, "HARDWARE", 0), (95, 367, "POLICE STATION", 0), (-85, 387, "CAFE + LAUNDRETTE", 0),
            (190, -106, "WATER TOWER", 0), (-85, -48, "DOCTOR", 1), (-85, 126, "FLATS", 1), (90, -48, "ARCHIVE (key)", 1),
            (-85, 184, "HOTEL ROOMS", 1), (95, 367, "ARMORY", 1), (-85, 387, "FLATS", 1), (-85, 184, "HOTEL ROOMS", 2),
        ],
    },
    "Apartment blocks": {
        "cuts": [("Ground floor", 6.2), ("First floor", 18.2), ("Second floor", 30.2), ("Third floor", 42.2)],
        "names": [
            (-500, 230, "BLOCK A", 0), (-500, 330, "BLOCK B", 0), (-500, 440, "BLOCK C", 0), (-310, 335, "BLOCK D", 0),
            (-500, 320, "3B (key)", 2),
        ],
    },
    "Docks": {
        "cuts": [("Ground floor", 6.2)],
        "names": [
            (-430, 512, "FISH HALL", 0), (-350, 612, "BOAT SHED", 0), (-266, 612, "CAGE (key)", 0),
            (-420, 730, "BARGE CROSSING", 0), (-290, 770, "BARGE LANDING", 0),
        ],
    },
    "Canal bridge": {"cuts": [("Bridge", 3.0), ("Ledge under the bridge", -3.4)], "names": []},
    "East bridge": {"cuts": [("Bridge", 3.0)], "names": []},
    "Sawmill": {
        "cuts": [("Ground floor", 6.2)],
        "names": [(-545, -640, "SAW HALL", 0), (-417, -656, "TOOL SHED (key)", 0), (-500, -475, "LOG YARD", 0)],
    },
    "Radio hill": {"cuts": [("Hilltop", 36.0)], "names": [(-848, -44, "RADIO HUT", 0)]},
    "South checkpoint": {"cuts": [("Ground", 6.2)], "names": [(838, 795, "GUARD HOUSE", 0)]},
}

LOOT = {
    "shelf": (222, 190, 90), "kitchen": (222, 150, 70), "medical": (240, 90, 90), "medbox": (240, 60, 60),
    "tools": (120, 170, 220), "clothes": (180, 140, 220), "weapon": (120, 220, 120), "gunbox": (60, 230, 90),
    "crate": (200, 160, 110), "safe": (255, 230, 60),
}


def corners(shape):
    _, _, x, _, z, turn, x0, _, z0, x1, _, z1 = shape[:12]
    c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
    return [(x + u * c + v * s, z - u * s + v * c) for u, v in ((x0, z0), (x1, z0), (x1, z1), (x0, z1))]


def draw_floor(area, others, cut, names, scale, title):
    b = area["bounds"]
    w, h = int((b["x1"] - b["x0"]) * scale), int((b["z1"] - b["z0"]) * scale)
    img = Image.new("RGB", (w, h), (58, 62, 52))
    d = ImageDraw.Draw(img)

    def at(p):
        return ((p[0] - b["x0"]) * scale, (p[1] - b["z0"]) * scale)

    shapes = [s for a in others for s in a["shapes"]] + area["shapes"]
    floors, low, tall = [], [], []
    for s in shapes:
        x, z, reach = s[2], s[4], math.hypot(max(-s[6], s[9]), max(-s[8], s[11]))
        if not (b["x0"] - reach < x < b["x1"] + reach and b["z0"] - reach < z < b["z1"] + reach):
            continue
        bottom, top = s[3] + s[7], s[3] + s[10]
        if s[12] > 0.2 and top > cut:
            low.append((top, s, (120, 200, 210)))
        elif bottom <= cut <= top:
            tall.append((top, s))
        elif cut - 10 < top <= cut:
            slab = s[0] == "box" and s[10] - s[7] < 1.3 and min(s[9] - s[6], s[11] - s[8]) > 1.4
            if slab or s[0] == "box" and s[9] - s[6] > 6 and s[11] - s[8] > 6:
                floors.append((top, s))
            else:
                low.append((top, s, None))
        elif top <= cut - 10:
            floors.append((top - 100, s))
    for top, s, tint in sorted([(t, s, "floor") for t, s in floors] + low, key=lambda f: f[0]):
        if tint == "floor":
            road = s[1] == "asphalt"
            shade = (74, 76, 78) if road else (44, 46, 48) if top < cut - 50 else (112, 110, 104)
            d.polygon([at(p) for p in corners(s)], fill=shade)
            continue
        sill = s[0] == "box" and s[10] - s[7] < 3.4 and min(s[9] - s[6], s[11] - s[8]) < 1.2
        stair = s[0] == "box" and min(s[9] - s[6], s[11] - s[8]) < 1.4
        fill = tint or ((130, 190, 230) if sill else (150, 146, 136) if stair else (164, 136, 96))
        d.polygon([at(p) for p in corners(s)], fill=fill, outline=None if sill else (60, 56, 50))
    for _, s in tall:
        fill = (22, 22, 24) if s[0] == "box" else (128, 96, 66)
        d.polygon([at(p) for p in corners(s)], fill=fill, outline=(20, 20, 20))
    small = ImageFont.truetype(FONT, 11)
    r = max(3, scale * 1.2)
    for m in area["marks"]:
        x, y, z = m["at"]
        if not cut - 9.5 < y < cut + 5:
            continue
        px, pz = at((x, z))
        tag, about = m["tag"], m["attributes"]
        if tag == "LootPoint":
            d.ellipse([px - r, pz - r, px + r, pz + r], fill=LOOT[about["Kind"]], outline=(0, 0, 0))
        elif tag == "EnemyPatrol":
            d.ellipse([px - 2, pz - 2, px + 2, pz + 2], fill=(255, 80, 80))
        elif tag == "EnemySpawn":
            boss = about.get("Kind") == "foreman"
            k = 9 if boss else 6
            d.polygon([(px, pz - k), (px - k, pz + k), (px + k, pz + k)], fill=(230, 20, 20), outline=(255, 255, 255))
        elif tag in ("QuestSpot", "LockedDoor"):
            text, fill = ("?", (90, 160, 255)) if tag == "QuestSpot" else ("K", (255, 170, 0))
            d.rectangle([px - 7, pz - 7, px + 7, pz + 7], fill=fill, outline=(0, 0, 0))
            d.text((px, pz), text, font=small, fill=(0, 0, 0), anchor="mm")
    font = ImageFont.truetype(FONT, 13)
    for x, z, text in names:
        px, pz = at((x, z))
        box = d.textbbox((px, pz), text, font=font, anchor="mm")
        d.rectangle([box[0] - 4, box[1] - 3, box[2] + 4, box[3] + 3], fill=(12, 12, 12))
        d.text((px, pz), text, font=font, fill=(240, 236, 220), anchor="mm")
    head = Image.new("RGB", (w, h + 34), (14, 14, 14))
    head.paste(img, (0, 34))
    ImageDraw.Draw(head).text((10, 8), title, font=ImageFont.truetype(FONT, 17), fill=(240, 236, 220))
    return head


def overview(data, scale=1.0):
    size = int(2000 * scale)
    img = Image.new("RGB", (size, size))
    px = img.load()
    rows = data["ground"]
    n = len(rows)
    for j in range(size):
        for i in range(size):
            h = rows[min(int(j / size * (n - 1)), n - 1)][min(int(i / size * (n - 1)), n - 1)]
            if h < -9:
                px[i, j] = (44, 70, 86)
            else:
                t = max(-4, min(h, 44))
                px[i, j] = (int(60 + t * 1.3), int(66 + t * 1.3), int(50 + t))
    d = ImageDraw.Draw(img)

    def at(p):
        return ((p[0] + 1000) * scale, (p[1] + 1000) * scale)

    order = {"between": 0, "finished": 1, "planned": 2}
    for area in sorted(data["areas"], key=lambda a: order[a["stage"]]):
        for s in sorted(area["shapes"], key=lambda s: s[3] + s[10]):
            if any(k in s[1] for k in ("spruce", "birch", "shrub", "leaf", "grass")):
                x, z = at((s[2], s[4]))
                k = (5 if "tall" in s[1] else 3) * scale
                d.ellipse([x - k, z - k, x + k, z + k], fill=(34, 56, 34) if "birch" not in s[1] else (62, 78, 38))
                continue
            top = s[3] + s[10]
            if s[0] == "box":
                fill = (86, 88, 90) if s[1] == "asphalt" else (120, 104, 84) if s[1] == "gravel" else None
                fill = fill or ((104, 102, 96) if top < 1 else (150, 146, 138))
            else:
                fill = (168, 132, 88)
            d.polygon([at(p) for p in corners(s)], fill=fill)
    for area in data["areas"]:
        for m in area["marks"]:
            x, z = at((m["at"][0], m["at"][2]))
            if m["tag"] == "EnemySpawn":
                d.polygon([(x, z - 6), (x - 6, z + 5), (x + 6, z + 5)], fill=(230, 30, 30), outline=(255, 255, 255))
            elif m["tag"] == "QuestSpot":
                d.rectangle([x - 5, z - 5, x + 5, z + 5], fill=(90, 160, 255), outline=(0, 0, 0))
    big = ImageFont.truetype(FONT, 20)
    for m in data["edges"]:
        x, z = at((m["at"][0], m["at"][2]))
        if m["tag"] == "PlayerSpawn":
            d.polygon([(x, z - 13), (x - 11, z + 9), (x + 11, z + 9)], fill=(90, 190, 255), outline=(0, 0, 0))
        else:
            d.rectangle([x - 13, z - 13, x + 13, z + 13], fill=(80, 220, 120), outline=(0, 0, 0))
            d.text((x, z), "X", font=big, fill=(0, 0, 0), anchor="mm")
    for area in data["areas"]:
        if area["stage"] == "between":
            continue
        b = area["bounds"]
        x, z = at(((b["x0"] + b["x1"]) / 2 - 90, b["z0"]))
        text = area["zone"].upper()
        box = d.textbbox((x, z), text, font=big, anchor="mm")
        d.rectangle([box[0] - 6, box[1] - 4, box[2] + 6, box[3] + 4], fill=(12, 12, 12))
        d.text((x, z), text, font=big, fill=(240, 236, 220), anchor="mm")
    return img


def main():
    folder = Path(sys.argv[1])
    data = json.loads((folder / "layout.json").read_text())
    wanted = sys.argv[2:]
    if not wanted or "map" in wanted:
        overview(data).save(folder / "plan-map.png")
    between = [a for a in data["areas"] if a["zone"] == "Roads"]
    for area in data["areas"]:
        zone = area["zone"]
        if zone not in ZONES or wanted and zone not in wanted:
            continue
        b = area["bounds"]
        scale = min(1500 / (b["x1"] - b["x0"]), 1100 / (b["z1"] - b["z0"]), 5)
        for i, (floor, cut) in enumerate(ZONES[zone]["cuts"]):
            names = [n[:3] for n in ZONES[zone]["names"] if n[3] == i]
            img = draw_floor(area, between, cut, names, scale, f"{zone}: {floor}")
            img.save(folder / f"plan-{zone.lower().replace(' ', '-')}-{i + 1}.png")


main()
