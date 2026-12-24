"""Measures the finished map as a place to fight, and draws what it finds.

    lune run tools/map/fight mapout
    python tools/map/fight.py mapout [picture.png]

Heights come from the same boxes the walking checks use. Leaves count as open,
because enemies see through them, so real sightlines in the woods are shorter.
"""
import json
import sys
from pathlib import Path

import numpy as np
from scipy import ndimage

D = json.loads((Path(sys.argv[1]) / "fight.json").read_text())
CELL, HALF, N = 2, 1000, 1000
EYE, CHEST = 4.8, 3.4
RUN = 14  # studs a second, walking and sprinting mixed

ground = np.kron(np.array(D["ground"])[:-1, :-1], np.ones((8 // CELL, 8 // CELL)))
centre = np.arange(N) * CELL - HALF + CELL / 2
top = np.full((N, N), -99.0)  # what stands on the ground
roof = np.zeros((N, N), bool)
for x, y, z, hx, hy, hz, c, s in D["boxes"]:
    reach = abs(hx * c) + abs(hz * s) + 1, abs(hx * s) + abs(hz * c) + 1
    a, b = np.searchsorted(centre, [x - reach[0], x + reach[0]])
    e, f = np.searchsorted(centre, [z - reach[1], z + reach[1]])
    if a >= b or e >= f:
        continue
    dx, dz = np.meshgrid(centre[a:b] - x, centre[e:f] - z)
    grow = CELL / 2
    over = (abs(dx * c - dz * s) <= max(hx, grow)) & (abs(dx * s + dz * c) <= max(hz, grow))
    g = ground[e:f, a:b]
    stands = over & (y - hy < g + 2.4) & (y + hy > g + 0.9)
    top[e:f, a:b] = np.where(stands, np.maximum(top[e:f, a:b], y + hy), top[e:f, a:b])
    roof[e:f, a:b] |= over & (y - hy > g + 6)
high = top - ground
blocked, cover = high > 0.9, high > 2.2
inland = np.abs(centre) < HALF - 30
outdoors = ~blocked & ~roof & (ground > -4) & inland[:, None] & inland
far = ndimage.distance_transform_edt(~cover) * CELL  # studs to the nearest cover


def cell(x, z):
    return int(np.clip((z + HALF) // CELL, 0, N - 1)), int(np.clip((x + HALF) // CELL, 0, N - 1))


solid = np.maximum(top, ground)


def views(rows, cols, rays=48, reach=700):
    """How far a standing man can be seen, for each point and direction."""
    steps = np.arange(1, reach // CELL + 1)
    seen = np.zeros((len(rows), rays), np.float32)
    eye = (ground[rows, cols] + EYE)[:, None]
    for k in range(rays):
        a = 2 * np.pi * k / rays
        r = np.round(rows[:, None] + np.sin(a) * steps).astype(int)
        c = np.round(cols[:, None] + np.cos(a) * steps).astype(int)
        inside = (r >= 0) & (r < N) & (c >= 0) & (c < N)
        r, c = np.clip(r, 0, N - 1), np.clip(c, 0, N - 1)
        rise = (solid[r, c] - eye) / (steps * CELL)
        horizon = np.maximum.accumulate(np.concatenate([np.full((len(rows), 1), -9.0), rise[:, :-1]], 1), 1)
        shown = inside & ((ground[r, c] + CHEST - eye) / (steps * CELL) > horizon) & ~blocked[r, c]
        seen[:, k] = np.where(shown, steps * CELL, 0).max(1)
    return seen


def clear(p, q):
    """Can someone standing at p see someone standing at q?"""
    (r0, c0), (r1, c1) = cell(*p), cell(*q)
    n = max(abs(r1 - r0), abs(c1 - c0), 1)
    t = np.arange(1, n) / n
    r, c = np.round(r0 + (r1 - r0) * t).astype(int), np.round(c0 + (c1 - c0) * t).astype(int)
    a, b = ground[r0, c0] + EYE, ground[r1, c1] + CHEST
    return bool((solid[r, c] < a + (b - a) * t).all())


marks = D["marks"]
of = lambda tag: [m for m in marks if m["tag"] == tag]
spot = lambda m: (m["at"][0], m["at"][2])
gap = lambda p, q: float(np.hypot(p[0] - q[0], p[1] - q[1]))
spawns, exits = [spot(m) for m in of("PlayerSpawn")], [(m["about"]["Id"], spot(m)) for m in of("Extract")]
enemies, loot, quests = of("EnemySpawn"), of("LootPoint"), of("QuestSpot")

print("AREAS (outdoors; sight = half of all directions are open this far,\nopen>350 = share of directions, cover = distance to the nearest)")
print(f"{'':18}{'sight p50':>10}{'p90':>6}{'max':>6}{'open>350':>10}{'cover p90':>11}{'max':>6}{'enemies':>9}{'danger':>8}{'loot':>6}{'worth':>9}{'exit':>6}{'spawn':>7}")
for zone, b in D["bounds"].items():
    r0, c0 = cell(b["x0"], b["z0"])
    r1, c1 = cell(b["x1"], b["z1"])
    box = np.zeros((N, N), bool)
    box[r0:r1, c0:c1] = True
    rows, cols = np.nonzero(box & outdoors)
    pick = np.random.default_rng(1).permutation(len(rows))[:350]
    seen = views(rows[pick], cols[pick])
    longest, wide = np.median(seen, 1), (seen > 350).mean(1)
    f = far[box & outdoors]
    ours = [m for m in enemies if m["zone"] == zone]
    here = [m for m in loot if m["zone"] == zone]
    worth = sum(D["loot"].get(m["about"]["Kind"], 0) for m in here)
    mid = ((b["x0"] + b["x1"]) / 2, (b["z0"] + b["z1"]) / 2)
    danger = np.mean([m["about"].get("Danger", 0) for m in ours]) if ours else 0
    print(f"{zone:18}{np.median(longest):10.0f}{np.percentile(longest, 90):6.0f}{longest.max():6.0f}{wide.mean():10.0%}"
          f"{np.percentile(f, 90):11.0f}{f.max():6.0f}{len(ours):9}{danger:8.2f}{len(here):6}{worth:9.0f}{min(gap(mid, e) for _, e in exits):6.0f}{min(gap(mid, s) for s in spawns):7.0f}")

print("\nSTARTS")
for i, s in enumerate(spawns):
    others = sorted((gap(s, o), clear(s, o)) for j, o in enumerate(spawns) if j != i)
    near = sorted((gap(s, spot(m)), m["zone"], clear(s, spot(m))) for m in enemies)
    r, c = cell(*s)
    look = views(np.array([r]), np.array([c]))[0]
    way = sorted((gap(s, e), n) for n, e in exits)
    first = min((gap(s, spot(m)), m["zone"]) for m in loot)
    print(f"{i + 1} {s}: next start {others[0][0]:.0f}{' IN SIGHT' if any(v and d < 500 for d, v in others) else ''}, enemy {near[0][0]:.0f} in {near[0][1]}"
          f"{' IN SIGHT' if near[0][2] else ''}, cover {far[r, c]:.0f}, seen from {look.max():.0f}, open directions {(look > 200).mean():.0%},"
          f" loot {first[0]:.0f} in {first[1]}, ways out {way[0][1]} {way[0][0]:.0f} / {way[1][1]} {way[1][0]:.0f}")

print("\nWAYS OUT")
for name, e in exits:
    r, c = cell(*e)
    look = views(np.array([r]), np.array([c]))[0]
    print(f"{name:18}cover {far[r, c]:4.0f}, open directions >200: {(look > 200).mean():4.0%}, longest {look.max():.0f}, nearest start {min(gap(e, s) for s in spawns):.0f}")

# Empty land: nothing to find, meet or do within a walk, and ground without cover.
want = np.ones((N, N), bool)
for m in loot + enemies + quests + of("EnemyPatrol"):
    want[cell(*spot(m))] = False
bored = ndimage.distance_transform_edt(want) * CELL
land = outdoors.copy()


def worst(field, limit, count=12, apart=110):
    f, found = np.where(land, field, 0).copy(), []
    while len(found) < count and f.max() > limit:
        r, c = np.unravel_index(f.argmax(), f.shape)
        found.append((round(float(centre[c])), round(float(centre[r])), round(float(f[r, c]))))
        k = apart // CELL
        f[max(0, r - k):r + k, max(0, c - k):c + k] = 0
    return found


print("\nNO COVER within (x, z, studs):", worst(far, 28, 24))
print("share of open ground more than 30 studs from cover:", f"{(far[land] > 30).mean():.1%}")
print("NOTHING TO DO within (x, z, studs):", worst(bored, 170, 14, 200))
print("loot kinds:", {k: round(v) for k, v in D["loot"].items()})

if len(sys.argv) > 2:
    from PIL import Image, ImageDraw
    im = np.zeros((N, N, 3), np.uint8) + np.uint8([196, 204, 186])
    heat = np.clip((far - 14) / 40, 0, 1)[..., None]
    im = (im * (1 - heat) + np.array([222, 70, 40]) * heat).astype(np.uint8)
    im[bored > 170] = (im[bored > 170] * 0.7 + np.array([60, 60, 190]) * 0.3).astype(np.uint8)
    im[roof] = (120, 120, 130)
    im[cover] = (40, 52, 40)
    pic = Image.fromarray(im).resize((1400, 1400))
    d = ImageDraw.Draw(pic)
    at = lambda p: ((p[0] + HALF) * 0.7, (p[1] + HALF) * 0.7)
    for p, c, k in [(spot(m), (230, 170, 0), 2) for m in loot] + [(spot(m), (200, 0, 0), 5) for m in enemies] + [(s, (0, 90, 255), 9) for s in spawns] + [(e, (0, 160, 60), 9) for _, e in exits]:
        x, y = at(p)
        d.ellipse([x - k, y - k, x + k, y + k], fill=c)
    pic.save(sys.argv[2])
