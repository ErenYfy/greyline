# The map

Halvard follows `docs/halvard-map-plan.png`. The whole layout (roads, canal, spawns, extracts) is in `src/shared/Map/Plan.luau`. Areas are built one at a time; the gas station is the first.

## How it works

- An area is plain data: `Areas/GasStation.luau` writes walls, props, lights and marks into a `Sketch`. The server, the specs and the offline preview all read that same data.
- Walls, floors and roads are parts with tiling surfaces (`Surfaces.luau`). Everything else is a prop, one Blender model used many times.
- `server/Map` makes the ground and the areas when the server starts. `client/Grass` grows grass near the camera only, so it costs no network traffic.
- Models and pictures are not uploaded yet. Until they are, the server leaves props out and lists them in one warning.

## Tagged parts other systems read

| Tag | Attributes | Where |
| --- | --- | --- |
| `PlayerSpawn` | | on the ground, facing the middle of the map |
| `Extract` | `Id` | the part's box is the zone |
| `EnemySpawn` | `Zone`, `Danger`, optional `Kind` | on the ground |
| `EnemyPatrol` | `Zone` | doorways, rooms, yards |
| `LootPoint` | `Zone`, `Kind` | where the item lies, or the middle of a container's front |
| `QuestSpot` | `Id` | where something can be left |

## Adding an area

1. Add its yard to `Plan.pads`, write `Areas/<Name>.luau`, and add it to the list in `Map/init.luau`.
2. `lune run tests/run map` walks through it: every room, patrol point and loot spot must be reachable on foot, and loot must lie on something.
3. Look at it without Studio (needs Python 3.11 with `bpy numpy scipy pillow`):

```
python tools/map/textures.py mapout/tex
python tools/map/labels.py mapout/pic
lune run tools/map/dump mapout
python tools/map/render.py mapout Gasstation all
```

New props go in `tools/map/props.py`; run `catalogue.py` after. `export.py` saves them all as FBX.
