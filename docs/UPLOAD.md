# From the repository to a private place on Roblox

Nothing here runs before Eren says yes to uploading. The key stays in the environment variable `ROBLOX_API_KEY` on Eren's computer; no tool prints or saves it. A clone of this repository with Python 3.11 or newer, Lune and Rojo is enough there.

| Step | Where | Command | Time |
|---|---|---|---|
| 1. Save every model as the game needs it | cloud (needs `bpy numpy scipy pillow`) | `python tools/upload/export.py <claude-items> <out> --ids <game_ids.json>`, then `lune run tools/upload/check.luau <out>/manifest.json <icons>` | 8 min |
| 2. Pack models, pictures and sounds | cloud, right after step 1 | `python tools/upload/plan.py <out> <pack> --items <claude-items> --sounds <sounds> --icons <icons> --effects <effect pictures> --clean <cleaned pictures>` | 4 min |
| 3. Rehearse with made-up ids | cloud | `lune run tools/upload/assemble.luau <pack> <somewhere else> --pretend` | seconds |
| 4. Copy the pack to the computer with the key and look it over | that computer | `python tools/upload/upload.py <pack> --user <id> --dry-run` | 1 min |
| 5. Upload | that computer | the same without `--dry-run` | two to three hours |
| 6. Read the mesh ids | that computer | `python tools/upload/ids.py plugin <pack>`, start Studio until its log says `GLMESH done`, then `ids.py read <pack>` | minutes |
| 7. Build the game's files | anywhere, with `journal.jsonl` and `meshes.json` from the pack | `lune run tools/upload/assemble.luau <pack>`, then a pull request with `assets`, `surfaces`, both `Ids.luau` and `Pictures.luau` | seconds |
| 7b. Texture packs | that computer, then anywhere | copy `looks.json` (step 7 writes it) to that pack, `python tools/upload/ids.py packs <pack>`, open an **empty** place in Studio until its log says `GLPACK done`, `ids.py packs-read <pack>`, then step 7 again with its `packs.json` | about an hour |
| 8. Build the places | that computer | `rojo build hideout.project.json -o Hideout.rbxl`, `rojo build raid.project.json -o Raid.rbxl` | seconds |
| 9. Get them ready | that computer | `python tools/upload/ids.py finish`, open each file in Studio, wait for the small window to say "Ready" | minutes |
| 10. Publish | Eren, in Studio | `Hideout.rbxl` as a new private game, `Raid.rbxl` as a second place in it with "raid" in its name | minutes |

## Before any upload: does the code run in real Roblox?

`tools/studio/play.py` builds a test place, opens it in Studio on a desktop nobody sees, lets one or more pretend players play by themselves, and lists every error Studio wrote. It needs the computer with Studio, but uploads and publishes nothing. For models that aren't uploaded yet, `tools/studio/blank.luau` makes stand-ins from the rehearsal in step 3: every mesh in its place and size, with nothing to see.

## First: one gun, one soldier, the petrol station

Our models have never been through Roblox. So a small set goes first, about 310 models and pictures and 29 sounds instead of thousands, and everything that is wrong with sizes, turns or pictures shows there.

1. After step 1, `lune run tools/upload/first.luau first.json`, and step 2 with `--first first.json` into a folder of its own.
2. Steps 3 to 7 as above. When both packs come from the same step 1, nothing is sent twice: copy this pack's `journal.jsonl` into the full pack before step 5.
3. `rojo build look.project.json -o FirstLook.rbxl`, step 9, then press Play in Studio. Nothing has to be published. This is a check of our own: Eren plays the big test only.

You stand on the forecourt with the first rifle in your hands, in front of a soldier in the same gear with a helmet. Another helmet lies on the ground to pick up. There are no enemies. Look at: does the soldier's gear sit right, does the rifle look and reload right, do doors, pumps and walls stop you and your shots, and do ground and walls have our own surfaces.

## What Roblox allows (looked up on 24 December 2026)

| | Limit | We need |
|---|---|---|
| Uploads | 120 a minute | about 12,000, so nearly two hours |
| Pictures and models | no monthly limit is written down; 20 MB a file | about 9,000 and 2,200 |
| Sounds | 2,000 in 30 days with an ID check, 100 without (the older guide says 100 and 10) | about 710 |

Colours of one item share their pictures: export.py counts a drawing once, whatever date is in its file.

**Moderation.** On 24 December 2026 a scope's texture with a made-up square code was blocked in the middle of the upload, and Roblox put a moderation action on the account. So:

- No picture has a square code (they look like QR codes), a link, contact data or a real brand. Barcodes are off too, to be safe. `--clean` takes the pictures without them from `art/clean` in the project's files (inventory pictures in `icons`). An item that is drawn again needs its clean picture made again; plan.py stops if one no longer fits.
- `upload.py` sends 100 files, waits until all of them are approved, and stops for good when one is rejected or Roblox says anything about the account. Then a person looks before anyone goes on. Never go on with another account.
- `--draft` sends models and their pictures as [drafts](https://create.roblox.com/docs/projects/assets/draft-status). Roblox's own page says consequences for small faults are lighter there, though not when many come in a short time. The owner turns "Asset Draft Status" on first (Creator Dashboard, Settings, Advanced).

**Texture packs.** For every `SurfaceAppearance` and `MaterialVariant` without one, Studio bundles its pictures into a texture pack and uploads it by itself, as soon as the place is open. We have 5,641 of them with 2,267 different looks. All at once Roblox refuses most ("429"), and a look without a pack can stay black in the live game ([forum, December 2026](https://devforum.roblox.com/t/pbr-textures-fail-to-load-in-game-and-texturepack-uploads-return-http-429/5045469)). So never open our places in Studio before step 7b: it makes each pack once, slowly, and `assemble.luau` saves the id with every model that has this look.

Good to know:

- Every step can be stopped and run again. Step 5 continues from `journal.jsonl`, and never sends a file twice that Roblox has confirmed. Send three small files first (`--most 3`) and look at them.
- Roblox's own pages disagree on how many sounds may be uploaded in a month (100 or 2,000 with an ID check). When it says stop, models and pictures go on, and the game stays silent only where a sound is missing. The gun, step and hit sounds go first.
- Publishing from Studio is on purpose: Roblox warns that its publishing interface leaves out `SurfaceAppearance`, which all our models use.
- Step 9 is needed because only Studio can work out the shapes that models block people and shots with. Without it every prop blocks in Studio's rough default shape. The tool makes each mesh once with the wanted shape and puts that on all its parts, because setting `CollisionFidelity` before Studio has fetched a mesh leaves the shape of a box.
- The two places find each other by name (`shared/Raid/Places`), so no ids are typed in. Saves turn on by themselves in a published game.
- The game settings must have the avatar type R15, which new games do.
- Tests: `python tools/upload/test_upload.py` uploads to a pretend Roblox with limits, broken files and stops halfway.
