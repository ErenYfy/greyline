# The map

Halvard follows `docs/halvard-map-plan.png`. The whole layout (roads, canal, spawns, extracts) is in `src/shared/Map/Plan.luau`. The gas station, the town, the apartment blocks, the rail yard, the factory, the docks, the town bridge, the east bridge, the sawmill, the radio hill and the south checkpoint are built, and so is what lies between them: roads, woods and fields, the border fence with its signs, and the canal weir (`Map.between`).

## How it works

- An area is plain data: `Areas/GasStation.luau` writes walls, props, lights and marks into a `Sketch`. The server, the specs and the offline preview all read that same data.
- Walls, floors and roads are parts with tiling surfaces (`Surfaces.luau`). Everything else is a prop, one Blender model used many times.
- `server/Map` makes the ground and the areas when the server starts; `shared/Map/Builder` turns a sketch into parts, there and for the hideout. `client/Grass` grows grass near the camera only, so it costs no network traffic.
- Models and pictures are not uploaded yet. Until they are, the server leaves props out and lists them in one warning.

- `Shell:close` hands a finished building to `Dress.luau`, which adds what every house needs from what it already knows: a frame with glass in each window (some broken or boarded), doors that open, rubble under knocked-through walls, plinth, bands, a pitched roof if asked for, ceilings, lamps and dirt. Options are in `Shell.Options`. In an area you only add what is special: signs (`hang`), wall paint (`paint`), floor coverings (`lay`), columns, furniture.
- A window needs a prop called `window_<style>_<width>x<height>`; the sizes are the list `WINDOWS` in `tools/map/props_town.py`. A size that isn't there stays an empty hole. Every size needs its twin ending in `_broken`, which takes its place when the glass is shot.
- Every `light` can be shot out if a model from `Fragile.LAMPS` is within 3 studs of it. Add a new kind of lamp to that list.
- When the models go up: `exact` and `window` props need precise collision, and the trees' own meshes don't collide at all (`Map/Builder` puts an invisible trunk there).

- `Areas/Places.luau` holds the sixteen small places between the areas (a wreck, a barn, a burial ground), each its own small area. Where they lie and how high is in `Plan.places`, which also levels the ground there and keeps trees off. To move one, change its numbers there.
- `Stories.luau` lists the posters, notes and painted words on the walls of the finished areas. They tell the story of the traders' quests (`Progress/QuestList`), so keep the two in step.

## Tagged parts other systems read

| Tag | Attributes | Where |
| --- | --- | --- |
| `PlayerSpawn` | | on the ground, facing the middle of the map |
| `Extract` | `Id` | the part's box is the zone |
| `EnemySpawn` | `Zone`, `Danger`, optional `Kind` (a boss's place or `lookout`, see SYSTEMS.md) | on the ground |
| `EnemyPatrol` | `Zone` | doorways, rooms, yards |
| `LootPoint` | `Zone`, `Kind` | where the item lies, or the middle of a container's front |
| | `Space` | loose things only: a spot on a table, a bed or a shelf. Long, high and wide in studs, the part stands exactly there (middle of the underside, long side along X); only what fits turns up |
| `QuestSpot` | `Id` | where something can be left |
| `DoorPoint` | `Prop`, `Key`, `Ajar`, `Swing` | the hinge of a door; `Key` when it is locked |
| `Fire` | `Size` | a fire that burns and lights its surroundings, and that enemies warm up at (up to size 1.4); with `Lit` it adds no light of its own; `Sketch:fire(x, y, z)` also puts the drum there |
| `Iron` | `High`, `Up` | a rail that hangs from two chains: the Foreman strikes it to count his guards. `High` is how far it hangs above the floor, `Up` how long the chains are; he stands behind the part (its +Z side), or in front if there is no floor, which needs about 3 studs of free floor |

## Areas that are laid out but not built

- All of this is the old map. It is only built, and only has its edge, grass and canal, when Workspace names no other part in `Places` (`shared/Map/Here`). The new town is a model that stands in the place already.
- `Map.areas` is what the server builds. `Map.planned` is laid out and checked, but not in the game. `Map.between` holds what lies between the areas and is built too: `Roads` (markings and railway track), `Woods` (forest, hedges, field walls) and `Border` (the fence and signs at the edge, the canal weir).
- `Shell.luau` writes a building with several floors: outer and inner walls with doors and windows, stairs, and holes in the floor. `Shell.yard` does the open ground.
- `Wanted.luau` lists models that a layout uses but nobody has made yet, with their size in studs. When you make one, add it to the props and take it off this list.
- `tests/layout.spec.luau` walks every planned area on foot, floor by floor: loot, quests and patrols are reachable, locked rooms stay shut without the key, yards have cover, nothing stands in a wall.
- To draw the floor plans and print the models each area needs:

```
lune run tools/map/layout mapout
python3 tools/map/floorplan.py mapout
```

- `Hall.luau` dresses big halls: roof trusses, skylights, hanging lamps, dirt, weeds. `Dice.luau` gives random numbers that are the same every time, so clutter never moves between two runs. `Bank.luau` grows reeds and weeds along the canal.

To build one: make its missing models, dress it, then move it from `Map.planned` to `Map.areas`.

## Adding an area

1. Add its yard to `Plan.pads`, write `Areas/<Name>.luau`, and add it to the list in `Map/init.luau`.
2. `lune run tests/run map` walks through the station, `lune run tests/run layout` through all areas with several floors: every room, patrol point and loot spot must be reachable on foot, and loot must lie on something.
3. Look at it without Studio (needs Python 3.11 with `bpy numpy scipy pillow`):

```
python tools/map/textures.py mapout/tex
python tools/map/labels.py mapout/pic
python tools/map/labels_rail.py mapout/pic
python tools/map/panels.py mapout/pic
python tools/map/labels_water.py mapout/pic
python tools/map/labels_story.py mapout/pic
lune run tools/map/dump mapout
python tools/map/render.py mapout Gasstation all
```

`dump` takes an area's name as a second argument and then draws that area with what stands around it. To see single models side by side: `python tools/map/look.py mapout locomotive,boxcar out.png`.

A shot can also be numbers: `"look=8,6,22:-42,9,-6:64"` (eye, target, angle; `:in` after it for a room).

The hideout is drawn the same way: `lune run tools/map/hideout mapout Hideout workbench=3 server=0` (or `start`, `half`, `full` for all of them), then `render.py mapout Hideout all`. `off` shows it without power, `open` from above.

New props go in `tools/map/props.py`, `props_town.py` for houses and streets, `props_rail.py` for the rail yard, `props_factory.py` for the works (signs for both: `labels_rail.py`), `props_water.py` for boats, the docks and the bridge (signs: `labels_water.py`), `props_places.py` for the small places, boards, posters and painted words (pictures: `labels_story.py`), `props_hideout.py` and `props_home.py` for the hideout (signs, dials and screens: `panels.py`); run `catalogue.py` after. `export.py` saves them all as FBX.

## The open land, light, and measuring a fight

- `Areas/Fields.luau` stands between the areas: hay barns with loot, burnt farms, camps, boulders, trees, hay racks, road lamps. `Fields.clearings()` tells the woods where not to plant.
- `Lamps.luau` gives every outdoor lamp model its light. Place the model and nothing else. They are on while `Sky.dark` says so (night, thick fog); `Client/Nearby` lights those near the player.
- `lune run tools/map/fight mapout && python tools/map/fight.py mapout out.png` measures the whole map: how far one is seen, distance to cover, what each start sees, loot and enemies per area, empty land. Leaves count as open.
- `LIGHT=night|fog|rain|nightfog python tools/map/render.py …` draws an area in that light. `FIELD=x0,z0,x1,z1 lune run tools/map/dump mapout Field` writes a piece of the open land to draw.

## Keeping models light

`kit.py` gives a round thing only the sides it needs (`MISS`) and leaves the rounding off thin bars. Before placing a model dozens of times, check its triangles times its count: `look.py` prints them. Roblox draws distant models with less detail by itself. Leaving out furniture deep inside buildings isn't worth it, because the windows show nearly all of it.

## Looking at the whole map

`lune run tools/map/whole` takes about a minute. It walks the whole map on foot from every spawn and names ground nobody reaches, places nobody gets out of (at the canal that only means swimming), things of two areas that stand in each other, and faces at the same height that would flicker. Run it after changing where areas meet. `tools/map/dump <out> Whole` writes everything for a picture from above.
