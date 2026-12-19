"""Render cube-hand fabric and match the sleeve manifest to the finished tiles."""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent
OUT = ROOT / "gloves"
COLORS = {
    "glove_tan": (159, 125, 84),
    "glove_black": (43, 44, 44),
    "glove_olive": (87, 88, 55),
}
SIZE = 512


def bell(d, width):
    return np.exp(-(d / width)**2)


def box(x, y, w, h, r):
    """Signed distance and distance along one quadrant of a rounded seam."""
    u, v = abs(x) - w + r, abs(y) - h + r
    a, b = np.maximum(u, 0), np.maximum(v, 0)
    d = np.hypot(a, b) + np.minimum(np.maximum(u, v), 0) - r
    s = np.minimum(abs(x), w-r) + r*np.arctan2(a, b) + np.maximum(-v, 0)
    return d, s


def seam(d, s):
    # Recessed welt with raised thread and needle holes.
    t = s % 12 - 6
    thread = bell(d, 1.35) * bell(t**2, 19)
    return (.64*thread - .34*bell(d, 2.3)*bell(abs(t)-5, 1.6)
            - .23*bell(d, 2) + .09*bell(d+2.7, 1.3))


def surface():
    rng = np.random.default_rng(4307)
    shape = (SIZE, SIZE)

    def noise(n):
        samples = rng.standard_normal((n, n)).astype("f")
        # Wrap the interpolation halo so even broad mottling crosses the edges.
        tile = Image.fromarray(np.tile(samples, (3, 3)))
        return np.asarray(tile.resize((SIZE*3, SIZE*3), Image.Resampling.BICUBIC))[SIZE:-SIZE, SIZE:-SIZE]

    j, i = np.indices(shape, dtype=float)
    x, y = i-255.5, j-255.5
    grain = rng.standard_normal(shape)
    nap = noise(131)
    mottling = noise(16)
    u = x + 1.6*noise(7) + .32*nap
    v = y + 1.8*noise(8) + .32*grain
    phase = 2*np.pi/SIZE
    weave = (.085*np.cos(phase*(96*u+64*v)) * np.cos(phase*(32*u-80*v))
             + .045*np.sin(phase*(112*u-48*v)))
    cloth = 1 + .036*noise(5) + .033*mottling + .043*nap + weave
    # Gathered cloth between the finger seams and wrist binding.
    for k in (-112, 0, 112):
        line = u-k + .045*(v+150)
        cloth += (.15*bell(line+9, 8) - .36*bell(line, 6)
                  - .12*bell(line, 19))*bell(v+164, 57)
    for side in (-1, 1):
        for offset, slope in ((75, .32), (122, -.19), (148, -.27)):
            crease = v-offset-slope*(side*u-145) + 3*mottling
            cloth += (.13*bell(crease-9, 9)-.23*bell(crease, 7))*bell(u-side*164, 76)

    height = np.zeros(shape)
    detail = np.zeros(shape)

    def patch(d, s, tone, rise, stitch=True):
        mask = np.clip(.5-d/2, 0, 1)
        cloth[:] = cloth*(1-mask) + tone*mask
        height[:] += rise*np.clip(-d/9, 0, 1)
        detail[:] += -.39*bell(d, 3) - .19*bell(d-3, 9) + .18*bell(d+4, 2)
        if stitch:
            detail[:] += seam(d+10, s)

    suede = .91 + .045*nap + .025*mottling + .02*noise(43)
    # Side reinforcements, curved wrist band and bound knuckle carrier.
    for side in (-1, 1):
        patch(*box(u-side*215, v-120, 26, 43, 24), suede, 3)
    patch(*box(u, v-188-.00042*u**2, 229, 34, 32), suede+.55*weave, 5)
    arch = v+46-.00062*u**2
    d, s = box(u, arch, 226, 96, 53)
    patch(d, s, suede+.08, 6)
    detail += seam(d+19, s+6)
    for k in (-144, -48, 48, 144):
        dx = u-k-.045*arch
        d, _ = box(dx, arch, 45, 68, 34)
        dome = np.sqrt(np.clip(1-((dx/47)**4+(arch/71)**4), 0, 1))
        patch(d, 0, suede-.065+.17*dome+.26*weave, 3, False)
        height += 17*dome
        # Short pressed flex grooves on the lower half of each pad.
        for row in (23, 35):
            groove = arch-row+.009*dx**2
            detail += (.13*bell(groove-3, 2)-.29*bell(groove, 2.4))*bell(dx**2, 590)

    # Diffuse light on softened relief. Keep the perimeter plain woven fabric.
    for _ in range(10):
        for axis in (0, 1):
            height = (np.roll(height, 1, axis)+2*height+np.roll(height, -1, axis))/4
    dy, dx = np.gradient(height)
    light = (.48*dx+.72*dy+1)/np.sqrt(1+dx*dx+dy*dy)
    fade = np.clip((255.5-np.maximum(abs(x), abs(y)))/16, 0, 1)
    return 1 + fade*(cloth*(.47+.53*light)-1+detail) + .063*grain


def main():
    OUT.mkdir(exist_ok=True)
    manifest = ROOT / "sleeves.json"
    outfits = json.loads(manifest.read_text(encoding="utf-8"))
    sheet = Image.new("RGB", (3*SIZE+80, SIZE+80), "#191c20")
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.load_default(size=25)
    shade = surface()[..., None]
    means = {}
    for index, (name, rgb) in enumerate(COLORS.items()):
        pixels = np.clip(np.rint(rgb + (shade-1)*(np.array(rgb)*.85+17)), 5, 255).astype("uint8")
        means[name] = pixels.mean(axis=(0, 1))
        tile = Image.fromarray(pixels)
        tile.save(OUT / f"{name}.png")
        left = 20 + index*(SIZE+20)
        sheet.paste(tile, (left, 60))
        draw.text((left, 15), name, font=font, fill="#ecede8")
    sheet.save(OUT / "gloves-sheet.jpg", quality=96, subsampling=0)
    for outfit in outfits.values():
        if "gloveId" in outfit and outfit["gloveId"] is None:
            continue
        outfit["gloveId"] = min(means, key=lambda key: np.linalg.norm(means[key]-outfit["glove"]))
    manifest.write_text(json.dumps(outfits, indent=2)+"\n", encoding="utf-8")


if __name__ == "__main__":
    main()
