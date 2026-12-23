# Importing Codex art into the game

Codex delivers each item on `origin/art/guns-detail` in its own folder
`art/<kind>/<id>/`. The folder holds `<id>.fbx`, `rig.json` and, for PBR items,
`pbr.json` and `textures_pbr/`. `<kind>` is `weapons`, `mods` (weapon parts) or
`mags` (spare magazines). Each item needs two things:

1. **Studio:** import the FBX and save it as one `.rbxm` file (one Model) in `assets/`.
2. **Code:** add the item's `rig.json` numbers to `src/shared/WeaponArt.luau` with
   `tools/rig_to_weaponart.luau` (see below).

An item missing either half still works, but it isn't drawn from art. A
model with no rig entry is never rigged (it gets no Handle or Base), so
GunModel falls back to the procedural stand-in. A rig entry with no model
does nothing.

## Asset layout

Rojo maps `assets/` to `ReplicatedStorage.Assets`. Each `.rbxm` file becomes
one instance, renamed after the file name. So each file must contain exactly
**one Model** at the top level.

| Kind | Save the Model as | In game | Rig table in WeaponArt |
|---|---|---|---|
| weapons | `assets/Weapons/<id>.rbxm` | `Assets.Weapons.<id>` | `rigs` (`WeaponArt.get`) |
| mods | `assets/Mods/<id>.rbxm` | `Assets.Mods.<id>` | `modRigs` (`WeaponArt.getMod`) |
| mags | `assets/Mags/<id>.rbxm` | `Assets.Mags.<id>` | `magRigs` (`WeaponArt.getMag`) |

`<id>` is the item id exactly as written in the art folder name, e.g.
`assets/Mods/hg_vk_poly.rbxm` or `assets/Mags/mag_vk74_30.rbxm`.

Notes:
- The old single file `assets/Mods.rbxm` (one Folder holding all 14 part
  models) was split into `assets/Mods/<id>.rbxm`. A `Mods.rbxm` file and a
  `Mods/` folder can't coexist, because Rojo would build two instances named
  `Mods` under Assets. **Do not recreate `assets/Mods.rbxm`.** If an old copy
  comes back from a merge, delete it.
- Lookups go through `src/shared/ArtAssets.luau`. It also finds Models one
  Folder deep, so a file whose root is a Folder of Models still works.
  Example: `assets/Mods/_batch.rbxm` holding a Folder of part models. Prefer
  one Model per file.
- `assets/Mags/` holds `.gitkeep`, so the `Assets.Mags` folder exists even
  while it is empty.

## Studio import, per item

Do this in an empty place (or a scratch spot in the dev place). That keeps
the saved file to just the Model.

1. **Import:** go to *Home → Import 3D* (or *File → Import 3D*) and pick
   `art/<kind>/<id>/<id>.fbx`.
   - Import it as a **Model**, one MeshPart per Blender object. Do not merge
     the meshes: GunModel and AssetRig find pieces by mesh name (`Receiver`,
     `Muzzle`, `Magazine`, `Handguard_Poly`, ...).
   - Keep the file's own scale and transforms. AssetRig rescales and
     re-poses at server start from `rig.json`, so the size Studio shows
     doesn't matter.
   - Textures: the PBR FBX embeds its maps. After the import, check that
     **every MeshPart has a SurfaceAppearance** with ColorMap, NormalMap,
     RoughnessMap and MetalnessMap set. If any are missing, upload the PNGs
     in `textures_pbr/`, then assign them per mesh as `pbr.json` lists:
     BaseColor→ColorMap, Normal→NormalMap, Roughness→RoughnessMap,
     Metalness→MetalnessMap. `python tools/upload-images.py <folder> <out.json>`
     uploads a whole folder. Textured parts keep their own look. Untextured
     parts get a flat colour by mesh name (`WeaponArt.lookOf`).
2. **Check the result in the Explorer:**
   - The top-level Model is named exactly `<id>` (rename it if the importer
     used another name).
   - There's no extra Model wrapped around the MeshParts. If the importer
     made one, select the inner Model's children, move them to the outer
     Model, and delete the empty Model.
   - The mesh names match the Blender object names in Codex's CHECKS.md /
     README. Weapons must have `Receiver` and `Muzzle`.
   - There's no `Handle`, `Base` or attachments. AssetRig adds them. A model
     that already has a `Handle` (weapons) or a `Mount` (parts and mags) is
     treated as hand-rigged and skipped.
3. **Save:** right-click the Model, choose *Save to File…*, choose
   **Model Files (\*.rbxm)** (binary, not `.rbxmx`), and save to the path
   from the table above, inside the repo checkout:
   - weapon: `assets\Weapons\<id>.rbxm`
   - part: `assets\Mods\<id>.rbxm`
   - magazine: `assets\Mags\<id>.rbxm`

   To replace an existing item, overwrite its file. `rojo serve` picks the
   change up live.

Per kind:
- **weapons:** the factory parts (stock, handguard, dust cover, ...) are
  baked in as separate meshes. AssetRig tags them with the `Group` attribute
  from `rig.json` "groups" (FBX drops custom properties). You don't need to
  set attributes by hand.
- **mods:** the model origin is the `Mount` point. Child slots on the part
  (`Mount_optic` on a claw mount, `Mount_buttpad` on a stock) come from
  `rig.json`.
- **mags:** the origin is the centre of the feed lips, and the body hangs
  down. They are rigged at server start (an invisible `Base` with a `Mount`
  attachment), but **nothing draws them yet**. The magazine you see in the
  gun is the weapon's own baked `Magazine` mesh. See "Gaps".

## Code: rig entries

`tools/rig_to_weaponart.luau` turns `rig.json` files into WeaponArt entries
and does the same conversion as the hand-made ones:
- rounds to 0.1 mm
- uses the fixed point order
- keeps the groups in file order
- drops weapon groups whose slot the gun doesn't have (with a warning; for
  example the DU-45 handguard and the M12 barrel stay fixed)
- warns about points outside the bounding box and missing required points

Run it from the repo root, after `git fetch origin`:

```sh
# Print the entries (review)
lune run tools/rig_to_weaponart.luau origin/art/guns-detail:weapons

# Write / update entries in src/shared/WeaponArt.luau
lune run tools/rig_to_weaponart.luau origin/art/guns-detail:weapons --write
lune run tools/rig_to_weaponart.luau origin/art/guns-detail:mods --write
lune run tools/rig_to_weaponart.luau origin/art/guns-detail:mags --write

# Single items, from git or from a local file
lune run tools/rig_to_weaponart.luau origin/art/guns-detail:art/weapons/vk74_stray/rig.json --write
lune run tools/rig_to_weaponart.luau path/to/art/mods/hg_vk_poly/rig.json --write
```

`--write` replaces the item's entry if it exists and appends it to its
table otherwise. Re-running it over unchanged rig.json files changes nothing.
Then run:

```sh
stylua src tests tools
lune run tests/run.luau
```

The tests check every rig entry:
- `WeaponArt.spec`: the id is a real weapon, part or magazine; it has the
  required points; the points are inside its box; mags hang below their
  Mount.
- `GunParts.spec`: every weapon group names a real slot of that gun.

A weapon must already exist in `Weapons.luau`, and a part in
`WeaponParts.luau`.

## Gear (helmets, armor, rigs, worn kit)

Gear art comes from `origin/art/gear3d`, one folder per item
`art/gear/<id>/` with `<id>.fbx`, `rig.json`, `pbr.json` and
`textures_pbr/` (four PNG maps). In game it is
`ReplicatedStorage.Assets.Gear.<id>`, from `assets/Gear/<id>.rbxm`, and
`src/shared/GearLook.luau` places it (rules: `src/shared/GearArt.luau`, brief:
`docs/art/gear-art-requests.md`). The file must hold one Model named `<id>` whose
MeshParts are named `<R15 part>_<Role>`, each sized from rig.json, with its
PivotOffset at its body-part centre, an `Attach` attribute, cosmetic physics
flags and a SurfaceAppearance. `tools/prepare_gear.luau` builds that file
offline from the raw import. Nothing runs in Studio's command bar.

1. **Studio import.** In an empty place, *Import 3D* `art/gear/<id>/<id>.fbx`
   as a Model, one MeshPart per mesh, file scale and transforms kept. Don't
   rename, merge or move anything. Nested meshes and sub-Models are fine,
   because the tool flattens them.
2. **Save the raw import.** Right-click the imported Model, choose
   *Save to File…*, and save it as a binary `.rbxm` **outside** `assets/`
   (e.g. `art/gear/<id>/<id>_raw.rbxm`, which you don't commit). Studio is
   done here.
3. **Upload the four maps.**
   `python tools/upload-images.py art/gear/<id>/textures_pbr art/gear/<id>/uploaded-ids.json`
   uploads every PNG in the folder to Roblox as an *Image* asset. It uses
   Open Cloud with the key from the `ROBLOX_API_KEY` environment variable
   (also read from the Windows User environment) and the creator
   `--user-id` (default: the project account). `--dry-run` lists the files
   without uploading. The output JSON is keyed by file stem:
   `{"helmet_hc1_Normal": {"assetId": "…", "moderationState": "…"}}`.
   A rerun skips files already in the JSON, and it exits non-zero if any
   upload failed. Items that share maps can share one ids file.
4. **Prepare.**
   ```sh
   lune run tools/prepare_gear.luau art/gear/<id>/<id>_raw.rbxm art/gear/<id>/rig.json \
       art/gear/<id>/pbr.json art/gear/<id>/uploaded-ids.json assets/Gear/<id>.rbxm
   ```
   - `uploaded-ids.json` can be the upload-images.py output as written: a
     map is found by its pbr.json path (`textures_pbr/x.png`) or by its file
     stem. An id can be written as `"rbxassetid://N"`, `"N"`, `N` or
     `{"assetId": "N"}`.
   - Pass `-` for both pbr.json and the ids to keep the import's own
     SurfaceAppearances, if it has any.
   - Every mesh gets a fresh SurfaceAppearance with ColorMap, NormalMap,
     RoughnessMap and MetalnessMap. `Visor`, `Shield` and `Lens` meshes also
     get AlphaMode = Transparency.
   - The tool prints a line per mesh (size, attach part, pivot) and writes
     the Model. A wrong import exits 1 with the reasons, and nothing is
     written.
5. **Commit.** Run `git add -f assets/Gear/<id>.rbxm` and commit. With
   `rojo serve` running, the change shows up live.

What it checks (`tools/GearPrep.luau`, tested in `tests/GearPrep.spec.luau`;
the same rules as `tools/studio_prepare_gear.luau`):
- **rig.json:** has an item, meshes and boxes, each mesh on a real R15
  part, a `bodyCentres` entry for every part, and min ≤ max.
- **Meshes:** every rig.json mesh is present exactly once. Imported meshes
  that aren't in rig.json are skipped with a warning. A name that doesn't
  start with its part triggers a warning (the `Attach` attribute decides).
- **Scale:** one uniform import scale, from the summed box diagonals. The
  scale is undone: sizes become `(max − min) / studM` studs.
- **Size:** each mesh's size per axis must match rig.json within 3% of its
  box diagonal (at least 0.03 studs).
- **Layout:** each mesh's offset from the biggest mesh, in the import
  Model's pivot space, must match rig.json within 0.05 studs.
- **Rotation:** no mesh may be rotated against the Model's pivot. Rotation
  means the transforms were not applied.
- **On a mismatch** the tool tries every axis swap and mirror and names the
  ones that fit, e.g. "mirrored in Z", "turned 180 about Y", or
  "axes swapped (X = -rig X, Y = rig Z, Z = rig Y)" (Blender axes not
  converted). It never fixes a mismatch itself: fix the export instead.
  When every mesh is symmetric in X (most helmets), a left/right mirror
  can't be seen. The tool says so as a warning, so check the sides by eye.
- **Textures:** every pbr.json map of every mesh has an uploaded id. The
  tool lists every missing one.

The output Model keeps the import's pivot (as the Studio script does). Each
MeshPart sits at its scene position, with Anchored, CanCollide, CanQuery and
CanTouch false, Massless true and CastShadow true.

## Without the Studio importer

Works for guns and gear, and needs no clicks in Studio. One folder per item,
`<payload>/gear/<id>/` or `<payload>/weapons/<id>/`, with `<id>.fbx`,
`rig.json`, `pbr.json` and `textures_pbr/`.

1. `python tools/upload-images.py <item folder> <item folder>/model-ids.json`
   uploads the FBX as a *Model* asset (at most 20 MB, 20,000 triangles per
   mesh). The same script on `textures_pbr/` uploads the maps. New assets stay
   on the account, so only upload art that is approved.
2. The upload returns the Model's id but not its mesh ids, and the API key may
   not download assets. `tools/studio_dump_models.luau` is a temporary Studio
   plugin that prints them to the log; its header has the steps.
3. Put it together as `results.json`: `{ "textures": { "<file stem>": id },
   "meshes": [ the GLDUMP rows ] }`.
4. `lune run tools/assemble_models.luau <payload> results.json assets` checks
   every item against its rig.json and writes `assets/Gear/<id>.rbxm` and
   `assets/Weapons/<id>.rbxm`. Items that don't match are listed and skipped.
5. Guns: update WeaponArt as above. Helmet parts: `GearArt.HEAD_PARTS` (hinge)
   and `GearParts.FITS` (offset per helmet), both from rig.json.

See-through lenses: a mesh with the role `Lens`, `Visor` or `Shield` needs its
own BaseColor with an alpha channel. An RGB map comes out solid.

## Gaps

- **Spare magazine art has no consumer.** `Assets.Mags` models are rigged
  but not drawn. Drawing the loaded magazine needs these changes:
  - `GunModel.build` takes the loaded mag id. It currently gets only the
    weapon id and the part tree.
  - When that id differs from `Weapons.defaultMag`, hide the baked
    `Magazine` mesh and snap `Assets.Mags.<id>` (its `Mount`) onto the
    weapon's `MagWell` attachment.
  - Viewmodel / WeaponAnims move the swapped mag as the `Magazine` role.
  - Combat's third-person model does the same.
- Factory parts that are also separate Mods art (`hg_vk_poly`,
  `stock_vk_poly`) are drawn from the weapon's baked meshes while they sit
  in their factory slot (`WeaponArt.bakedInWeapon`). Their own Mods art
  shows when they are fitted to a gun that doesn't bake them, e.g. the
  VK-47 until its art lands.
