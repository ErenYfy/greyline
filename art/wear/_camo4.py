"""Original field fabrics and panel details for batch 4."""
from copy import deepcopy
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

from _template import LAYOUT, face, field
from _uniform import save

# Torso, sleeves, trousers. Repeated materials share the same dye recipe.
SETS = {
    "op_mtp": ("mtp", "mtp", "mtp"),
    "op_mtp_combat": ("mtp", "mtp", "mtp"),
    "op_woodland": ("wood", "wood", "wood"),
    "op_flecktarn": ("fleck", "fleck", "fleck"),
    "op_digital_flora": ("pixel", "pixel", "pixel"),
    "op_desert_tan": ("tan", "tan", "mtp"),
    "op_ranger_green": ("ranger", "ranger", "khaki"),
    "op_black": ("black", "black", "black"),
    "drifter_hoodie": ("wood", "wood", "denim"),
    "drifter_tracksuit": ("navy", "navy", "pixel"),
    "drifter_workwear": ("ochre", "ochre", "mtp"),
}
DYES = {
    "mtp": [(152,139,102), (119,119,80), (174,151,110), (92,98,63),
            (105,80,54), (202,185,144)],
    "wood": [(120,131,84), (66,85,54), (97,74,54), (39,42,33)],
    "fleck": [(83,94,58), (117,127,81), (52,69,45), (111,70,47), (37,41,33)],
    "pixel": [(81,97,57), (57,77,46), (111,124,75), (41,52,37)],
    "black": [(35,37,39)], "tan": [(161,131,91)], "ranger": [(83,91,70)],
    "khaki": [(147,135,99)], "navy": [(47,59,76)], "ochre": [(152,99,55)],
    "denim": [(59,78,94)],
}


def textile(key, rng, w, h, tile=False):
    colors = DYES[key]
    scale = 4 if tile else 1
    step = 2*scale if key == "pixel" else 1
    w, h = w//step, h//step
    rgb = np.full((h, w, 3), colors[0], dtype="uint8")

    def noise(size):
        return field(rng, w, h, size*scale/step, tile=True)

    for i, dye in enumerate(colors[1:]):
        if key == "fleck":
            # Round overlapping droplets, with density controlled by a larger field.
            density = noise(10)
            dots = Image.new("L", (w, h))
            pen = ImageDraw.Draw(dots)
            for x, y in rng.integers((w, h), size=(int(w*h/(10*scale**2)), 2)):
                if density[y, x] < (-.45, -.25, .48, .64)[i]:
                    continue
                r = rng.uniform(.7, 2.7)*scale
                for u in (x, x-w, x+w):
                    for v in (y, y-h, y+h):
                        if -r <= u < w+r and -r <= v < h+r:
                            pen.ellipse((round(u-r), round(v-r), round(u+r), round(v+r)), 255)
            mask = np.asarray(dots) > 0
        else:
            size = (13, 10, 8, 7, 5)[i]
            n = noise(size) + .5*noise(size/2) + .27*noise(size/4) + .10*noise(2)
            mask = n > (0, .48, .86, 1.02, 1.36)[i]
        rgb[mask] = dye
    # Muted printed dyes leave headroom for the highlights on folded fabric.
    if len(colors) > 1:
        rgb = (.78*rgb + .22*np.mean(colors, axis=0)).astype("uint8")
    return Image.fromarray(rgb.repeat(step, 0).repeat(step, 1))


def relief(im, rng, torso, pants, front, dirty):
    """Light tapered folds across the bias of the cloth, keeping hard pieces rigid."""
    w, h = im.size
    y, x = np.mgrid[:h, :w]
    noise = lambda size: field(rng, w, h, size)
    edge = np.minimum(x, w-1-x)
    light = 4*noise(19) + 1.8*noise(5) + 2.2*np.cos((x+2*y)*np.pi/2)
    light -= 25*np.exp(-edge/5) + 18*np.exp(-np.minimum(y,h-1-y)/4)
    light += 6*np.sin((x+3)*np.pi/w)
    rgb = np.asarray(im, float)
    if h == 128:
        folds = np.zeros_like(light)
        ripple = .48*noise(8)
        # Alternating compression ridges, long through the waist, short at joints.
        anchors = [10, 32, 63, 78, 89, 99, 108, 116] if torso else [9, 33, 47, 56, 67, 83, 91, 99, 113]
        for reverse in (False, True):
            u = w-1-x if reverse else x
            for i, at in enumerate(anchors):
                length = w*rng.uniform(.25, .61)
                slope = rng.choice([-1,1])*rng.uniform(.09, .40)
                curve = at+rng.uniform(-4,4)+slope*u+1.65*np.sin(u/11+rng.uniform(0,6))
                v = (y-curve+ripple)/rng.uniform(1.45,3.8)
                ridge = 22*np.exp(-((v+1.32)/1.2)**2)-38*np.exp(-v*v)
                folds += ridge*np.exp(-(u/length)**2)
        if not torso and pants:
            folds[y>=102] = 0
            if front:
                radius = ((x-31.5)/22)**4+((y-67)/23)**4
                folds[radius<1] *= .08
                light += np.where(radius<1, 15-(x-25)**2/34-(y-59)**2/42, 0)
                light -= 22*np.exp(-((radius-1.25)/.4)**2)
            light -= 18*np.exp(-((y-104)/3)**2)
        if torso and pants:
            folds[y<27] = 0
            light -= 24*np.exp(-((y-27)/3)**2)
        if torso and front and not pants:
            folds[:,57:71] *= .22
        light += 50*np.tanh(folds/50)
        wear = .12 if torso else np.exp(-((y-(68 if pants else 106))/16)**2)
    else:
        wear = .1
    dust = np.clip(noise(10)+.38*noise(3)-(.35 if dirty else .88),0,1)
    amount = dust*((.36 if dirty else .045)+.21*wear)
    rgb += (np.array([142,115,84])-rgb)*amount[...,None]
    rgb += light[...,None]*(.42+rgb/218)
    return Image.fromarray(np.clip(rgb,0,255).astype("uint8"))


def details(im, key, part, side, pants, style, rng):
    torso, front, outer = part == "T", side == "F", side == part
    dirty = style.startswith("drifter")
    w, h = im.size
    if dirty and torso and not pants:
        im = face(style.split("_")[1], part, side, False, im, rng, raw=True)
        return relief(im, rng, torso, pants, front, dirty)

    d = ImageDraw.Draw(im, "RGBA")
    line, box, poly = d.line, d.rectangle, d.polygon
    low, high = (5, 5, 4, 108), (246, 232, 202, 49 if key != "black" else 25)
    trim = tuple((np.mean(DYES[key], axis=0)*.74).astype(int).tolist())
    ink = (17, 17, 16)

    def seam(x, y, a, b):
        dx, dy = int(x == a), int(y == b)
        line((x, y, a, b), low)
        line((x+dx, y+dy, a+dx, b+dy), high)
        for t in range(1, max(a-x, b-y), 4):
            u, v = x+t*dy-2*dx, y+t*dx-2*dy
            line((u, v, u+dy, v+dx), high)

    def snap(x, y):
        d.ellipse((x-2,y-2,x+2,y+2), ink, low)
        line((x-1,y-1,x+1,y-1), (174,166,140,165))
        line((x,y,x+1,y), trim)

    def pocket(y, arm=False, chest=None):
        a, b = (11, 52) if arm else (6, 57)
        if chest is not None:
            a, b = chest, chest+38
        end = y+38
        flap = im.crop((a, y, b+1, end+1)).transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        for pad in range(5, 0, -1):
            d.rounded_rectangle((a-pad,y,b+pad,end+pad+2),5,(0,0,0,30))
        d.rounded_rectangle((a-2, y, b+2, end+3), 4, low)
        im.paste(flap, (a, y))
        seam(a+2, y, a+2, end)
        seam(b-1, y, b-1, end)
        seam(a, end, b, end)
        if arm:
            d.rounded_rectangle((a+6, y+12, b-6, end-4), 2, trim, low)
            for j in range(y+14, end-5, 2):
                line((a+8, j, b-8, j), (0, 0, 0, 39))
        else:
            mid = (a+b)//2
            box((mid-5, y+10, mid+5, end-2), (0,0,0,57))
            seam(mid-5, y+10, mid-5, end)
            seam(mid+6, y+10, mid+6, end)
        for j in range(6):
            line((a,y+9+j,b,y+9+j), (0,0,0,152-25*j))
        line((a+1,y+1,a+1,end-1), high)
        box((a, y, b, y+8), (*trim, 78))
        seam(a, y+8, b, y+8)
        line((a, y, b, y), high)
        if not arm:
            for x in (a+6,b-6):
                snap(x,y+4)

    if h == 64:
        if torso and side == "U" and not pants:
            d.ellipse((20, 0, 107, 63), trim, low, 2)
            d.ellipse((25, 4, 102, 59), ink, high)
        elif not torso and side == "D" and pants:
            box((0, 0, 63, 63), ink)
            for y in range(3, 60, 9):
                line((3, y, 31, y+5, 60, y), (45, 43, 38), 5)
                line((4, y-2, 31, y+3, 59, y-2), high)
        elif side == "U":
            if style == "drifter_tracksuit" and not pants:
                box((0, 0, 63, 63), (129, 46, 38))
            seam(0, 31, w-1, 31)
    elif torso and pants:
        if front:
            seam(64, 24, 64, 101)
        if side == "B":
            for start in (14,76):
                pocket(42, chest=start)
        box((0, 4, w, 26), ink)
        box((0, 6, w, 22), (52, 48, 39) if key != "black" else (30, 30, 29))
        seam(0, 21, w, 21)
        for x in range(10, w, 33):
            box((x, 2, x+7, 26), trim, low)
            seam(x+2, 3, x+2, 25)
        if front:
            d.rounded_rectangle((49, 5, 79, 24), 3, ink, (98, 94, 80), 2)
            box((55, 10, 73, 18), (60, 59, 52))
            line((68, 14, 78, 14), high, 2)
    elif torso:
        line((0, 19, w//2, 26, w, 19), low, 2)
        line((0, 21, w//2, 28, w, 21), high)
        for x in (7, w-8):
            seam(x, 23, x, 119)
        if front:
            if style != "op_mtp_combat":
                for start in (12,77):
                    pocket(32, chest=start)
            for x in (54,72):
                line((x,0,x,115),(0,0,0,52),3)
            box((57, 0, 70, 114), (*trim, 152))
            seam(57, 0, 57, 114)
            seam(70, 0, 70, 114)
            box((62, 0, 65, 113), ink)
            for y in range(15, 113, 3):
                line((62, y, 65, y+1), high)
            poly([(36, 0), (92, 0), (64, 19)], ink)
            for x, a in [(29, 48), (99, 80)]:
                poly([(x, 0), (a, 0), (64, 18), (x, 11)], trim)
                line((x, 0, x, 11, 64, 18), high)
            d.rounded_rectangle((61, 17, 66, 27), 1, ink, (109, 105, 92))
        seam(0, 119, w, 119)
        seam(0, 125, w, 125)
    elif not pants:
        seam(4, 0, 4, 103)
        if front and not dirty:
            line((6,0,19,10,57,14), low, 2)
            line((6,2,19,12,57,16), high)
        if style == "drifter_tracksuit":
            box((0, 0, w, 29), (129, 46, 38))
            box((0, 30, w, 33), (204, 198, 173))
            if outer:
                box((25, 34, 34, 97), (176, 171, 151))
        if style == "drifter_workwear":
            box((0, 72, w, 82), (116, 86, 42))
            box((0, 74, w, 80), (175, 172, 148))
        if outer and not dirty:
            pocket(9, True)
        if side == "B" and style != "drifter_tracksuit":
            d.rounded_rectangle((8, 51, 55, 86), 9, (*trim, 105), low)
            seam(15, 55, 48, 55)
            seam(15, 82, 48, 82)
        box((0, 97, w, 105), (*trim, 80))
        seam(0, 97, w, 97)
        seam(0, 104, w, 104)
        if outer:
            d.rounded_rectangle((14,96,47,104), 2, trim, low)
            line((16,97,45,97), high)
            snap(41,100)
    else:
        if outer:
            seam(31, 0, 31, 101)
            pocket(4)
        if front:
            u = 0 if part == "R" else 63
            sign = 1 if u == 0 else -1
            for j, color in enumerate((low, low, high)):
                line((u,22+j,u+16*sign,17+j,u+30*sign,j),color)
            inner = 60 if u == 0 else 3
            seam(inner, 0, inner, 100)
        if not dirty:
            for y in (52, 77):
                box((0, y, 63, y+6), trim, low)
                line((0, y+1, 63, y+1), high)
        if front:
            d.rounded_rectangle((7, 44, 56, 94), 11, low)
            d.rounded_rectangle((9, 44, 54, 91), 10, trim, low, 2)
            if not dirty:
                poly([(14, 56), (22, 48), (41, 48), (49, 56), (45, 79),
                      (38, 86), (25, 86), (18, 79)], (43, 43, 39), ink)
                line((14, 56, 22, 48, 41, 48, 49, 56), high, 2)
                for x in (15,48):
                    snap(x,52)
                    snap(x,82)
                for y in range(55, 80, 7):
                    line((21, y, 32, y+3, 43, y), ink, 3)
                    line((21, y+2, 32, y+5, 43, y+2), high)
            else:
                seam(15, 49, 48, 49)
                seam(15, 85, 48, 85)
        box((0, 102, 63, 127), ink)
        box((0, 106, 63, 121), (47, 39, 32) if key != "black" else (29, 30, 31))
        seam(0, 100, 63, 100)
        if not front:
            for x in (9,48):
                line((x,106,x+4,119),low,3)
                line((x+1,106,x+5,119),high)
            line((0,116,31,113,63,116),low,2)
            line((0,118,31,115,63,118),high)
            if side == "B":
                box((26,103,37,115), ink)
                seam(28,104,28,114)
                seam(35,104,35,114)
        line((0,121,63,121),high)
        if front:
            for x in (14,49):
                for y in (108,115):
                    snap(x,y)
            box((17, 105, 46, 119), (27, 24, 22))
            for y in (106, 111):
                line((17, y, 46, y+6), (86, 80, 68), 2)
                line((17, y+6, 46, y), (66, 61, 53), 2)
        for x in range(0, 64, 7):
            box((x, 124, x+3, 127), (40, 39, 36))

    panel = relief(im, rng, torso, pants, front, dirty)
    if not torso and not pants and side != "U":
        # Continue the printed cloth straight through the wrist seam.
        band = (0, 0 if side == "D" else 106, 64, h)
        panel.paste(panel.crop(band).point(lambda c: .65*c), band)
    return panel


def make(script):
    name = Path(script).resolve().parent.name
    top, sleeve, legs = SETS[name]
    maps = []
    for pants in (False, True):
        rng = np.random.default_rng(list(name.encode()) + [int(pants)])
        atlas = Image.new("RGBA", (585, 559))
        for part, faces in LAYOUT.items():
            key = legs if pants else top if part == "T" else sleeve
            width = 128 if part == "T" else 64
            # The old solid combat torso consumed no print noise. Keep its folds
            # and the subsequent sleeve panels on their original random stream.
            print_rng = deepcopy(rng) if name == "op_mtp_combat" and part == "T" and not pants else rng
            strip = textile(key, print_rng, 128+2*width, 128)
            offsets = dict(R=0, F=64, L=64+width, B=128+width)
            for side, xy in faces.items():
                if side in "UD":
                    im = textile(key, print_rng, width, 64)
                else:
                    x = offsets[side]
                    im = strip.crop((x, 0, x+(width if side in "FB" else 64), 128))
                atlas.paste(details(im, key, part, side, pants, name, rng), xy)
        maps.append(atlas)
    save(script, *maps)
