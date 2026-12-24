# Greyline

A first-person extraction shooter for Roblox. The design is in `PLAN.md`.

The code was started again from scratch in December 2026. The earlier version is in the git history.

## Layout

| Folder | What's in it |
| --- | --- |
| `src/shared` | Rules and maths used by both sides: guns, holds, movement, network messages |
| `src/client` | What one player sees and does |
| `src/server` | What decides: shots, ammo, characters |
| `src/raid` | The raid place's own start-up code |
| `tests` | Specs that run without Roblox |
| `tools` | Generators and offline previews |
| `assets` | Roblox models, one per item id |

## Rules

- The server decides. The client shows the result early, using the same code (`Guns/GunState`).
- One hold system. A gun's pose, aim, hands and reload all come from points on its model, never from numbers typed in for one gun.
- Shots leave the barrel. Recoil moves the gun, and so moves the shots.
- No stand-in models. If a model is missing, the game says so.

## Commands

```
lune run tests/run          # all specs, or add a name: lune run tests/run view
rojo build raid.project.json -o Raid.rbxl
lune run tools/gun_points   # a gun's rig.json to its Points file
```

`tools/preview` draws the real first-person poses in Blender, with no need for Studio.
