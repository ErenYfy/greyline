# From the repository to a private place on Roblox

Nothing here runs before Eren says yes to uploading. The key stays in the environment variable `ROBLOX_API_KEY` on Eren's computer; no tool prints or saves it. A clone of this repository with Python 3.11 or newer, Lune and Rojo is enough there.

| Step | Where | Command | Time |
|---|---|---|---|
| 1. Save every model as the game needs it | cloud (needs `bpy numpy scipy pillow`) | `python tools/upload/export.py <claude-items> <out> --ids <game_ids.json>`, then `lune run tools/upload/check.luau <out>/manifest.json` | 8 min |
| 2. Pack models, pictures and sounds | cloud, right after step 1 | `python tools/upload/plan.py <out> <pack> --items <claude-items> --sounds <sounds> --icons <icons> --effects <effect pictures>` | 4 min |
| 3. Rehearse with made-up ids | cloud | `lune run tools/upload/assemble.luau <pack> <somewhere else> --pretend` | seconds |
| 4. Copy the pack to the computer with the key and look it over | that computer | `python tools/upload/upload.py <pack> --user <id> --dry-run` | 1 min |
| 5. Upload | that computer | the same without `--dry-run` | hours |
| 6. Read the mesh ids | that computer | `python tools/upload/ids.py plugin <pack>`, start Studio until its log says `GLMESH done`, then `ids.py read <pack>` | minutes |
| 7. Build the game's files | anywhere, with `journal.jsonl` and `meshes.json` from the pack | `lune run tools/upload/assemble.luau <pack>`, then a pull request with `assets`, `surfaces`, the lists of ids | seconds |
| 8. Build the places | that computer | `rojo build hideout.project.json -o Hideout.rbxl`, `rojo build raid.project.json -o Raid.rbxl` | seconds |
| 9. Get them ready | that computer | `python tools/upload/ids.py finish`, open each file in Studio, wait for the small window to say "Ready" | minutes |
| 10. Publish | Eren, in Studio | `Hideout.rbxl` as a new private game, `Raid.rbxl` as a second place in it with "raid" in its name | minutes |

Good to know:

- Every step can be stopped and run again. Step 5 continues from `journal.jsonl`, and never sends a file twice that Roblox has confirmed. Send three small files first (`--most 3`) and look at them.
- Roblox's own pages disagree on how many sounds may be uploaded in a month (100 or 2,000 with an ID check). When it says stop, models and pictures go on, and the game stays silent only where a sound is missing. The gun, step and hit sounds go first.
- Publishing from Studio is on purpose: Roblox warns that its publishing interface leaves out `SurfaceAppearance`, which all our models use.
- Step 9 is needed because only Studio can work out the shapes that models block people and shots with. Without it every prop blocks in Studio's rough default shape.
- The two places find each other by name (`shared/Raid/Places`), so no ids are typed in. Saves turn on by themselves in a published game.
- The game settings must have the avatar type R15, which new games do.
- Tests: `python tools/upload/test_upload.py` uploads to a pretend Roblox with limits, broken files and stops halfway.
