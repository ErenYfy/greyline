# The map

Halvard follows `docs/halvard-map-plan.png`. The whole layout (roads, canal, spawns, extracts) is in `src/shared/Map/Plan.luau`. Areas are built one at a time; the gas station is the first. All other areas are laid out (walls, routes, loot, enemies, quests) but not dressed yet.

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
| `DoorPoint` | `Prop`, `Key`, `Ajar`, `Swing` | the hinge of a door; `Key` when it is locked |

## Areas that are laid out but not built

- `Map.areas` is what the server builds. `Map.planned` is laid out and checked, but not in the game. `Map.between` holds what lies between the areas (`Roads`, `Woods`).
- `Shell.luau` writes a building with several floors: outer and inner walls with doors and windows, stairs, and holes in the floor. `Shell.yard` does the open ground.
- `Wanted.luau` lists models that a layout uses but nobody has made yet, with their size in studs. When you make one, add it to the props and take it off this list.
- `tests/layout.spec.luau` walks every planned area on foot, floor by floor: loot, quests and patrols are reachable, locked rooms stay shut without the key, yards have cover, nothing stands in a wall.
- To draw the floor plans and print the models each area needs:

```
lune run tools/map/layout mapout
python3 tools/map/floorplan.py mapout
```

To build one: make its missing models, dress it, then move it from `Map.planned` to `Map.areas`.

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
