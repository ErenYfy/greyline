# Who builds what

Each system owns its files. Only its owner edits them. Systems meet at the types and functions listed here, so they can be built at the same time.

## Shared by everyone (base thread owns it, ask before changing)

- `src/shared/Items/Types.luau`: what an item is, and how a saved item looks. New items go in a new file next to it, plus one line in `Items/init.luau`.
- `src/shared/Net.luau`: remote names. Each system adds its own lines.
- `src/raid/*/init.*.luau`: start-up. Each system adds one `start()` line.
- `src/shared/Core`: small tools with specs.

## Systems

| System | Owns | Gives to others | Needs |
| --- | --- | --- | --- |
| Guns and movement | `shared/Guns`, `shared/View`, `shared/Movement`, `client/Gun*`, `client/Mover`, `server/GunServer` | `GunServer.onHit`, `.onShot`, `.shoot` (enemies), `.lower` (hands busy) | Items |
| Inventory, loot and saves | `shared/Inventory`, `server/InventoryServer`, `server/Saves`, `server/Loot` | `InventoryServer.person`, `.touched` (after you change an item), `.open` (something to search), `.die`, `.extract`; `Saves.data` | Items |
| Health and damage | `shared/Health`, `server/Health`, `client/Health` | `Health.add`, `.setArmor`, `.patch` (enemies), `.hit` and `.damage`, `.onHurt`, `.onDeath`, `.alive`, `.condition`; character attributes `HurtSpeed`, `HurtNoSprint`, `HurtShake`, `HandsBusy`. Bodies stay in `workspace.Bodies` | `GunServer.onHit`, `InventoryServer`, Items (`armor`, `medical`, `food`) |
| AI | `shared/Ai`, `server/Ai` | `Ai.hear(position, loudness, by)` for any noise (`Senses.LOUDNESS` has the usual ones) | `Health`, `GunServer`, `InventoryServer.open`, tagged parts from the map (below) |
| Soldiers from outside | `server/Carry`, `shared/View/CarryPose`, `client/Look` | gun in both hands, crouched legs, looking up and down, for players and enemies | Character attributes `Holding`, `Crouched`, `Pitch`, `Low`, `Reloading`, `HandsBusy` |
| Menus | `shared/Menu`, `client/InventoryScreen`, `client/Interact` | `Interact.nearby`, colours in `Menu/Style`; trader and gunsmith screens come next | Inventory |
| Wearing gear | `shared/Wear`, `server/Wear`, `client/Wear`, `shared/Items/Headwear`, `shared/Items/Bodywear`, `tools/wear`, `tools/preview/soldier.*` | `Wear.follow(character, person, uniform?)` dresses a player, enemy or body, `Wear.swing` (visor and night vision), `Rules.clash` (what can't be worn together) | `Characters`, item models in `ReplicatedStorage.Assets.Wear` (below) |
| Map | `raid` place, `docs/halvard-map-plan.png` | spawn points, extracts, loot points as tagged parts | nothing |

## What enemies read from the map

Parts with these CollectionService tags, invisible and without collision. Without them a raid has no enemies.

- `EnemySpawn`: a group can appear here, with about 10 studs free around it. Attributes `Zone` (name), `Danger` (0 to 1: better shots and gear, 0.3 if left out), `Kind` (`foreman` for the boss, else drifters).
- `EnemyPatrol`: a place worth walking to, with the same `Zone`. Order doesn't matter.
- `PlayerSpawn`: the first enemies stay away from here.

Cover needs no marks. Enemies see through parts with a transparency above 0.2.

## Worn item models

`shared/Wear/Fit` places all worn gear with one rule: every layer (uniform, armor, rig, pack) is pushed out by what is under it. The measurements in `shared/Wear/Shapes` come from the Blender files. After a worn item is added or changed, run `python tools/wear/shapes.py <folder with the items>` and then StyLua.

A model goes in `ReplicatedStorage.Assets.Wear.<item id>`, one MeshPart per piece with the names in `Shapes`, facing -Z. Rigs and packs are cut in `_Front`, `_Middle` and `_Back` pieces (`tools/wear/gear.py`), so straps can stretch while pouches keep their shape. In Studio the client warns about a model that is missing pieces or has the wrong size.

To see gear on the soldier without Studio: `tools/preview/soldier.luau`, then `tools/preview/soldier.py`.

## Rules

- Put rules and maths in `src/shared` with no Roblox services, and write specs for them. Services stay in thin files.
- Every remote is checked with `Validate` and `RateLimiter` before it does anything.
- No tuning per item. If an item needs a special case, a point on its model is wrong.
- No crosshair, dot or hit marker, in any stance. The gun itself shows where it points.
- Recordings are dry. Echo comes only from `client/Echo` (indoors) and the far-off takes.
- No stand-in models, and no uploads to Roblox until Eren says so.
- Server files can be tested with fake players: see `tests/server.luau`.
- Run `lune run tests/run`, StyLua, Selene and the type check before every push.
