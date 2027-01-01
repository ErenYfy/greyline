"""Writes src/shared/Gunsmith/Data from the attachment list and the models' rig.json files.

    python -I tools/gunsmith_data.py <attachments folder> <items folder>

The list says which part has which connection. The models say where things sit.
tools/measure_parts.py measures what the points
don't say: run it first when there are new models. All of it lives outside this repo, with game_ids.json that gives every part its id in
the game. What the lists can't say (which part a gun leaves the factory with,
which slots must be filled) is in the tables below. Numbers such as weight and
recoil are written by hand in Gunsmith/Numbers and are never touched here.
"""
import json, os, re, sys, collections

LOADERS = {"r357", "vm91"}  # their "magazine" is a speedloader or clip, which never stays on the gun
LIST, ITEMS = sys.argv[1], sys.argv[2]
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "src/shared/Gunsmith/Data")
STUDS = 3.57
data = json.load(open(os.path.join(LIST, "attachments.json")))
ids = json.load(open(os.path.join(LIST, "game_ids.json")))
CLEAN, NAMES, CODES = ids["ids"], ids["names"], ids["codes"]
# How big every mesh is and where the rails run (tools/measure_parts.py).
MEASURED = json.load(open(os.path.join(LIST, "measured.json")))
missing = [p["id"] for p in data["parts"] if p["id"] not in CLEAN]
assert not missing, f"no game id for {missing}"


def code(c):
    return CLEAN.get(c) or CODES.get(c, c)


def rig(folder):
    path = os.path.join(ITEMS, folder, "rig.json")
    if not os.path.exists(path):
        return None
    found = json.load(open(path))
    found["points"] |= MENDED.get(folder.removesuffix("_v2"), {})
    return found


# Points a model lacks or has in the wrong place: the end of the bare barrel.
MENDED = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "mended_points.json")))


def studs(p):
    return [-p[1] * STUDS, p[2] * STUDS, -p[0] * STUDS]


# What a gun is: decides which sights make sense on it.
PISTOL = "p9 p9c k45p kp18 r357 hn57 c50 cs9 vm9 dw45p hn9 k9r tn75 vm9a".split()
MARKSMAN = "sr308 b338 vd54 hn308 vm91 dw308 bg50 hn20 hn300 dw28 ov50 ov762 vd98 b300 vd54k hn76".split()
GUNBRAND = dict(l.split(":") for l in """ar556:Vostrel Arms;sr308:Thornfield;vk74:Varnhold;vk47:Varnhold;t9:Draxen Werk;k45:Draxen Werk
p9:Kessmark;p9c:Tesk;m12:Harrowgate;b338:Halberg & Ness;pdw57:Halberg & Ness;vs9:Zarech;vd54:Varnhold;vs12:Varnhold;vp54:Varnhold;k45p:Brannoch
kp18:Tesk;r357:Corvel;hn57:Halberg & Ness;pp9:Zarech;dg556:Aldritz;dw308:Draxen Werk;hn308:Halberg & Ness;vm91:Varnhold;b20:Corvel;lmg556:Halberg & Ness
mr556:Orvenne;hn16:Halberg & Ness;dw36:Draxen Werk;tg55:Kessmark;dw7:Draxen Werk;vk74k:Varnhold;cm85:Pellbridge;va9:Zarech;bh9:Brannoch;vp20:Varnhold
sw20:Shirakawa;c50:Kingsford;cs9:Valdorno;vm9:Sarvetz;dw45p:Draxen Werk;hn76:Halberg & Ness;cs12:Castellan;bg50:Kingsford;kx556:Kessmark;dw556:Draxen Werk
hn20:Halberg & Ness;hn300:Corvel;dw28:Draxen Werk;hn9:Halberg & Ness;k9r:Kessmark;ov50:Delaure;ov762:Delaure;tn75:Tarnov;vd54k:Zarech;vd98:Varnhold
vm9a:Varnhold;b300:Halberg & Ness""".replace("\n", ";").split(";"))

# Parts that do another job than their list says.
KINDS = dict(
    mount_cant_45="offset", mount_offset_rail="offset", optic_mag_3x="magnifier",
    optic_mag_6x="magnifier", mount_swing="magbase", optic_nv_clip="clipon", mount_vk_leaf="leaf",
    irons_offset="irons", irons_fix_front="frontsight", hg_vm91_cut="stock", pg_m12_hook="stock", hg_meridian_ext="rail_ext", recv_meridian_long="rail_ext",
    ch_m12_shells="extra", ch_thorn_hammer="extra", sling_strap="sling",
)

# The slots a part brings: code in the list -> slot name, kinds, codes, roll in degrees, mounting points to try.
SIDE = ["RAIL", "SIDE"]
UNDER = ["BOTTOM", "RAIL", "SIDE"]
CHILD = {
    "TOP": [("top", ["tactical", "clipon", "offset"], SIDE, 0, ["Rail_top", "Slot_top", "Mount_optic"])],
    "BOTTOM": [("bottom", ["foregrip", "bipod", "tactical"], UNDER, 180, ["Mount_bottom", "Rail_bottom", "Mount_rail_bottom", "Slot_bottom"])],
    "LEFT": [("left", ["tactical"], SIDE, 90, ["Mount_left", "Rail_left", "Slot_left"])],
    "RIGHT": [("right", ["tactical"], SIDE, -90, ["Mount_right", "Rail_right", "Slot_right", "Mount_tactical"])],
    "SIDE": [("side", ["tactical"], SIDE, -90, ["Mount_right", "Rail_right", "Mount_left", "Rail_left"])],
    "SLOTTED": [
        ("bottom", ["foregrip", "bipod", "tactical", "rail_seg"], ["SLOTTED"], 180, ["Mount_bottom", "Slot_bottom", "Rail_bottom"]),
        ("left", ["tactical", "rail_seg"], ["SLOTTED"], 90, ["Mount_left", "Slot_left", "Rail_left"]),
        ("right", ["tactical", "rail_seg"], ["SLOTTED"], -90, ["Mount_right", "Slot_right", "Rail_right"]),
    ],
    "RAILPIECE": [("rail", ["tactical", "foregrip", "bipod"], UNDER, 0, ["Rail"])],
    "OPTIC": [("optic", ["optic"], ["RAIL"], 0, ["Mount_optic", "Rail", "Ring", "Plate"])],
    "RAILTOP": [
        ("optic", ["optic", "mount"], ["RAIL"], 0, ["Mount_optic", "Rail", "Plate", "Rail_top"]),
        ("magnifier", ["magnifier", "magbase"], ["RAIL"], 0, []),
        ("offset", ["offset"], ["RAIL"], 0, []),
        ("irons", ["irons", "frontsight"], ["RAIL"], 0, []),
        ("clipon", ["clipon"], ["RAIL"], 0, []),
    ],
    "VANTAGERING": [("optic", ["optic"], ["VANTAGERING"], 0, ["Mount_optic", "Ring"])],
    "RAMPARTBASE": [("optic", ["optic"], ["RAMPARTBASE"], 0, ["Mount_optic", "Rail"])],
    "PIGGY": [("dot", ["optic"], ["PIGGY"], 0, ["Mount_dot", "Top_rail", "Plate"])],
    "DOTPLATE": [("dot", ["optic"], ["DOTPLATE"], 0, ["Mount_dot", "Dot_plate", "Plate", "Mount_optic"])],
    "MAGNIFIER": [("magnifier", ["magnifier"], ["RAIL"], 0, ["Rail", "Mount_optic", "Plate"])],
    "GAS": [("gasblock", ["gasblock"], ["$family"], 0, ["Mount_gas"])],
    "PAD": [("buttpad", ["buttpad"], ["PAD"], 0, ["Mount_pad"])],
    "VKPAD": [("buttpad", ["buttpad"], ["VKPAD"], 0, ["Mount_pad"])],
    "TUBE": [("stock", ["stock"], ["TUBE"], 0, ["Mount_stocktube", "Mount_stock", "Mount_tube"])],
    "ARGRIP": [("pistolgrip", ["pistolgrip"], ["ARGRIP"], 0, ["Mount_pistolgrip", "Mount_grip"])],
    "PRAIL": [("tactical", ["tactical"], ["PRAIL"], 180, ["Rail_bottom", "Mount_bottom"])],
    "SHELLS": [],
}
SEVEN = "hg_sentry_std hg_sentry_long hg_sentry_mlok hg_sentry_tan hg_sentry_tube hg_sentry_unified hg_sentry_poly hg_sentry_round"
HORNETHG = "hg_hornet_slim hg_hornet_rail hg_hornet_wide hg_hornet_mlok"
PLAIN = "barrel_sentry_7 barrel_sentry_10 barrel_sentry_14 barrel_sentry_16 barrel_sentry_18 barrel_sentry_fluted"
# What the "blocks" column says in words. Ids named in that column are read by themselves.
BLOCKS = {
    "barrel_sentry_7": SEVEN + " gas_sentry_post", "barrel_heavy_13": "hg_heavy_long hg_heavy_mlok",
    "gas_sentry_post": "hg_sentry_long hg_sentry_mlok hg_sentry_tan hg_sentry_tube hg_sentry_unified",
    "dc_vk_rail": "#DOVE", "dc_vk_hinge": "#DOVE mount_vk_leaf", "recv_hornet_rail": "#CLAW",
    "barrel_hornet_k": HORNETHG, "barrel_hornet_sd": HORNETHG + " hg_hornetk_grip",
    "barrel_paladin_11": "hg_paladin_wood hg_paladin_quad", "slide_ember_dot": "mount_ember_plate mount_ember_bridge",
    "slide_ember_window": "mount_ember_plate mount_ember_bridge", "slide_thorn_dot": "mount_thorn_plate irons_glow_thorn",
    "slide_harrier_dot": "mount_harrier_plate", "comp_linnet": "barrel_linnet_thread supp_9_slim supp_9_obs supp_9_45",
    "stock_vm91_cut": "mount_vm91_scout bayonet_vm91", "bayonet_broad": "@suppressor", "bayonet_vk": "@suppressor",
    "bayonet_vm91": "@suppressor brake_vm91", "stock_ember_shell": "mount_ember_bridge irons_supp_g",
    "gas_vk_combo": "irons_vk_glow", "irons_vantage": "barrel_vantage_16 barrel_vantage_26", "irons_fiber_alder": "barrel_m12_14", "tac_barrel_ring": "@suppressor", "optic_mag_3x": "@scope", "optic_mag_6x": "@scope",
    # A sight that doesn't fold stands where the long ones have their eyepiece.
    "irons_fix_rear": """optic_10x_longwatch optic_10x_short optic_20x_marshal optic_20x_ridge optic_25x_farwatch optic_6x_ranger optic_6x_vault
        optic_8x_long optic_hunt_9 optic_lpvo_10 optic_lpvo_8 optic_ridge_6x optic_6x_steeple optic_steppe optic_thermal optic_hyperion optic_mag_3x optic_mag_6x""",
    "irons_lancer": """optic_10x_longwatch optic_10x_short optic_20x_marshal optic_20x_ridge optic_25x_farwatch optic_6x_ranger optic_6x_vault
        optic_8x_long optic_hunt_9 optic_lpvo_10 optic_lpvo_8 optic_ridge_6x optic_6x_steeple optic_steppe optic_thermal optic_hyperion optic_mag_3x optic_mag_6x""",
    "irons_fold_poly": "optic_20x_ridge optic_20x_marshal optic_25x_farwatch",
    "barrel_m12_14": "tube_m12_9", "barrel_m12_18": "tube_m12_9",
}
NEEDS = {k: PLAIN for k in "hg_sentry_long hg_sentry_mlok hg_sentry_tan hg_sentry_tube hg_sentry_unified gas_sentry_low".split()}
NEEDS |= {"optic_mag_3x": "@dot", "optic_mag_6x": "@dot", "optic_nv_clip": "@scope", "hg_hornetk_grip": "barrel_hornet_k"}
# The gun's own front or rear sight that stays with half a pair.
KEEPS = {k: "SightFront" for k in "irons_fix_rear irons_lancer irons_sentry_flip irons_vk_glow".split()} | {"irons_fiber_alder": "SightRear", "irons_offset": "SightRear SightFront"}
CLOSES = {
    "barrel_monarch_10": "muzzle",  # no thread, and the slot is at the end of the short one
    "barrel_marl_14": "side",  # its clamp is on the long barrel
    "stock_vm91_cut": "muzzle",  # sawn off: nothing to screw on to
    "stock_vd54_fold": "pistolgrip", "stock_vs9_mod": "pistolgrip", "stock_vd54_modern": "pistolgrip",
    "stock_boreal_alu": "pistolgrip", "stock_vk_thumb": "pistolgrip", "stock_ember_shell": "tactical",
    "recv_sentry_carry": "optic irons magnifier offset frontsight", "mount_ember_bridge": "tactical",
    "barrel_hornet_sd": "handguard", "barrel_paladin_11": "handguard",
}
# Where the sight of a shorter or longer barrel is, for models whose rig doesn't say.
MARKS = {
    "barrel_b20_sawn": {"FrontPost": (0.0620, 1.09), "RearAperture": (0.0900, 0.02)}, "barrel_marl_14": {"FrontPost": (0.1142, 1.085)},
    "barrel_vp54_short": {"FrontPost": (0.2213, 1.085)}, "stock_vm91_cut": {"FrontPost": (0.1435, 0.737)},
    "barrel_r357_25": {"FrontPost": (0.0696, 0.15)}, "barrel_r357_6": {"FrontPost": (0.064, 0.464)},
    "barrel_monarch_10": {"Muzzle": (0, 0.965)},
}
# The gun's own front sight goes along to the end of the cut barrel, studs back.
MOVES = {"stock_vm91_cut": ("SightFront", 1.8477)}
# More than the models' own "hide" says.
HIDES = {"barrel_vp54_short": "SightFront", "hg_vd54_rail": "SightRear", "optic_granit_dual": "Rail SightFront SightRear", "optic_4x_tube": "SightRear", "mount_vk_leaf": "SightRear", "hg_vk_longquad": "GasTube_Poly", "dc_vk_hinge": "SightRear", "gas_vk_combo": "SightFront", "hg_meridian_ext": "SightFront"}
# Scopes with a round tube fit in rings, without the base they come with.
RINGS = "mount_cantilever mount_unimount_34 mount_scope_low mount_vantage_rings".split()
TUBES = """optic_10x_longwatch optic_10x_short optic_20x_marshal optic_20x_ridge optic_25x_farwatch optic_6x_ranger optic_6x_vault
optic_8x_long optic_hunt_9 optic_lpvo_10 optic_lpvo_8 optic_ridge_6x""".split()
PADS = ("Pad", "Pad_Rubber", "Butt", "Buttpad_Rubber")  # what these meshes are called on a stock

# --- guns -------------------------------------------------------------------
# What leaves the factory on a gun, where the list has more than one candidate or a part sits on a part.
FACTORY = {
    "ar556": "irons=irons_sentry_flip muzzle=fh_cage", "sr308": "irons=irons_sentry_flip barrel/muzzle=fh_cage stock=stock_ar_fixed",
    "vk74": "handguard=hg_vk_poly stock=stock_vk_poly", "vk47": "handguard=hg_vk_wood stock=stock_vk_wood",
    "vs12": "stock=stock_vk_poly", "dg556": "barrel/muzzle=fh_falke", "lmg556": "barrel/muzzle=fh_cage",
    "hn16": "stock=stock_meridian_std barrel/muzzle=fh_cage", "hn20": "stock=stock_stratus_prec barrel/muzzle=fh_stratus",
    "dw36": "barrel/muzzle=fh_granit", "tg55": "barrel/muzzle=fh_alder", "vk74k": "muzzle=fh_thistle", "cm85": "barrel/muzzle=fh_cage",
    "kx556": "barrel/muzzle=fh_cage", "dw556": "barrel/muzzle=fh_lancer stock=stock_ar_lancer_curve", "dw28": "stock=stock_marshal",
    "hn76": "barrel/muzzle=fh_paladin_short", "vp54": "barrel/muzzle=fh_vp54", "bg50": "barrel/muzzle=brake_50_colossus",
    "m12": "barrel/muzzle=", "b20": "barrel/muzzle=", "hn308": "barrel/muzzle=", "hn300": "muzzle=",
}
# Kinds that must be there for the gun to fire, when the gun has a slot for them.
MUST = {"barrel", "gasblock", "gastube", "handguard", "pistolgrip"}
WHOLE_STOCK = "vm91 hn308 b20 b338 b300 hn300 ov50 ov762 vd98 vd54 vs9 m12".split()
# Pistols and others whose own barrel has no thread: nothing screws on until the barrel is changed.
PLAIN_BARREL = "k45p p9 p9c hn57 cs9 hn9 k9r tn75 vm9".split()
# Where a part's own origin goes, when it isn't the gun's Mount point (millimetres, forward/left/up).
PLACE = {
    ("ar556", "stock"): (-140, 0, 0), ("ar556", "pistolgrip"): (-21, 0, -47), ("ar556", "barrel"): (118.2, 0, 0),
    ("ar556", "charging"): (0, 0, 0), ("ar556", "receiver"): (118.2, 0, 0), ("ar556", "gasblock"): (323.2, 0, 0),
    # The front top corner of the grip, where the receiver ends.
    ("sr308", "pistolgrip"): (-25, 0, -50), ("dw556", "pistolgrip"): (-19, 0, -41.5), ("dw28", "pistolgrip"): (-22, 0, -44.3),
    ("kx556", "pistolgrip"): (-22, 0, -44.3), ("hn20", "pistolgrip"): (-17, 0, -55.5), ("hn300", "pistolgrip"): (-42, 0, -58),
    ("p9c", "pistolgrip"): (-60, 0, -62), ("kp18", "pistolgrip"): (-60, 0, -62),
    # A stock that slides on a tube: 57 mm behind the front of the tube.
    ("sr308", "stock"): (-155, 0, 0), ("dw556", "stock"): (-140, 0, 0), ("dw28", "stock"): (-158, 0, 0), ("hn20", "stock"): (-117, 0, 2),
    # The front face of the receiver.
    ("hn16", "rail_ext"): (313, 0, 0), ("hn20", "rail_ext"): (482, 0, 0),
    ("kp18", "slide"): (0, 0, 0), ("p9c", "slide"): (0, 0, 0),
}
# Their rail for a bipod is further than an arm reaches; a foregrip goes here.
NEAR = {"hn300": (1.15 / STUDS * 1000, 0, -0.1 / STUDS * 1000), "b300": (1.15 / STUDS * 1000, 0, -0.09 / STUDS * 1000)}
# Where the rail ends, for guns whose own sights stand further out than that.
RAIL_ENDS = {
    "ar556": {"frontsight": 292}, "sr308": {"frontsight": 436}, "k45": {"frontsight": 103}, "pp9": {"frontsight": -40}, "vp20": {"frontsight": -40},
    "lmg556": {"frontsight": 105, "irons": -48}, "hn76": {"frontsight": 125, "irons": -65}, "hn16": {"frontsight": 304}, "cs12": {"frontsight": 168},
    "dw556": {"frontsight": 352}, "vd98": {"frontsight": 145},
}
# The gun's own version of a part ends somewhere else than the one that can be bought.
SHIFT = {"sr308": {"stock/buttpad": (16, 0, 0)}}
# Parts whose origin is somewhere else on the gun than their slot.
ORIGIN = {"mount_murmur_top": (0, 0, 0), "mount_ember_bridge": (72.5, 0, -26), "gas_vk_combo": (440, 0, 0), "tac_barrel_ring": (560, 0, 0),
          "optic_granit_dual": (-10, 0, 44.7)}
# Their grip is one piece with the receiver, so another one doesn't go on.
FIXED_GRIP = {"hn16", "sw20"}
# These models have no tube of their own: a stock that doesn't reach the receiver brings one.
NO_TUBE = {"sr308", "dw28"}
LONG_STOCKS = "stock_longrun_prec stock_heavy_brace stock_ar_fixed stock_ar_rod stock_ar_viper".split()
# Where a foregrip goes under a stock that reaches under the barrel (forward, left, up).
UNDER_STOCK = {"stock_vm91_chassis": [280, 0, -24], "stock_vantage_chassis": [280, 0, -22.5], "stock_boreal_alu": [520, 0, 14]}
POINTS = {
    "optic": ["Mount_optic", "Mount_mount"], "muzzle": ["Mount_muzzle", "Muzzle"], "barrel": ["Mount_barrel", "Mount_handguard"],
    "handguard": ["Mount_handguard", "Handguard"], "stock": ["Mount_stock"], "pistolgrip": ["Mount_pistolgrip", "PistolGrip"],
    "gastube": ["Mount_gastube", "Handguard"], "dustcover": ["Mount_dustcover"], "magazine": ["MagWell"],
    "bottom": ["Mount_rail_bottom", "Mount_grip"], "side": ["Mount_tactical", "Mount_rail_right"], "tactical": ["Mount_tactical", "Mount_grip"],
    "foregrip": ["Mount_foregrip", "Mount_rail_bottom", "Mount_tactical", "Handguard"], "bipod": ["Mount_bipod", "Mount_grip", "Mount_handguard", "Handguard"],
    "irons": ["RearAperture"], "leaf": ["Mount_dustcover"], "frontsight": ["FrontPost"], "gasblock": ["Mount_gas", "Mount_handguard"], "bayonet": ["Mount_muzzle", "Muzzle"],
    "slide": ["Port", "Mount_optic"], "receiver": ["Port"], "rail_ext": ["Mount_tactical", "Mount_grip", "Handguard"], "tube": ["Mount_grip", "Handguard"],
}
MESHES = {
    "barrel": ["Barrel"], "charging": ["ChargingHandle"], "irons": ["SightRear", "SightFront"], "receiver": ["Receiver"], "slide": ["Slide"],
    "magazine": ["Magazine"], "muzzle": ["Muzzle"], "stock": ["Stock_Poly", "Stock"], "pistolgrip": ["Grip_Poly", "Grip_Rubber"], "bipod": ["Bipod"],
}
GROUPS = {"muzzleDevice": "muzzle", "tactical": "foregrip", "rail_bottom": "foregrip", "optic": "optic"}
ART = {  # which of the gun's own meshes are which part
    "t9": {"receiver": []},  # the rail is welded onto the receiver, which stays
    "hn16": {"barrel_meridian_14": ["Barrel"]}, "tg55": {"barrel_alder_552": ["Barrel"]}, "hn76": {"barrel_paladin_16": ["Barrel"]}, "cm85": {"barrel_rampart_std": ["Barrel"]},
    "sw20": {"handguard": []},  # its side rails bolt onto the handguard, which stays
    "ar556": {"barrel": ["Barrel"], "irons_sentry_flip": ["SightRear"], "gas_sentry_post": ["SightFront"]},
}

THREAD = re.compile(r"^(T\d.*|TPALADIN|TVP54|TVD54|TWREN|TBOREAL|LUG9|QD.*|CHOKE|LANTERNT|SDCAN)$")
raw = {CLEAN[p["id"]]: p for p in data["parts"]}
parts, guns = {}, {}


def short_of(p):
    return p["guns"][0].split("_")[0] if p["guns"] else None


# Two guns were called Sable, and some names only make sense in the list.
RENAMED = {
    "supp_300_sable": "Marten can",
    "mag_sable_5": "Marten 5-round magazine",
    "stock_sable_std": "Marten chassis stock",
    "mag_t9_poly": "Hornet 30-round polymer magazine",
}


def clean_name(p, pid):
    if pid in RENAMED:
        return RENAMED[pid]
    name = NAMES.get(p["id"], p["name"])
    first = p["guns"][0].split("_") if p["guns"] else ["", ""]
    nick = first[1].capitalize()
    if p["slot"] == "barrel":
        name = name if nick.lower() in name.lower() or re.match(r"[A-Z]", name) else f"{nick} {name}"
        name = name if "barrel" in name or "thread" not in name and "in" not in name else name + " barrel"
        name = name if "barrel" in name else name + " barrel"
    if p["slot"] == "magazine":
        name = ("AR " if "STANAG" in p["fits"] else nick + " ") + name
    if p["only_one_gun"] and nick and re.match(r"[a-z0-9]", name) and nick.lower() not in name.lower():
        name = f"{nick} {name}"
    return name[0].upper() + name[1:]


ABBREVIATE = [("round ", "rd "), ("magazine", "mag"), ("suppressor", "can"), ("handguard", "guard"), ("vertical ", "vert "), ("flash hider", "hider"),
              ("barrel", ""), (" stock", ""), (" grip", ""), ("-round", "rd"), ("polymer ", "poly "), ("bakelite ", "plum "), ("see-through ", "clear ")]


def short(name):
    for a, b in ABBREVIATE:
        if len(name) > 12:
            name = " ".join(name.replace(a, b).split())
    while len(name) > 12 and " " in name:
        name = name.rsplit(" ", 1)[0]
    return name[:12].strip()


# Labels the rule below would cut off in the middle of a word, or that don't fit a cell.
WHOLE = {
    "Swing-to-sid": "Swing base",
    "Grani skelet": "Granit frame",
    "Palad precis": "Paladin fine",
    "K-9R 20-roun": "K-9R 20-rd",
    "Coloss 10-rd": "Colossus mag",
    "Marsh bipod": "Marshal legs",
    "Night 20-rd": "Nightjar mag",
    "Obsid 20-rd": "Obsidian mag",
    "Obsid light": "Obsidian LT",
    "Talon retrac": "Talon pull",
    "Telescoping": "Telescopic",
    "Wintergreen": "Winter can",
    "Sentry rd": "Sentry round",
}


def shorts(named):
    """A label of at most 12 letters for every part, no two the same where the words allow it."""
    taken = {}
    for pid, name in named.items():
        words = name.split()
        tries = [short(name)] + [short(" ".join(words[i:])) for i in range(1, len(words))]
        tries += [f"{words[0][:5]} {' '.join(words[i:])}"[:12].strip() for i in range(1, len(words))]
        best = next((t for t in tries if len(t) > 3 and t.lower() not in taken), tries[0])
        best = best[0].upper() + best[1:]
        taken[best.lower()] = pid
        named[pid] = WHOLE.get(best, best)
    return named


def plain(name):
    return name.lower().replace("_", "").replace("slots", "slot")


def point(r, names):
    if r:
        there = {plain(k): v for k, v in r["points"].items()}
        for n in names:
            if plain(n) in there:
                return [c * 1000 for c in there[plain(n)]]
    return None


def meshes_of(raw_id):
    return MEASURED.get(raw_id, {}).get("meshes", {})


def rail_at(raw_id, forward):
    """The stretch of rail a sight at `forward` stands on: [back, front]."""
    spans = sorted(q for name, there in MEASURED.get(raw_id, {}).get("rail", {}).items() if "Sight" not in name and "Handguard" not in name for q in there)
    spans = spans or sorted(q for there in MEASURED.get(raw_id, {}).get("rail", {}).values() for q in there)
    return next(([a, b] for a, b in spans if a <= forward <= b), None)


def butt(meshes, names):
    """Where a pad goes on the back of a stock, and the pad that makes room for it."""
    boxes = [meshes[m] for m in names if m in meshes and m not in PADS]
    if not boxes:
        return None, []
    back = min(boxes, key=lambda b: b[0][0])
    return [back[0][0], 0, (back[0][2] + min(back[1][2], 25)) / 2], [m for m in names if m in PADS and m in meshes]


# What goes beside a sight on one rail: how far from the sight it would like to
# be, and how much rail there has to be behind and in front of the sight.
BESIDE = {"magnifier": (-52, 60, 0), "offset": (62, 0, 60), "clipon": (95, 0, 110)}
SIGHT_FOOT = 14  # half of what one folding sight takes up


def along(slots, rail, optic, own=()):
    """Puts the other sights on the rail the optic is on, or leaves them out where it's too short."""
    slots["optic"]["rail"] = rail
    for name, (off, behind, ahead) in BESIDE.items():
        if name in slots:
            if optic[0] - rail[0] < behind or rail[1] - optic[0] < ahead:
                del slots[name]
            else:
                slots[name]["at"] = slots[name]["mark"] = [optic[0] + off, optic[1], optic[2]]
    if "irons" in slots and "irons" in slots["irons"]["kinds"]:
        if rail[1] - rail[0] >= 110:
            slots["irons"]["at"] = [rail[0] + SIGHT_FOOT, optic[1], optic[2]]
        elif own:
            slots["irons"]["codes"] = own  # only sights made for this gun
        else:
            del slots["irons"]


for pid, p in raw.items():
    r = rig(p["id"])
    kind = KINDS.get(pid, p["slot"])
    codes = [code(c) for c in p["fits"]]
    if pid == "adapter_wide_556":
        codes = ["T556"]  # puts the wide thread on a 5.56 barrel, never a narrow device on a wide bore
    if pid in TUBES:
        codes.append("RING")
    if pid == "tac_barrel_ring":
        codes = ["m12"]  # made for a tube right under the barrel
    if pid in LONG_STOCKS:
        codes.append("LONGTUBE")
    if kind == "optic" and "EMBER" in codes:
        codes.remove("EMBER")  # needs a plate or a cut slide
    if pid == "mount_micro_tower":
        codes = ["RAIL"]
    adds = ["T308"] if pid == "adapter_wide_556" else [code(c) for c in p["adds"]]
    if kind == "mount" and "OPTIC" in adds and "RAIL" not in codes:
        adds[adds.index("OPTIC")] = "RAILTOP"  # a rail over the whole receiver
    if kind == "stock" and "TUBE" in codes and "PAD" not in adds:
        adds.append("PAD")
    if pid in ("stock_vm91_chassis", "stock_vantage_chassis"):
        adds.remove("ARGRIP")  # the model has its own grip
    slots = {}
    for a in adds:
        made = CHILD.get(a)
        if made is None:
            assert THREAD.match(a), f"{pid}: no slot is made for {a}"
            made = [("muzzle", ["muzzle"], [a, "$family", pid], 0, ["Mount_muzzle"])]
        for name, kinds, want, roll, where in made:
            if name in slots:
                slots[name]["codes"] = sorted(set(slots[name]["codes"]) | set(want))
                slots[name]["kinds"] += [k for k in kinds if k not in slots[name]["kinds"]]
                continue
            slots[name] = {"kinds": list(kinds), "codes": list(want), "roll": roll, "at": point(r, where), "must": name in MUST and pid != "barrel_heavy_20"}
    if kind == "stock" and "TUBE" in codes:
        slots["buttpad"]["codes"].append("TUBE")
    if pid == "mount_micro_tower":
        slots["optic"] = {"kinds": ["optic"], "codes": ["optic_dot_micro"], "roll": 0, "at": point(r, ["Plate"]), "must": False}
    there = meshes_of(p["id"])
    if short_of(p) == "sr308" and "gasblock" in slots and pid != "barrel_heavy_20":
        slots["gasblock"]["without"] = ["Barrel"]  # one of them comes with the long barrel
    if pid in RINGS:
        slots["optic"] |= {"at": point(r, ["Ring", "Mount_optic"]), "codes": ["VANTAGERING" if "vantage" in pid else "RING"], "ring": True, "without": ["Mount_Rail"]}
    elif r and "magnifier" in slots and "optic" in slots:
        assert slots["optic"]["at"], (pid, r["points"])
        optic = slots["optic"]["at"]
        along(slots, rail_at(p["id"], optic[0]) or [optic[0], optic[0]], optic)
    if r and "stock" in slots and not point(r, ["Mount_stocktube"]):
        slots["stock"]["at"][0] -= 45  # the point is the front of the tube
    if r and "buttpad" in slots:
        at, instead = butt(there, there)
        own = point(r, ["Mount_pad"])
        slots["buttpad"] |= {"at": [at[0], 0, own[2] if own else at[2]], "instead": instead}
    if r and "dot" in slots and slots["dot"]["at"] is None:
        # On top of the front ring, or of the whole sight where it has no rings.
        eye = (point(r, ["EyeRear", "Ring"]) or [0, 0, 0])[2]
        base = next((b for b in there.values() if b[0][2] < 0 and b[1][2] > eye + 10), None) or max(there.values(), key=lambda b: b[1][2])
        knobs = there.get("Knobs", [[0, 0, 0], [0, 0, 0]])
        front = base[1][0] - 4 - knobs[1][0] >= knobs[0][0] - base[0][0] - 4
        slots["dot"]["at"] = [base[1][0] - 4 if front else base[0][0] + 4, 0, base[1][2]]
    if pid in UNDER_STOCK:
        slots["bottom"]["at"] = UNDER_STOCK[pid]
    if r and "bottom" in slots and slots["bottom"]["at"] is None:
        side = point(r, ["Rail_left", "Slot_left", "Mount_left"]) or [sum(q[0] for b in there.values() for q in b) / 2 / len(there)]
        slots["bottom"]["at"] = [side[0], 0, min(b[0][2] for b in there.values())]
    if pid == "mount_dovetail_rail":
        del slots["dot"]  # a small dot goes on its rail like any other sight
    if pid in ("mount_cant_45", "mount_offset_rail"):
        for s in slots.values():
            s["kinds"] = [k for k in s["kinds"] if k in ("optic", "tactical")]
            s["roll"] = -48 if "rail" in slots else -45
    parts[pid] = {
        "kind": kind, "brand": p["brand"], "name": clean_name(p, pid), "codes": codes, "slots": slots, "rig": r, "src": p,
        "made": r is not None, "hide": HIDES.get(pid, "").split() + (["DeltaRing"] if "free-float" in (r or {}).get("note", "").lower() and kind == "handguard" else []),
        "closes": CLOSES.get(pid, "").split(), "keeps": KEEPS.get(pid, "").split(), "needs": NEEDS.get(pid, "").split(),
    }
    words = set(re.findall(r"[a-z0-9]+(?:_[a-z0-9]+)+", re.sub(r"needs [a-z_0-9]+", "", re.sub(r"except [a-z_0-9]+", "", p["blocks"]))))
    parts[pid]["blocks"] = sorted(({CLEAN[w] for w in words if w in CLEAN} | set(BLOCKS.get(pid, "").split())))
    for w in re.findall(r"hides (\w+)", p["blocks"]):
        if w != MOVES.get(pid, ("",))[0]:
            parts[pid]["hide"].append(w)

# A part named in another part's fits gives it a place there.
for pid, p in parts.items():
    for c in p["codes"]:
        host = parts.get(c)
        if host and p["kind"] in ("cheek", "switch", "optic", "mount"):
            slot = host["slots"].setdefault(p["kind"], {"kinds": [p["kind"]], "codes": [], "roll": 0, "at": None, "must": False})
            if p["rig"] and "Mount = Mount_stock" in (p["rig"].get("note") or ""):
                slot["at"] = [0, 0, 0]
            if c not in slot["codes"]:
                slot["codes"].append(c)

for text in list(BLOCKS) + list(NEEDS) + list(CLOSES) + list(KINDS) + " ".join(list(BLOCKS.values()) + list(NEEDS.values())).split():
    if text[0] not in "@#" and text not in parts:
        print("unknown part in a table:", text)

GENERIC = {"RAIL", "TUBE", "LONGTUBE", "ARGRIP", "STANAG", "ARCH", "ARUP", "ARGAS", "PRAIL", "SLIDECUT", "DOVE", "CLAW", "STUD"}
CALIBERS = {"5.56": "556", "7.62x51": "762x51", "5.45": "545", "7.62x39": "762x39", "9x19": "9x19", ".45": "45", "12 ga": "12", ".338": "338", "5.7x28": "57",
            "9x39": "9x39", "7.62x54R": "762x54", ".357": "357", "9x21": "9x21", "4.6x30": "46", ".50 AE": "50ae", ".50 BMG": "50", "9x18": "9x18", ".300 WM": "300wm"}
# Barrels and magazines that make another caliber of the gun.
OTHER_CALIBER = {"barrel_vigil_300": "300", "mag_kx_300": "300", "barrel_crest_338": "338", "mag_ridge_5": "338", "mag_ridge_10": "338",
                 "barrel_monarch_44": "44", "mag_monarch_8": "44"}
RAILED = "ar556 sr308 k45 dw556 hn16 hn20 kx556 dw28 sw20 cm85 bh9 dw7 hn300 b300 hn76 cs12 pp9 vp20 dg556 tg55".split()
STUDDED = "b338 hn308 vm91 m12 bg50 ov762".split()

for g in data["guns"]:
    short_id, r = g["id"].split("_")[0], rig(g["id"] + "_v2")
    codes = [code(c) for c in g["accepts"]] + [short_id] + (["STUD"] if short_id in STUDDED else [])
    if short_id in FIXED_GRIP:
        codes.remove("ARGRIP")
    if short_id in NO_TUBE:
        codes.append("LONGTUBE")
    family = [c for c in codes if c not in GENERIC and not THREAD.match(c)]
    klass = "pistol" if short_id in PISTOL else "marksman" if short_id in MARKSMAN else "rifle"
    by_kind = collections.defaultdict(list)
    for pid, p in parts.items():
        if set(p["codes"]) & set(codes):
            by_kind[p["kind"]].append(pid)
    given = dict(x.split("=") for x in FACTORY.get(short_id, "").split())
    factory = {}
    for kind, there in by_kind.items():
        on = [i for i in there if parts[i]["src"]["art"] == "on the gun already"]
        if "optic" not in given and kind == "mount" and on:
            factory["optic"] = on[0]
        elif kind not in given and on and kind not in ("mount", "muzzle", "buttpad", "irons"):
            factory[kind] = on[0]
        elif kind in ("muzzle", "irons") and len(on) == 1 and on[0] != "fh_cage":
            factory[kind] = on[0]
    if short_id in ("dw28", "sw20"):
        factory["muzzle"] = "fh_cage"
    for path, pid in given.items():
        if pid:
            factory[path] = pid
        elif path in factory:
            del factory[path]
        if "/" in path and "muzzle" in factory:
            del factory["muzzle"]
    for path, pid in factory.items():
        assert pid in parts, f"{g['id']}: factory part {pid}"
    # A stock can bring the grip, and so on: then that is where the factory part sits.
    for name in ("muzzle", "pistolgrip"):
        host = next((q for q, i in factory.items() if "/" not in q and q != name and name in parts[i]["slots"]), None)
        if host and name in factory:
            factory[f"{host}/{name}"] = factory.pop(name)
    slots = {}

    def slot(name, kinds, want=None, roll=0):
        at = PLACE.get((short_id, name)) or point(r, POINTS.get(name, []))
        mark = point(r, POINTS.get(name, [])) or at
        if name == "charging":
            pivot = r["pivots"].get("ChargingHandle")
            mark = [c * 1000 for c in pivot] if pivot else point(r, ["Port", "Trigger"])
            at = at or [0, 0, 0]
        own = [parts[i]["rig"] for i in parts if set(parts[i]["codes"]) & set(want or codes) and parts[i]["kind"] in kinds and parts[i]["rig"]]
        placed = [(o.get("mount_on_gun") or o.get("gunOrigin")) for o in own if o.get("gun") in (None, g["id"])]
        placed = [[c * 1000 for c in q] for q in placed if q]
        if at is None and placed:
            at = placed[0]
        at = at or mark or point(r, ["Trigger"])
        if name == "irons":
            at = [at[0], at[1], (point(r, ["Mount_optic"]) or at)[2]]
        if name == "frontsight":
            at = [at[0], at[1], (point(r, ["Mount_optic"]) or at)[2]]
        if name in ("magnifier", "offset", "clipon"):
            optic = point(r, ["Mount_optic"])
            at = [optic[0] + {"magnifier": -52, "offset": 62, "clipon": 95}[name], optic[1], optic[2]]
            mark = at
        if name == "leaf":
            cover = meshes_of(g["id"])["DustCover"][1]
            at = [cover[0], 0, cover[2]]
        if name == "sling":
            mark = point(r, ["Mount_stock"]) or at
        must = name in MUST and name in factory or name == "stock" and short_id in WHOLE_STOCK
        slots[name] = {"kinds": kinds, "codes": want or codes, "roll": roll, "at": at, "mark": mark or at, "must": must}

    for kind in "receiver barrel gasblock gastube dustcover handguard rail_ext tube foregrip bipod muzzle bayonet slide pistolgrip stock charging extra irons frontsight leaf sling".split():
        there = by_kind.get(kind, []) + (["fh_cage"] if factory.get(kind) else []) + (["sling_strap"] if kind == "sling" and klass != "pistol" else [])
        if not there:
            continue
        want = list(codes)
        if kind == "muzzle":
            if "barrel" in factory and "muzzle" in parts[factory["barrel"]]["slots"]:
                continue  # comes with the barrel
            if short_id in PLAIN_BARREL:
                want = family
                if not [i for i in by_kind["muzzle"] if set(parts[i]["codes"]) & set(want)]:
                    continue
        if kind == "handguard" and short_id == "t9":
            want.append("barrel_hornet_k")
        if kind == "sling":
            want.append("sling_strap")
        if kind == "bipod" and "handguard" in factory and any(k in parts[factory["handguard"]]["slots"] for k in ("bottom",)):
            want = [c for c in family if c != "STUD"]
            if not [i for i in by_kind["bipod"] if set(parts[i]["codes"]) & set(want)]:
                continue
        slot(kind, [kind], want)
    if by_kind.get("optic") or by_kind.get("mount"):
        want = [c for c in codes if not (c == "RAIL" and "optic" in factory)]
        if short_id == "pdw57":
            want = codes
        slot("optic", ["optic", "mount"], want)
        if "RAIL" in want and klass != "pistol":
            slot("magnifier", ["magnifier", "magbase"], ["RAIL"])
            slot("offset", ["offset"], ["RAIL"])
            if not (factory.get("handguard") and "top" in parts[factory["handguard"]]["slots"]):
                slot("clipon", ["clipon"], ["RAIL"])
    optic = point(r, ["Mount_optic"])
    if "optic" in slots and "RAIL" in slots["optic"]["codes"] and optic and klass != "pistol":
        along(slots, rail_at(g["id"], optic[0]) or [optic[0], optic[0]], optic, family)
    guard = parts[factory["handguard"]]["slots"] if "handguard" in factory else parts[factory["rail_ext"]]["slots"] if short_id == "k45" else {}
    if short_id in RAILED and "bottom" not in guard:
        if "foregrip" not in slots and point(r, POINTS["bottom"]):
            slot("bottom", ["foregrip", "bipod", "tactical"], UNDER, 180)
            slots["bottom"]["near"] = NEAR.get(short_id)
        rail = point(r, POINTS["side"])
        if rail and abs(rail[1]) > 5:
            slot("side", ["tactical"], SIDE + codes, 90 if rail[1] > 0 else -90)
    elif any(set(parts[i]["codes"]) & (set(family) | {"PRAIL"} & set(codes)) for i in by_kind.get("tactical", [])):
        slot("tactical", ["tactical"], family + (["PRAIL"] if "PRAIL" in codes else []), 180)
    if by_kind.get("magazine") and short_id not in LOADERS:
        slot("magazine", ["magazine"])
        seat = [parts[i]["rig"] for i in by_kind["magazine"] if parts[i]["rig"] and parts[i]["rig"].get("gun") == g["id"] and parts[i]["rig"].get("gunMount")]
        if seat:
            slots["magazine"]["at"] = [c * 1000 for c in seat[0]["gunMount"]]
    # The gun's own meshes, by the part they are.
    meshes = {k: [m for m in v if m in r["tris"]] for k, v in MESHES.items()}
    grouped = collections.defaultdict(list)
    for mesh, group in r["groups"].items():
        grouped[GROUPS.get(group, group)].append(mesh)
    for k, v in grouped.items():
        meshes[k] = v
    art = {}
    for name, there in meshes.items():
        path = next((q for q in factory if q == name or q.endswith("/" + name)), None)
        if name == "magazine":
            continue
        if path:
            art[factory[path]] = there
        elif name in slots:
            art[name] = there
    if any(p.startswith("barrel/") for p in factory):
        muzzle = art.get(factory.get("barrel/muzzle"), [])
        art[factory["barrel"]] = [m for m in art[factory["barrel"]] if m not in muzzle] if "barrel" in factory else []
    art |= ART.get(short_id, {})
    # Factory parts have no model of their own: their slots sit where the gun has them.
    points = {"right": ["Mount_tactical"], "bottom": ["Mount_grip", "Mount_rail_bottom", "Handguard"], "muzzle": ["Mount_muzzle", "Muzzle"], "optic": ["Mount_optic"], "tactical": ["Mount_tactical"], "side": ["Mount_tactical"]}
    for path, pid in factory.items():
        host = slots.get(path)
        for name, s in parts[pid]["slots"].items():
            if name == "buttpad" and not parts[pid]["made"]:
                q, s["instead"] = butt(meshes_of(g["id"]), art.get(pid, []))
                if q and s["at"] is None:
                    s["at"] = [a - b for a, b in zip(q, host["at"])]
                continue
            if s["at"] is None and host:
                q = PLACE.get((short_id, name)) or point(r, points.get(name, []))
                if name == "left" and point(r, ["Mount_tactical"]):
                    q = point(r, ["Mount_tactical"])
                    q = [q[0], abs(q[1]), q[2]]
                if name == "right" and q:
                    q = [q[0], -abs(q[1]), q[2]]
                if name == "top" and point(r, ["Mount_optic", "Handguard"]):
                    q = [point(r, ["Handguard", "Mount_optic"])[0], 0, point(r, ["Mount_optic", "Handguard"])[2]]
                if name == "stock":
                    q = None
                if q:
                    s["at"] = [a - b for a, b in zip(q, host["at"])]
    owners = collections.defaultdict(list)
    for name, there in art.items():
        at = next((q for q, i in factory.items() if i == name), name)
        for mesh in there:
            owners[mesh].append(at)
    for mesh, there in owners.items():
        # A front sight that is part of the barrel goes with the barrel, and so on.
        keep = next((k for k in ("barrel", "pistolgrip") if k in there), there[0])
        for name in list(art):
            at = next((q for q, i in factory.items() if i == name), name)
            if len(set(there)) > 1 and at != keep:
                art[name] = [m for m in art[name] if m != mesh]
    guns[g["id"]] = {"class": klass, "caliber": CALIBERS[g["calibre"]], "family": family, "slots": slots, "factory": factory, "art": art, "tube": short_id in NO_TUBE, "min": r["bboxMin"], "max": r["bboxMax"]}
    for i in by_kind.get("magazine", []):
        parts[i].setdefault("guns", []).append(g["id"])

# Sights too big for a pistol, and the ones only a marksman rifle takes.
LABELS = shorts({pid: p["name"] for pid, p in parts.items()})

BIG = set("""irons_fix_front irons_fix_rear irons_fold_poly irons_offset mount_offset_rail mount_micro_tower optic_8x_long optic_ridge_6x optic_10x_longwatch optic_25x_farwatch optic_20x_ridge optic_20x_marshal optic_lpvo_10
optic_10x_short optic_6x_steeple optic_6x_ranger optic_lpvo_8 optic_6x_vault optic_4x_tube optic_turnkey optic_3x_prism
optic_2x_prism optic_steppe optic_hunt_9 optic_thermal optic_nv_clip optic_mag_3x optic_mag_6x optic_hyperion
mount_riser_q mount_riser_tall mount_cant_45 mount_scope_low mount_unimount_34 mount_swing mount_cantilever
mount_micro_tower""".split())
LONG = set("optic_8x_long optic_ridge_6x optic_10x_longwatch optic_25x_farwatch optic_20x_ridge optic_20x_marshal".split())
# Generic heights for slots whose part has no model yet, so the click point is close.
GUESS = {"optic": (0, 0, 0), "dot": (0, 0, 45), "magnifier": (-52, 0, 0), "muzzle": (15, 0, 0), "gasblock": (190, 0, 0), "buttpad": (-150, 0, -20), "stock": (-40, 0, 0),
         "pistolgrip": (-20, 0, -40), "switch": (20, 0, 10), "cheek": (-80, 0, 25), "top": (110, 0, 28), "bottom": (110, 0, -28), "left": (110, 28, 0), "right": (110, -28, 0),
         "side": (20, -22, 0), "tactical": (20, 0, -12), "rail": (0, 0, 8), "mount": (0, 0, 10)}


def num(n):
    text = f"{n:.4f}".rstrip("0").rstrip(".")
    return "0" if text in ("-0", "") else text


def vec(mm):
    return "Vector3.new(" + ", ".join(num(c) for c in studs([c / 1000 for c in mm])) + ")"


def span(mm):
    return "{ " + ", ".join(num(-c / 1000 * STUDS) for c in mm) + " }"


def strings(list_):
    return "{ " + ", ".join(f'"{x}"' for x in list_) + " }" if list_ else "{}"


def slot_text(name, s):
    at = s["at"] or GUESS.get(name, (0, 0, 0))
    extra = ""
    if s.get("mark") and s["mark"] != at:
        extra += f", mark = {vec(s['mark'])}"
    if s["roll"]:
        extra += f", roll = {s['roll']}"
    if s.get("must"):
        extra += ", must = true"
    if s.get("ring"):
        extra += ", ring = true"
    for key in ("without", "instead"):
        if s.get(key):
            extra += f", {key} = {strings(s[key])}"
    if s.get("near"):
        extra += f", near = {vec(s['near'])}"
    if s.get("rail"):
        extra += f", rail = {span(s['rail'])}"
    return f'{{ name = "{name}", kinds = {strings(s["kinds"])}, codes = {strings(s["codes"])}, at = {vec(at)}{extra} }}'


HEAD = "--!strict\n-- Written by tools/gunsmith_data.py. Don't edit: change the list or the tables in the tool.\n"
FILES = {"Sights": "optic irons frontsight mount offset magnifier magbase clipon leaf", "Muzzles": "muzzle", "Core": "barrel gasblock gastube dustcover receiver slide charging extra tube bayonet",
         "Rails": "handguard rail_ext rail_seg", "Holds": "foregrip bipod pistolgrip stock buttpad cheek tactical switch sling", "Magazines": "magazine"}
os.makedirs(OUT, exist_ok=True)
for file, kinds in FILES.items():
    lines = [HEAD + 'local Types = require("../Types")\n\nlocal list: { Types.Part } = {']
    for pid, p in parts.items():
        if p["kind"] not in kinds.split():
            continue
        r, src = p["rig"] or {}, p["src"]
        # A muzzle device that is a part of its own moves to the new barrel, so it isn't taken off.
        moves = {m for i, there in guns.get(r.get("gun"), {"art": {}})["art"].items() if i in parts and parts[i]["kind"] == "muzzle" for m in there}
        p["hide"] += [m for m in r.get("hide") or [] if m not in moves]
        brand = p["brand"]
        if brand == "gun maker":
            brand = "Grimwald" if "polymer" in src["name"] or "drum" in src["name"] else GUNBRAND[src["guns"][0].split("_")[0]]
        f = [f'id = "{pid}"', f'kind = "{p["kind"]}"', f'brand = "{brand}"', f'name = "{p["name"]}"', f'short = "{LABELS[pid]}"', f'codes = {strings(p["codes"])}']
        if p["slots"]:
            f.append("slots = { " + ", ".join(slot_text(n, s) for n, s in p["slots"].items()) + " }")
        for key in ("blocks", "needs", "closes", "hide", "keeps"):
            if p[key]:
                f.append(f"{key} = {strings(dict.fromkeys(p[key]))}")
        if pid in LONG:
            f.append('class = "marksman"')
        elif pid in BIG:
            f.append('class = "rifle"')
        # Where it sits was measured on one gun. On another it goes in the slot.
        if re.search("same origin as the|put it at the gun origin", r.get("note") or "", re.I):
            ORIGIN[pid] = (0, 0, 0)
        place = [c / 1000 for c in ORIGIN[pid]] if pid in ORIGIN else r.get("mount_on_gun") or r.get("gunOrigin")
        if place and any(place) | (pid in ORIGIN) | (r.get("gun") in guns) and (p["kind"] != "optic" or pid in ORIGIN or pid == "optic_4x_rampart"):
            on = {r.get("gun")} | {i for i in guns if i in (r.get("note") or "")}
            f.append(f"place = {vec([c * 1000 for c in place])}")
            if pid not in ORIGIN and len(src["guns"]) > 1:
                f.append(f"placeOn = {strings(sorted(i for i in on if i in guns))}")
        if p["kind"] in "optic mount magnifier magbase offset clipon irons frontsight".split() and "foot" in MEASURED.get(src["id"], {}):
            pair = pid in ("irons_fold_poly", "irons_offset")
            f.append(f"foot = {span([-SIGHT_FOOT, SIGHT_FOOT] if pair else MEASURED[src['id']]['foot'])}")
            if pair:
                f.append(f"apart = {num(point(r, ['MountFront'])[0] / 1000 * STUDS)}")
        # A scope's tube and a clip-on reach past their feet, and both stand as high.
        bodies = meshes_of(src["id"]).values()
        if bodies and (p["kind"] == "clipon" or p["kind"] == "optic"):
            f.append(f"reach = {span([min(b[0][0] for b in bodies), max(b[1][0] for b in bodies)])}")
        eye = {k: r["points"][k] for k in ("EyeRear", "EyeFront", "Muzzle", "RearAperture", "FrontPost", "PistolGrip") if r and k in r["points"]}
        # Where a light or laser shines from, for the ones that have one.
        if pid in ("irons_fix_rear", "irons_fix_front"):
            eye["RearAperture" if "Eye" in r["points"] else "FrontPost"] = r["points"].get("Eye") or r["points"]["Post"]
        if pid == "stock_ember_shell":  # covers the pistol's own sights: the eye looks along its rail
            eye |= {"RearAperture": [-0.06, 0, 0.0565], "FrontPost": [0.2, 0, 0.0565]}
        for name, at in MARKS.get(pid, {}).items():  # measured on the mesh, in studs: height and how far forward
            eye.setdefault(name, [at[1] / STUDS, 0, at[0] / STUDS])
        for name in ("Light", "Laser", "LightEmit"):
            if r and name in r["points"]:
                eye[name.removesuffix("Emit")] = r["points"][name]
        if pid in MOVES:
            f.append(f"moves = {{ {MOVES[pid][0]} = Vector3.new(0, 0, {MOVES[pid][1]}) }}")
        if eye:
            f.append("points = { " + ", ".join(f"{k} = {vec([c * 1000 for c in v])}" for k, v in eye.items()) + " }")
        if p["made"]:
            f.append("made = true")
        if p["kind"] == "tactical" and "body hangs below" in (r.get("note") or ""):
            f.append("hangs = true")
        if pid in ("irons_fold_poly", "irons_sentry_flip"):
            f.append("folds = true")
        if p["kind"] == "magazine":
            f.append(f"guns = {strings(p.get('guns', []))}")
            f.append(f'caliber = "{OTHER_CALIBER.get(pid) or guns[p["guns"][0]]["caliber"]}"')
            f.append(f"rounds = {re.search(r'([0-9]+)-round', p['name'])[1]}")
        elif pid in OTHER_CALIBER:
            f.append(f'caliber = "{OTHER_CALIBER[pid]}"')
        lines.append("\t{ " + ", ".join(f) + " },")
    lines.append("}\n\nreturn list\n")
    open(os.path.join(OUT, file + ".luau"), "w").write("\n".join(lines))
# A factory part that can't be shown on its own yet is simply a piece of the gun:
# it doesn't come off, and its slots are the gun's.
for g in guns.values():
    for path, pid in list(g["factory"].items()):
        if parts[pid]["made"] or g["art"].get(pid):
            continue
        assert "/" not in path and not any(q.startswith(path + "/") for q in g["factory"]), f"{pid} has parts on it"
        del g["factory"][path]
        host = g["slots"].pop(path)
        for name, s in parts[pid]["slots"].items():
            if name in g["slots"]:
                continue
            at = [a + b for a, b in zip(host["at"], s["at"] or GUESS.get(name, (0, 0, 0)))]
            more, also = (host["codes"], host["kinds"]) if name == path else ([], [])
            g["slots"][name] = s | {"at": at, "mark": None, "must": False, "codes": list(dict.fromkeys(s["codes"] + more)), "kinds": list(dict.fromkeys(s["kinds"] + also))}
# The sights beside the main one, on rails that came with such a part. Irons and
# front sights that stand alone go where there is rail under them.
for gid, g in guns.items():
    slots = g["slots"]
    optic = slots.get("optic")
    if optic and optic["at"] and "rail" not in optic and "RAIL" in optic["codes"] and g["class"] != "pistol":
        rail = rail_at(gid, optic["at"][0])
        if rail:
            along(slots, rail, optic["at"])
    for name, at in RAIL_ENDS.get(gid.split("_")[0], {}).items():
        slots[name]["at"] = [at, 0, slots[name]["at"][2]]
lines = [HEAD + 'local Types = require("../Types")\n\nlocal guns: { [string]: Types.GunSlots } = {']
for gid, g in guns.items():
    lines.append(f'\t{gid} = {{\n\t\tclass = "{g["class"]}",\n\t\tcaliber = "{g["caliber"]}",\n\t\tfamily = {strings(g["family"])},\n\t\tslots = {{')
    lines += [f"\t\t\t{slot_text(n, s)}," for n, s in g["slots"].items()]
    lines.append("\t\t},\n\t\tfactory = { " + ", ".join(f'["{k}"] = "{v}"' for k, v in sorted(g["factory"].items())) + " },")
    if g["tube"]:
        lines.append("\t\ttube = true,")
    shift = SHIFT.get(gid.split("_")[0])
    post = point(rig(gid + "_v2"), ["FrontPost"])
    if post and g["class"] != "pistol":
        lines.append(f"\t\tpost = {num(post[2] / 1000 * STUDS)},")
    if shift:
        lines.append("\t\tshift = { " + ", ".join(f'["{k}"] = {vec(v)}' for k, v in shift.items()) + " },")
    lines.append("\t\tart = { " + ", ".join(f"{k} = {strings(v)}" for k, v in sorted(g["art"].items()) if v) + " },\n\t},")
lines.append("}\n\nreturn guns\n")
open(os.path.join(OUT, "Guns.luau"), "w").write("\n".join(lines))
# For checking: what the list says fits each gun, in game ids.
json.dump({g["id"]: sorted(CLEAN[i] for i in g["parts"]) for g in data["guns"]}, open("/tmp/gunsmith_expected.json", "w"))
print(len(parts), "parts,", sum(p["made"] for p in parts.values()), "with a model,", len(guns), "guns")
