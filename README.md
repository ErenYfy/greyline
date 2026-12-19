# Greyline

An original extraction shooter for Roblox (working title). Gear up in the hideout, raid **Halvard**, loot, fight AI and other players, and extract before time runs out or lose what you carried.

See [PLAN.md](PLAN.md) for the design and phased roadmap, and [the Halvard map plan](docs/halvard-map-plan.png).

## Layout

| Path | In Roblox | What |
|---|---|---|
| `src/shared` | `ReplicatedStorage.Shared` | Types, item data, grid inventory, networking, validation. Pure modules use string requires and run under Lune. |
| `src/server` | `ServerScriptService.Common` | Server code shared by both places: player data (ProfileStore), rate limiting. |
| `src/hideout/{server,client}` | Hideout place | Lobby, stash, traders. |
| `src/raid/{server,client}` | Raid place | The raid itself. |
| `tests` | (Lune only) | Unit tests for pure modules. |

Two Rojo projects, one per place: `hideout.project.json` and `raid.project.json`.

## Setup

```sh
rokit install          # or: aftman install. Installs rojo, wally, selene, stylua, lune
wally install          # ProfileStore into ServerPackages/
rojo serve hideout.project.json   # or raid.project.json, then connect from Studio
```

## Checks (also run in CI on every PR)

```sh
stylua --check src tests
selene src tests
rojo build hideout.project.json -o Hideout.rbxl
rojo build raid.project.json -o Raid.rbxl
lune run tests/run
```

Type checking uses `luau-lsp analyze` in strict mode against a Rojo sourcemap; see `.github/workflows/ci.yml`.

## Rules

- **Server-authoritative.** Clients send intents through `Net.request`; the server validates every argument (`Validate`), rate-limits every remote (`RateLimiter`), and owns all inventory, damage, loot and money.
- **Strict Luau** everywhere (`--!strict`).
- Original content only: no names, maps, art, sounds or UI from other games.
