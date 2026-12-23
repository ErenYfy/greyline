# Gear art requests: helmets, armor, rigs, backpacks, worn kit

For Codex (Blender scripts). One entry per item, **90 items**. Data source: `src/shared/Items.luau` (helmets, armor, rigs, plate carriers, backpack), `src/shared/ItemsGear.luau` (headsets, face covers, eyewear, armbands, melee), `src/shared/ArmorSlots.luau` (what each armor covers). The colour of every item is taken from its current in-game stand-in (`src/shared/GearLook.luau`) or its item data (armbands). Structure and quality bar: the gun briefs `docs/art/batch2-art-requests.md` and `docs/art/gun-finishes-real-world.md`, and the 3D outfits already in game (`art/wear3d`, `assets/Wear/*.rbxm`).

**Style.** The body is the plain blocky Roblox R15 operator (box torso, box limbs, round blocky head). The gear on it is **detailed and realistic**, like the guns: real proportions *relative to the body boxes*, crisp bevels, real webbing, stitching, buckles, plates and pouches, muted military colours, used and worn. Think "Eastern War"-style look: blocky body, believable kit. **Do not add anything to the body itself**: no extra arms, hands, necks, shoulders, filler blocks or body extensions. Gear only sits **on** the existing boxes. Nothing may change the body's silhouette except the gear piece itself.

**Naming rule.** Every brand, model and shape here is fictional. Describe and build from the generic shapes below. Do not model real logos, trademarks, real model names, real camo pattern names or real unit insignia. Markings are only our own brand words (the brand in the item name, e.g. "VARROW", "STRAKE") as small woven labels, printed size tags or moulded text.

---

## 1. Pipeline and rules

### 1.1 Pipeline
1. One Blender **Python script per item**: `art/gear/<id>/build_<id>.py`, run headless (`blender -b --factory-startup --python-exit-code 1 -P ...`). Items of one family (high-cut helmets, plate carriers, chest rigs, balaclavas...) should share a helper module `art/gear/gearkit.py`, the way the outfits share `art/wear3d/build_outfit.py`.
2. Each script writes, in `art/gear/<id>/`:
   - `<id>.fbx`: the gear meshes only (no dummy, no cameras, no lights).
   - `rig.json` (1.4) and `pbr.json` (mesh name → its four maps, same format as the guns).
   - `textures_pbr/<Id>_BaseColor.png`, `_Normal.png`, `_Roughness.png`, `_Metalness.png` (1.8).
   - `previews/`: `preview_34.png`, `preview_front.png`, `preview_back.png`, `preview_left.png` (gear on the grey R15 fit dummy, 1.3), plus `preview_closeup.png` (the gear alone, close, to judge texture).
   - `README.md` (build command, mesh table with triangle counts) and `CHECKS.md` (section 6 checks, each ticked with the measured value).
3. Studio: import the FBX (Model named `<id>`), *Save to File* the raw import, upload the maps and run `tools/prepare_gear.luau` offline (docs/art/IMPORTING.md, "Gear"); or, inside Studio, run `tools/studio_prepare_gear.luau` with that item's rig.json pasted in. It checks the import against rig.json, fixes size and pivots and puts the Model in `ReplicatedStorage.Assets.Gear.<id>`. Upload the four maps, add a SurfaceAppearance per MeshPart from `pbr.json` (ColorMap, NormalMap, RoughnessMap, MetalnessMap; lens/visor meshes AlphaMode = Transparency). Save the Model as `assets/Gear/<id>.rbxm`.
4. In game `GearLook` uses the art for that item id automatically (section 8). Items without art keep their block stand-in.

### 1.2 Units and axes (same as the fixed outfit exports)
- Blender **metres**. **1 stud = 0.28 m.** Body sizes below are given in both.
- Scene orientation: the operator **faces Blender −Y** (you see the face in Blender's Front view, Numpad 1), **+Z is up**, and the operator's **left side is at +X** (on the viewer's right in Front view). This is the orientation the outfit export uses after its fix (art/wear3d 80827de: "front −Y" at export time).
- FBX export settings, exactly: `axis_forward='-Z'`, `axis_up='Y'`, `use_space_transform=True`, `bake_space_transform=True`, `apply_unit_scale=False`, `global_scale=0.0357142857` (= 0.01 / 0.28, so one stud is one FBX unit), `use_triangles=True`, `bake_anim=False`, `object_types={'MESH'}`, `use_selection=True`.
- With those settings a fresh Studio import lands **front −Z, up +Y, the character's left at −X**, with correct sides. **No side swap, no 180° turn** (the first outfit exports needed both: do not repeat that).
- `rig.json` numbers are in **Roblox axes** (X = character's right, Y = up, Z = back; front is −Z), in metres. From Blender: `roblox = (−x, z, y)`.
- Apply all transforms (identity rotation, scale 1), triangulate, one UV set, no unapplied modifiers.

### 1.3 The R15 body and where gear sits
The fit dummy is the standard blocky R15 in its rest pose (arms straight down). Build a grey dummy from these boxes in every scene (for fitting and previews only, never exported). Head is the visible round-cornered blocky head; model it as a 1.2-stud cube with 0.15-stud rounded vertical edges.

| R15 part | Size (studs) | Size (m) | Centre in the scene (studs, Roblox axes) | Centre (m, Roblox axes) |
|---|---|---|---|---|
| Head | 1.2 × 1.2 × 1.2 | 0.336 × 0.336 × 0.336 | (0, 1.4, 0) | (0, 0.392, 0) |
| UpperTorso | 2 × 1.6 × 1 | 0.56 × 0.448 × 0.28 | (0, 0, 0) | (0, 0, 0) |
| LowerTorso | 2 × 0.4 × 1 | 0.56 × 0.112 × 0.28 | (0, −1.0, 0) | (0, −0.28, 0) |
| LeftUpperArm / RightUpperArm | 1 × 1.2 × 1 | 0.28 × 0.336 × 0.28 | (∓1.5, 0.2, 0) | (∓0.42, 0.056, 0) |
| LeftLowerArm / RightLowerArm | 1 × 1.1 × 1 | 0.28 × 0.308 × 0.28 | (∓1.5, −0.95, 0) | (∓0.42, −0.266, 0) |
| LeftHand / RightHand | 1 × 0.3 × 1 | 0.28 × 0.084 × 0.28 | (∓1.5, −1.65, 0) | (∓0.42, −0.462, 0) |
| LeftUpperLeg / RightUpperLeg | 1 × 1.2 × 1 | 0.28 × 0.336 × 0.28 | (∓0.5, −1.8, 0) | (∓0.14, −0.504, 0) |
| LeftLowerLeg / RightLowerLeg | 1 × 1.2 × 1 | 0.28 × 0.336 × 0.28 | (∓0.5, −3.0, 0) | (∓0.14, −0.84, 0) |
| LeftFoot / RightFoot | 1 × 0.3 × 1 | 0.28 × 0.084 × 0.28 | (∓0.5, −3.75, 0) | (∓0.14, −1.05, 0) |

"∓" = Left is −X in Roblox axes (+X in Blender), Right is +X in Roblox (−X in Blender). In Blender coordinates a centre (X, Y, Z) above sits at (−X, Z, Y), e.g. LeftUpperArm at Blender (0.42, 0, 0.056).

**Every gear mesh belongs to exactly one R15 part** (the one it is welded to in game) and is modelled around that part as it sits in this scene. The game moves each mesh with its part, so a mesh must not reach onto another part that moves differently (a helmet never touches the torso; shoulder guards are their own `LeftUpperArm_`/`RightUpperArm_` meshes; a stomach flap is a `LowerTorso_` mesh).

**Layers** (distances outward from the body box surface; the 3D uniform already occupies 0–0.08 studs / 0–22 mm on torso, arms and legs; the head has no uniform):

| Layer | Inner face off the box | Outer limit off the box |
|---|---|---|
| Uniform (existing) | 0 | 0.08 studs (22 mm) |
| Face covers (balaclava, ski mask, gaiter, shemagh) on Head | 0.02 studs (6 mm) | 0.04 studs (11 mm), shemagh folds up to 0.12 |
| Headsets, eyewear frames, goggle straps on Head | 0.02 | 0.07 (headset cups stand out 0.25–0.3 studs at the ears, gear-modular-requests.md section 9) |
| Helmets on Head | ≥ 0.08 studs (22 mm), so balaclavas, straps and headset bands fit under | see 2.1 |
| Body armor (Armor slot) on UpperTorso/LowerTorso | 0.09 studs (25 mm) | by class: 0.15 (soft) to 0.32 (class 6), table 1.6 |
| Chest rigs, plate carriers (Rig slot), backpacks | **0.10 studs (28 mm), always modelled over the bare uniform** | rigs ≤ 0.45 studs front; packs ≤ 0.9 studs back |

Rigs and backpacks are worn over body armor in game. **Model them over the bare uniform**; the game pushes their front and back meshes outward by the armor's real depth (section 8). For that to work, split each rig/carrier/pack into front, back and wrap-around meshes (1.5).

Arms hang right next to the torso (UpperArm inner face at X = ±1.0 studs). Nothing on `UpperTorso`/`LowerTorso` may stand out sideways past **X = ±1.06 studs (±0.297 m)** below shoulder height (Y < 0.6 studs), or the arms clip through it. Cummerbunds and side plates stay inside that. Things on the hip (melee sheath, belt pouches) go at the side-front or side-back corners, not straight out the side.

### 1.4 rig.json
```json
{
  "item": "helmet_hc1",
  "units": "m",
  "studM": 0.28,
  "axes": "roblox: +X character right, +Y up, +Z back (front -Z)",
  "bodyCentres": { "Head": [0, 0.392, 0], "UpperTorso": [0, 0, 0] },
  "meshes": {
    "Head_Shell": { "part": "Head", "min": [-0.21, -0.02, -0.19], "max": [0.21, 0.27, 0.2], "tris": 3100 },
    "Head_Rails": { "part": "Head", "min": [...], "max": [...], "tris": 640 }
  }
}
```
- `bodyCentres`: the scene centre (table 1.3, metres) of every R15 part used by a mesh.
- `meshes`: one entry per exported mesh, keyed by the exact object name. `part` = the R15 part. `min`/`max` = the mesh's **exact** bounding box **relative to that part's centre**, metres, Roblox axes (read back from the exported FBX, not from the scene before export). `tris` = triangle count.
- The Studio prep script sizes each MeshPart from `max − min`, sets its pivot to the part centre, and refuses the import when sizes or relative positions don't match (wrong axes, a turned or mirrored export). So a wrong box breaks the import: always read it back from the FBX.

### 1.5 Mesh object names
`<R15 part>_<Role>`, no spaces, e.g. `Head_Shell`, `Head_Visor`, `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Harness`, `LowerTorso_Belt`, `LeftUpperArm_Guard`. The prefix before the first `_` must be the R15 part name exactly (the game attaches by it). The role is free text (letters only); use these where they fit, and the ones named in each entry:

| Role | Use |
|---|---|
| `Shell`, `Cover`, `Brim`, `Rails`, `Harness`, `Pouch`, `Curtain` | helmets |
| `Visor`, `Shield`, `Lens` | transparent parts (separate mesh, alpha in BaseColor; set AlphaMode = Transparency on import) |
| `Mandible`, `Faceplate` | helmet face armour |
| `Front` | everything on the torso front: front plate bag, front pouches, admin panel. **Bounding-box centre Z < −0.07 m** |
| `Back` | everything on the back: back plate bag, back pouches, the pack body. **Bounding-box centre Z > +0.07 m** |
| `Harness`, `Straps`, `Cummerbund`, `Collar` | pieces that wrap over the shoulders or round the sides (bounding-box centre within ±0.07 m of the torso centre in Z; these stay put when layered) |
| `Belt`, `Flap` | on LowerTorso (belts, stomach/groin flaps) |
| `Guard` | shoulder or arm armour on an UpperArm |
| `Cups`, `Band`, `Mic`, `Earpiece` | headsets |
| `Mask`, `Wrap`, `Neck` | face covers (`UpperTorso_Neck` for the part of a balaclava or shemagh that drapes onto the collar) |
| `Frame`, `Strap` | eyewear |
| `Band` | armband (on LeftUpperArm) |
| `Sheath`, `Handle`, `AxeHead` | melee on the hip (`LowerTorso_Sheath`, `LowerTorso_Handle`, `LowerTorso_AxeHead`) |

Merge static pieces of the same part and role into one mesh. **≤ 12 meshes per item.** Each mesh ≤ 10k triangles.

### 1.6 Armor class reads visually
Heavier class = bulkier, more coverage, thicker plates. Players must be able to tell a class 2 vest from a class 6 suit at 50 studs.

| Class | Look | Front/back depth off the torso box | Plates |
|---|---|---|---|
| 1 | concealable / soft, flat, under-shirt thin | 0.09–0.13 studs (25–36 mm) | none, soft panels |
| 2 | soft vest, padded, visible stitching | 0.11–0.16 studs | none or thin trauma pad |
| 3 | light plates or thick soft armor | 0.14–0.20 studs | thin curved plates, swimmer-cut corners |
| 4 | standard plate carrier | 0.18–0.24 studs | full plates, plate bag shape visible |
| 5 | thick ceramic/steel plates, side plates | 0.22–0.28 studs | thick plates, side plate pockets |
| 6 | heavy assault suit: collar, groin, shoulders | 0.26–0.32 studs | very thick plates, padded collar, overlapping panels |

Helmets: class 1–2 = thin plastic or cloth; 3–4 = aramid shell with rails; 5–6 = thick, heavier shell, more coverage, armoured face parts.

### 1.7 Triangle budgets
| Type | Tris (whole item) |
|---|---|
| Helmets | 3k–6k (with visor, mandible or faceplate up to 8k) |
| Soft caps | 1k–2.5k |
| Body armor (Armor) | 5k–10k (class 6 up to 14k) |
| Chest rigs, battle belt, bandolier | 4k–9k |
| Plate carriers (armored rigs) | 8k–14k |
| Backpack | 4k–8k |
| Headsets | earpiece 400–800; ear defenders and comms 1.5k–3k |
| Face covers | balaclava 1k–2.5k; shemagh 2k–4k; masks 2k–4k |
| Eyewear | glasses 600–1.5k; goggles 1k–2.5k |
| Armband | 200–500 |
| Melee (with sheath) | 1k–3k |

### 1.8 PBR finish (all items)
Same standard as the guns (`gun-finishes-real-world.md`): the look follows photos of the real-world type.
- One map set per item: **BaseColor, Normal, Roughness, Metalness**, 1024 × 1024 (2048 allowed for plate carriers, class 5–6 armor and the backpack). Unique, non-overlapping UVs across all meshes of the item, inside 0–1. Texel density even across the item. BaseColor sRGB; Normal, Roughness, Metalness linear; normals OpenGL (+Y).
- **Fabric** (most gear): nylon Cordura-style weave in the normal map (fine twill at 500D/1000D scale: visible close up, calm at range), slight fuzz/sheen variation in roughness (0.75–0.9), metalness 0. Webbing rows (1-inch, ~0.025 m) with stitched bar-tacks; binding tape on every edge; seams with real stitch lines; hook-and-loop panels a shade darker and rougher.
- **Used look**: dust in the folds and seams, faded high points (shoulders, pouch tops, plate edges), darker grime where hands touch (pouch flaps, drag handle, buckles), frayed edge tape on older/cheaper items, a few mud or sweat stains at the bottom edges. Visible at third-person distance, not painted noise. **No criss-cross scratch overlay.**
- **Hard parts**: helmet shells are matte textured paint (roughness 0.6–0.75) with chipped edges showing the dark composite underneath; rails/shrouds anodised aluminium (dark, silver edge wear); steel (pot helmet, faceplate, axe) painted or blued steel with worn bare edges (metalness 1 only where paint is gone); buckles matte black plastic; snaps and grommets dull brass or black.
- **Lenses and visors**: separate `Lens`/`Visor`/`Shield` mesh, BaseColor alpha 0.25–0.6 (tint in the item entry), roughness 0.05–0.15, faint scratches and dust at the edges.
- **Colours** are the item's colour below (hex from the in-game stand-in, which players already know). Solid colours have tone variation between panels (different dye lots, sun fade), never a flat fill. **Woodland** items use a generic four-colour woodland print (light green, brown, dark green, black brush shapes; not any real pattern's exact shapes). Webbing and straps are a shade darker than the body fabric unless stated.
- **Markings**: only the item's brand word on a small woven label or size tag (e.g. "VARROW"), a blank patch panel, a moulded logo-free buckle. No real logos, no real national flags, no real unit insignia, no real camo names.

Palette (from `GearLook.luau`):

| Name | Hex | Used for |
|---|---|---|
| Ranger green | #60644A | rigs, carriers, packs |
| Coyote | #766248 | carriers, bandolier, heavy kit |
| Dark | #262724 | helmets, carriers (olive-black) |
| Black | #181818 | black kit |
| Strap | #424036 | webbing, straps |
| Shell | #585C48 | helmet shell (olive drab paint) |
| Olive | #545A3E | olive kit |
| Grey | #626462 | grey kit (urban/wolf grey) |
| Navy | #2C3240 | police kit |
| Tan | #A08C68 | tan kit |
| Sand | #968464 | sand kit |
| Woodland base | #464E38 | woodland print base |
| Steel | #5A5C58 | painted steel |
| Lens | #282C28 | smoke lens |
| Amber | #C48C34 | amber lens |
| Clear | #C8D2D6 | clear lens |
| Gold | #B0965C | aviator frame |

---

## 2. Helmets (49), on `Head`

Common: modelled around the 1.2-stud head (0.336 m cube). Inner surface ≥ 0.08 studs (22 mm) off the head on top, sides and back. Front rim at or above the eyebrow line: **Y ≥ +0.3 studs (+0.084 m) above the head centre** at the front (eyes are at about +0.1 to +0.25 studs), except visors/shields/faceplates. Ear cut: high-cut helmets stop at Y ≥ +0.05 studs over the ears; mid/full-cut come down to Y ≈ −0.25 studs. Nape at the back down to Y ≈ −0.3 studs. Outer width: high-cut 1.40–1.50 studs (0.39–0.42 m), full-cut 1.50–1.62 (0.42–0.45 m), heavy assault up to 1.75 (0.49 m). Height of the crown above the head top: 0.15–0.30 studs. Chin straps hang along the cheeks (thin, Y down to −0.55 studs) and must stay on the Head part, never reach the torso.

**One silhouette per helmet type** (gear variety plan, 2026-12-20). Items that are colour variants of one product share its mesh and are named "<colour> <product>" (`ItemVariants.luau`): helmet_hc1 / helmet_bulwark / helmet_arc3 are the Tan / Coyote / Ranger Green **Ballistic Helmet** (base helmet_ballistic, olive); helmet_visor is the Black **HC-4 Shield Helmet** (base helmet_hc4_shield); helmet_ventline is the Black **Tidewater Bump Helmet** (base helmet_tidewater, grey); helmet_beret_bk / helmet_beret_rg / helmet_beret_tn are the Black / Ranger Green / Tan **Service Beret** (base helmet_beret, maroon). A variant ships only its own textures on the base mesh (same mesh names, its own `<id>.rbxm`); until it has them the game shows the base's art, repainted where a mesh has the attribute `Tint = true` (neutral light ColorMap, tinted by SurfaceAppearance.Color).

Helmets with an NVG mount (`MOUNTED` in GearLook: ballistic, tidewater, hc4_shield and their colour variants, and the 2026-12-20 batch except helmet_eldmark_lw, helmet_kordava_k28 and helmet_kordava_lynx; the batch's mid/full cuts ashby_cs, kordava_k47 and clearholt_warden have the shroud but no rails) get a **front shroud** plate centred at the front at Y ≈ +0.45 studs, and side rails at Y ≈ +0.2…+0.4 studs. The game puts NVG add-ons on these; leave the shroud empty (no NVG).

**helmet_cap: Baseball bump cap** (no brand), class 1, covers top and back. Colour ranger green #60644A.
- Look: baseball cap with a thin hard ABS insert: cotton/nylon cap outer, short stiff brim, mesh vent panels on the sides, adjustable rear strap with a plastic buckle. Sits lower than a helmet (inner 0.03 studs off the head, the shell only adds 0.06).
- Meshes: `Head_Shell` (cap + insert bulge), `Head_Brim`. 1.5k–2.5k tris.

**helmet_ballistic: Olive Ballistic Helmet** (Varrow; product "Ballistic Helmet"), class 4, top, back. Olive #545A3E. Colour variants on this mesh: helmet_hc1 Tan #A08C68, helmet_bulwark Coyote #766248, helmet_arc3 Ranger Green #60644A.
- Look: FAST-style high-cut ballistic helmet: high ear cut (ears open), rounded shell, side rails with three accessory slots each, front three-hole NVG shroud, hook-and-loop panels on top, sides and back, bungee cords, padded four-point harness with a dial at the back.
- Meshes: `Head_Shell`, `Head_Rails` (rails + shroud), `Head_Harness`. 4k–6k. Shell tint-ready (`Tint = true`) is welcome.

**helmet_visor: Black HC-4 Shield Helmet** (colour variant of helmet_hc4_shield): same mesh, black #181818 textures.

**helmet_fieldcap: Woodland Boonie Hat** (Cairnfield; product "Boonie Hat"), no armour. **Woodland** (base #464E38). Colour variants on this mesh: helmet_fieldcap_vd Veldt, helmet_fieldcap_tn Tan (section 7.2).
- Look: boonie hat: soft round crown, wide soft brim all round (about 1.6× the head width), stitched brim rings, a foliage loop band round the crown, chin cord hanging along the cheeks.
- Meshes: `Head_Shell` (crown + band), `Head_Brim`, `Head_Cord`. 1.5k–2.5k.

**helmet_ventline: Black Tidewater Bump Helmet** (colour variant of helmet_tidewater): same mesh, black #181818 textures.

**helmet_tidewater_tn: Tan Tidewater Bump Helmet** (colour variant of helmet_tidewater): the approved quality sample (art/gear/helmet_bump_tn on art/gear3d), tan shell, built-in front shroud, loop panels. Its own `helmet_tidewater_tn.rbxm`.

**helmet_halo_visor: Varrow Halo ballistic mask helmet**, class 3, top, back, ears, face, jaw. Blocks eyewear. Colour grey #626462.
- Look: welder-style ballistic mask helmet: rounded full-cut shell and a **one-piece dark visor** covering the whole face from brow to chin, curving round to the ears, hinge bosses at the temples.
- Meshes: `Head_Shell`, `Head_Visor` (dark, alpha 0.15, tint #282C28), `Head_Harness`. 4k–6k.

**helmet_steelpot: Kordava Pot steel helmet**, class 2, top, back, ears. Colour olive #545A3E.
- Look: old eastern-army pressed-steel helmet: deep round dome, slight flared skirt down over the ears, rolled edge, three rivets for the liner on each side, leather liner edge just visible, thin chin strap with a simple buckle.
- Meshes: `Head_Shell`, `Head_Harness`. 2.5k–4k.
- Finish: brushed-on olive paint, worn to bare grey steel on the rim and top, light surface rust freckles, dents in the normal map.

**helmet_picket: Bastel Picket riot helmet with visor**, class 2, top, back, ears, face, jaw. Blocks eyewear. Colour navy #2C3240.
- Look: police riot helmet: smooth full-cut shell with a raised brow ridge, **full-face clear visor** down to below the chin, a padded neck curtain at the back (leather-look), visor hinges and locking knobs on the sides.
- Meshes: `Head_Shell`, `Head_Visor` (alpha 0.2, clear #c8d2d6), `Head_Curtain`. 4k–6k.
- Finish: glossy-ish navy paint (roughness 0.45), scratches on the shell, white "CAIRNFIELD" stencil on the back.

**helmet_hc1: Tan Ballistic Helmet** (colour variant of helmet_ballistic): same mesh, tan #A08C68 textures.

**helmet_tidewater: Grey Tidewater Bump Helmet** (Calder; product "Tidewater Bump Helmet"), class 1, top, back. Grey #626462. Colour variant: helmet_ventline Black.
- Look: real bump helmet: thin skate-like plastic shell, big vent slots on top and sides, low-profile side rails, simple dial-adjust harness, small front shroud. No armour look: thin edges, light.
- Meshes: `Head_Shell`, `Head_Rails`, `Head_Harness`. 3k–4.5k.

**helmet_hc4_shield: Olive HC-4 Shield Helmet** (Calder; product "HC-4 Shield Helmet"), class 4, top, back, ears, face. Blocks eyewear. Olive #545A3E. Colour variant: helmet_visor Black.
- Look: heavy mid-cut helmet (over the ears) with a **big flip-up armoured face shield** on hinges at the temples, lowered over eyes to chin, thick shield edge, rails and shroud.
- Meshes: `Head_Shell`, `Head_Rails`, `Head_Shield` (alpha 0.55, tint #282C28), `Head_Harness`. 6k–8k.

**helmet_arc3: Ranger Green Ballistic Helmet** (colour variant of helmet_ballistic): same mesh, ranger green #60644A textures.

**helmet_bulwark: Coyote Ballistic Helmet** (colour variant of helmet_ballistic): same mesh, coyote #766248 textures.

**helmet_ridge6: Ranger Green Ridge-6 Helmet** (Ashby; product "Ridge-6 Helmet"), class 5, top, back, ears. Ranger green #60644A. Colour variants on this mesh: helmet_ridge6_bk Black, helmet_ridge6_cy Coyote, helmet_ridge6_vd Veldt (section 7.2).
- Look: ACH-style mid-cut helmet that covers the ears, in a **cloth cover with an elastic band** round it, no rails, small front mount plate only.
- Meshes: `Head_Cover`, `Head_Band`, `Head_Harness`. 4k–6k.

**helmet_ridge6_mandible: Ashby Ridge-6 mid-cut helmet with mandible guard**, class 5, top, back, ears, jaw. Ranger green #60644A.
- Look: the Ridge-6 plus a **mandible jaw guard** bolted to the shell sides, curving round the jaw in front of the mouth, at Y ≈ −0.35…−0.6 studs, 0.08 studs off the face.
- Meshes: as Ridge-6 plus `Head_Mandible`. 5k–7.5k.

**helmet_anvil: Kordava Anvil assault helmet with faceplate**, class 6, top, back, ears, face, jaw. Blocks face cover and eyewear. Colour dark #262724, faceplate steel #5A5C58.
- Look: heavy eastern assault helmet: thick steel/titanium dome with ear armour, a **bolted armoured faceplate** covering the whole face with a narrow horizontal vision slot (eye line, Y ≈ +0.12…+0.24 studs), a jaw guard below it, big hinge bolts, a padded neck curtain.
- Meshes: `Head_Shell`, `Head_Faceplate` (faceplate + jaw), `Head_Curtain`. 6k–8k.
- Finish: dark paint on the dome; faceplate raw painted steel with heavy wear to bright metal on the edges, impact marks, soot around the slot.

**helmet_pasgt: Woodland K-85 Kevlar Helmet** (Eldmark; product "K-85 Kevlar Helmet"), class 3, top, back, ears. Woodland cover (base #464E38). Colour variants on this mesh: helmet_pasgt_od Olive (section 7.2).
- Look: PASGT-style kevlar helmet: deep shell with a **brim lip at the front**, comes down over the ears and low over the nape, fabric camo cover with an elastic band, two-point chin strap.
- Meshes: `Head_Cover` (shell + cover), `Head_Band`, `Head_Harness`. 3k–5k.

**helmet_sphere: Olive Orb-4 Steel Helmet** (Kordava; product "Orb-4 Steel Helmet"), class 4, top, back, ears. Olive #545A3E; black later as a colour variant.
- Look: deep round steel sphere helmet: almost spherical dome sitting low over the ears and nape, thick rolled edge, bolted liner points, leather chin strap. Heavy and plain, no rails.
- Meshes: `Head_Shell`, `Head_Harness`. 2.5k–4k.

**helmet_beanie: Black Knit Watch Cap** (Lowmere; product "Knit Watch Cap"), no armour. Black #181818. Colour variants on this mesh: helmet_beanie_od Olive, helmet_beanie_cy Coyote (section 7.2).
- Look: knit watch cap with a folded cuff, rib-knit texture in the normal map, sits close to the head (inner 0.02 studs off).
- Meshes: `Head_Shell`. 0.8k–1.5k.

**Soft caps** (helmet_beret, helmet_patrolcap, helmet_cap_back; from Eren's BRM5 cap shots). No armour, no rails or slots. Sized like the reference: snug on the blocky head (inner 0.02–0.03 studs off on top, sides and back, so they read much slimmer than a helmet), the lower edge or brim just above the brows at the front (Y ≈ +0.3 studs), the band level all round, nothing below the ears.

**helmet_beret: Maroon Service Beret** (Cairnfield; product "Service Beret"), no armour. Maroon #6E2228. Colour variants on this mesh: helmet_beret_bk Black #181818, helmet_beret_rg Ranger Green #60644A, helmet_beret_tn Tan #A08C68.
- Look: wool beret: a black leather-look headband just above the brows, the flat soft crown pulled down over the right side (droops to about the top of the right ear), a small metal cap badge on the band above the left eye (our own crest, no real insignia), felt texture in the normal map. Crown 0.1–0.15 studs proud of the head top.
- Meshes: `Head_Shell` (crown, tint-ready `Tint = true`), `Head_Band`, `Head_Badge`. 0.8k–1.5k.

**helmet_beret_bk: Black Service Beret** (colour variant of helmet_beret): same mesh, black #181818 textures.

**helmet_beret_rg: Ranger Green Service Beret** (colour variant of helmet_beret): same mesh, ranger green #60644A textures.

**helmet_beret_tn: Tan Service Beret** (colour variant of helmet_beret): same mesh, tan #A08C68 textures.

**helmet_patrolcap: Veldt Patrol Cap** (Wrenfold; product "Patrol Cap"), no armour. Veldt camo, base #807658.
- Look: field patrol cap: tall crown with a **flat top** and slightly tapered sides, stitched seam round the top edge, short stiff brim angled a little down at the front, a hook-and-loop name patch on the back. Crown 0.15–0.2 studs above the head top. Our own **Veldt** multi-tone camo (sand-tan base, olive and brown soft blotches, thin dark-brown twigs); not a real pattern.
- Meshes: `Head_Shell`, `Head_Brim`. 1k–2k.

**helmet_cap_back: Black Backwards Ball Cap** (Cairnfield; product "Backwards Ball Cap"), no armour. Black #181818.
- Look: soft cotton six-panel ball cap **worn backwards**: curved brim over the nape (pointing back, slightly down), the adjustable strap and its gap on the forehead above the brows, button on top, stitched eyelets. Soft (no hard insert), so slimmer than the bump cap.
- Meshes: `Head_Shell` (crown + strap), `Head_Brim`. 1k–2k.

**Colourways (Eren: "have tan / black or other versions").** Same meshes as their bases; textures per section 7.2.

**helmet_ridge6_bk: Black Ridge-6 Helmet** (colour variant of helmet_ridge6): same mesh, black #181818; solid colour: tint-ready base meshes, own textures optional.

**helmet_ridge6_cy: Coyote Ridge-6 Helmet** (colour variant of helmet_ridge6): same mesh, coyote #766248; solid colour: tint-ready base meshes, own textures optional.

**helmet_ridge6_vd: Veldt Ridge-6 Helmet** (colour variant of helmet_ridge6): same mesh, Veldt camo print (main colour #807658); camo: needs its own albedo map.

**helmet_pasgt_od: Olive K-85 Kevlar Helmet** (colour variant of helmet_pasgt): same mesh, olive #545A3E; solid colour of a camo base: needs its own albedo map.

**helmet_fieldcap_vd: Veldt Boonie Hat** (colour variant of helmet_fieldcap): same mesh, Veldt camo print (main colour #807658); camo: needs its own albedo map.

**helmet_fieldcap_tn: Tan Boonie Hat** (colour variant of helmet_fieldcap): same mesh, tan #A08C68; solid colour of a camo base: needs its own albedo map.

**helmet_beanie_od: Olive Knit Watch Cap** (colour variant of helmet_beanie): same mesh, olive #545A3E; solid colour: tint-ready base meshes, own textures optional.

**helmet_beanie_cy: Coyote Knit Watch Cap** (colour variant of helmet_beanie): same mesh, coyote #766248; solid colour: tint-ready base meshes, own textures optional.

**2026-12-20 helmet batch** (15 helmets from Eren's BRM5 reference shots, crops in gear-refs/helmets). Each is built with the pass-4 recipe (helmet-run-template.md) on its own branch folder art/gear/<id>/ on art/gear3d, modelled at true worn size (`GearArt.TRUE_SIZE`, no extra helmet fit), and ships its own `<id>.rbxm`. Until the art lands the game shows the stand-in look. Slots: `GearParts.SHELLS` (section 3 of gear-modular-requests.md).

**helmet_varrow_hc: Grey Varrow HC Helmet** (Varrow; product "Varrow HC Helmet"), class 3, top, back. Grey #626462. 2026-12-20 helmet batch, art/gear/helmet_varrow_hc/ on art/gear3d; slots RAIL_HIGHCUT.
- Look: high-cut ballistic shell (ears open), side rails, front NVG shroud, loop panels, four-point harness. Reference up-13 (grey shell, tan loop panels, black skeleton shroud, tan rails).

**helmet_eldmark_ridgeback: Tan Eldmark Ridgeback** (Eldmark; product "Eldmark Ridgeback"), class 3, top, back. Tan #A08C68. 2026-12-20 helmet batch, art/gear/helmet_eldmark_ridgeback/ on art/gear3d; slots RAIL_HIGHCUT.
- Look: high-cut ballistic shell with side rails and a front NVG shroud, loop panels, harness.

**helmet_ashby_cs: Tan Ashby Combat Shell** (Ashby; product "Ashby Combat Shell"), class 3, top, back, ears. Tan #A08C68. 2026-12-20 helmet batch, art/gear/helmet_ashby_cs/ on art/gear3d; slots MIDCUT.
- Look: full-cut ballistic shell down over the ears, a single front NVG bolt / small shroud, no rails, pad harness.

**helmet_kordava_k47: Olive Kordava K-47** (Kordava; product "Kordava K-47"), class 3, top, back, ears. Olive #545A3E. 2026-12-20 helmet batch, art/gear/helmet_kordava_k47/ on art/gear3d; slots MIDCUT.
- Look: eastern full-cut ballistic shell over the ears with a front shroud plate, chin strap.

**helmet_varrow_sf: Tan Varrow SF Helmet** (Varrow; product "Varrow SF Helmet"), class 4, top, back. Tan #A08C68. 2026-12-20 helmet batch, art/gear/helmet_varrow_sf/ on art/gear3d; slots RAIL_HIGHCUT.
- Look: super high-cut ballistic shell (ears wide open), side rails, front NVG shroud, loop panels.

**helmet_wrenfold_caiman: Tan Wrenfold Caiman** (Wrenfold; product "Wrenfold Caiman"), class 3, top, back. Tan #A08C68. 2026-12-20 helmet batch, art/gear/helmet_wrenfold_caiman/ on art/gear3d; slots RAIL_HIGHCUT.
- Look: open-frame high-cut ballistic shell with side rails, NVG shroud and modular frame look.

**helmet_calder_railback: Coyote Calder Railback** (Calder; product "Calder Railback"), class 3, top, back. Coyote #766248. 2026-12-20 helmet batch, art/gear/helmet_calder_railback/ on art/gear3d; slots RAIL_HIGHCUT.
- Look: high-cut ballistic shell with full-length side rails, front NVG shroud, dial harness.

**helmet_varrow_mt: Grey Varrow MT Helmet** (Varrow; product "Varrow MT Helmet"), class 2, top, back. Grey #626462. 2026-12-20 helmet batch, art/gear/helmet_varrow_mt/ on art/gear3d; slots RAIL_HIGHCUT.
- Look: light maritime high-cut shell with drain vents, side rails and NVG shroud (lower protection).

**helmet_clearholt_warden: Tan Clearholt Warden** (Clearholt; product "Clearholt Warden"), class 3, top, back, ears. Tan #A08C68. 2026-12-20 helmet batch, art/gear/helmet_clearholt_warden/ on art/gear3d; slots MIDCUT.
- Look: mid-cut ballistic shell over the ears, front NVG shroud, no rails.

**helmet_eldmark_lb: Desert Digital Eldmark LB Shell** (Eldmark; product "Eldmark LB Shell"), class 3, top, back. **Desert Digital** (our own sand pixel camo, main colour #968464; camo: needs its own albedo map). 2026-12-20 helmet batch, art/gear/helmet_eldmark_lb/ on art/gear3d; slots RAIL_HIGHCUT.
- Look: high-cut ballistic shell with rails and shroud in a digital desert camo finish.

**helmet_eldmark_lw: Coyote Eldmark LW Shell** (Eldmark; product "Eldmark LW Shell"), class 2, top, back, ears. Coyote #766248. 2026-12-20 helmet batch, art/gear/helmet_eldmark_lw/ on art/gear3d; slots FULLCUT.
- Look: lightweight kevlar shell in the old deep profile: front lip, down over the ears and nape, no mount.

**helmet_kordava_k28: Olive Kordava K-28** (Kordava; product "Kordava K-28"), class 2, top, back, ears. Olive #545A3E. 2026-12-20 helmet batch, art/gear/helmet_kordava_k28/ on art/gear3d; slots FULLCUT.
- Look: round steel/aramid full-cut shell over the ears, chin strap, no mount.

**helmet_kordava_lynx: Black Kordava Lynx** (Kordava; product "Kordava Lynx"), class 4, top, back, ears. Black #181818. 2026-12-20 helmet batch, art/gear/helmet_kordava_lynx/ on art/gear3d; slots FULLCUT.
- Look: heavy titanium full-cut shell over the ears, visor hinge bosses (the visor comes later as a separate part), no NVG mount.

**helmet_wrenfold_caiman_bump: Tan Wrenfold Caiman Bump** (Wrenfold; product "Wrenfold Caiman Bump"), class 1, top, back. Tan #A08C68. 2026-12-20 helmet batch, art/gear/helmet_wrenfold_caiman_bump/ on art/gear3d; slots RAIL_HIGHCUT.
- Look: vented open-frame bump shell (non-ballistic) with side rails and NVG shroud.

**helmet_varrow_hc_carbon: Grey Varrow HC Carbon** (Varrow; product "Varrow HC Carbon"), class 3, top, back. Grey #626462. 2026-12-20 helmet batch, art/gear/helmet_varrow_hc_carbon/ on art/gear3d; slots RAIL_HIGHCUT.
- Look: vented carbon high-cut shell, side rails, front NVG shroud, lighter build.
---

## 3. Body armor (23), Armor slot, on `UpperTorso` (+ `LowerTorso`, arms)

Common: armor layer from table 1.3 (inner face 0.09 studs off the torso box). **No front magazine pouches** on Armor items (rigs and carriers go over them): at most a slim admin panel, ID patch and a small radio/utility pouch. Plates/panels: front and back panels cover Y from about −0.75 to +0.65 studs of the UpperTorso; side panels sit in the cummerbund inside X ±1.06. Shoulder straps over the top (`UpperTorso_Harness`). Stomach/groin coverage is a `LowerTorso_Flap` mesh. Depth by class: table 1.6. Coverage zones come from the data; show them: front only, front+back, sides, stomach.

**vest_soft: Concealable soft vest** (no brand), class 2, thorax and stomach front/back. Ranger green #60644A. Shape: smooth thin vest wrapping the torso like a tight sleeveless top, velcro side straps, no pouches.
- Look: soft armor vest with a padded front and back panel, wide elastic side straps with hook-and-loop, shoulder straps with padding, long enough to reach the top of the LowerTorso.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Harness` (shoulders + side straps). 5k–7k.

**vest_plate: Slick plate carrier** (no brand), class 4, thorax front/back/side, stomach front/back. Ranger green #60644A. Shape: just front/back plate bags and a cummerbund, almost nothing on it.
- Look: slick plate carrier: front and back plate bags with visible plate shape, low-profile cummerbund with side plate pockets, padded shoulder straps, small admin pouch and a radio pouch on the front left, drag handle on the back, two rows of webbing on the front left empty for a rig.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Cummerbund`, `UpperTorso_Harness`, `LowerTorso_Flap` (short stomach panel). 7k–10k.

**vest_heavy: Heavy assault plate carrier** (no brand), class 5, thorax and stomach. Coyote #766248.
- Look: heavy carrier with thick plates, padded collar ring round the neck, **shoulder guards** (articulated pads on both upper arms), groin protector flap, side plates, drag handle.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Collar` (collar + shoulder straps), `LeftUpperArm_Guard`, `RightUpperArm_Guard`, `LowerTorso_Flap`. 9k–12k.

**armor_undercover: Black Undercover Vest** (Bastel; product "Undercover Vest"), class 1, thorax front/back. Black #181818. Colour variants on this mesh: armor_undercover_tn Tan (section 7.2).
- Look: thin V-neck concealable soft vest worn tight: smooth stretch fabric panels, wide elastic side straps, slim shoulder straps, no pouches, almost no bulk (0.09–0.12 studs).
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Harness`. 3k–5k.

**armor_beat2: Bastel Beat-2 flak jacket**, class 2, thorax front/back/side, stomach front/back. Navy #2C3240. Shape: thick quilted full-coverage flak vest, stand-up collar, zip front, big bottom pockets.
- Look: police patrol vest: soft panels front and back with wrap-around sides, a POLICE-style back panel left **blank** (plain light-grey label rectangle, no text), radio loop and mic tab on the chest, pen slots, long front reaching the belt line.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Harness`, `LowerTorso_Flap`. 5k–7k.

**armor_featherline: Tan Featherline Plate Vest** (Faircrest; product "Featherline Plate Vest"), class 4, thorax front/back only. Tan #A08C68. Colour variants on this mesh: armor_featherline_bk Black (section 7.2).
- Look: minimalist light plate vest: thin swimmer-cut front and back plates on skeletonised laser-cut side straps and thin shoulder straps, no stomach panel, no pouches.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Harness`. 5k–7k.

**armor_flak9: Olive Flak-9 Vest** (Bastel; product "Flak-9 Vest"), class 2, thorax front/back/side, stomach front/back. Olive #545A3E. Colour variants on this mesh: armor_flak9_wl Woodland, armor_flak9_mg Mossgrid, armor_flak9_ag Ashgrid (section 7.2).
- Look: quilted soft flak vest: horizontal stitched channels front and back, full wrap-around sides, a **raised padded collar**, front closure with snaps, no pouches.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Collar`, `LowerTorso_Flap`. 6k–8k.

**armor_gatekeeper: Grey Gatekeeper Wrap Vest** (Bastel; product "Gatekeeper Wrap Vest"), class 3, thorax and stomach all round. Grey #626462. Colour variants on this mesh: armor_gatekeeper_ag Ashgrid, armor_gatekeeper_bk Black (section 7.2).
- Look: smooth wraparound soft armour: thick front and back panels, wrap-around side panels, a belt-line **skirt** round the front, back and sides, no pouches.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Harness`, `LowerTorso_Flap` (front, back and sides as one belt-line skirt). 6k–8k.

**armor_slab: Bastel Slab single-plate vest**, class 4, thorax front only. Dark #262724.
- Look: one thick front plate in a plate bag hung on simple shoulder straps and a thin back strap (no back plate). Clearly front-only.
- Meshes: `UpperTorso_Front`, `UpperTorso_Harness`. 3k–5k.

**armor_pi4: Ranger Green PI-4 Patrol Vest** (Bastel; product "PI-4 Patrol Vest"), class 4, thorax and stomach front/back. Ranger green #60644A. Shape: soft outer vest with front/back pocket panels, a radio pouch and a fictional "PATROL" ID panel. Colour variants on this mesh: armor_pi4_bk Black, armor_pi4_mg Mossgrid (section 7.2).
- Look: standard plate carrier: front and back plate bags, elastic cummerbund, padded shoulders, a stomach soft-armour extension under the front plate, drag handle.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Cummerbund`, `UpperTorso_Harness`, `LowerTorso_Flap`. 7k–9k.

**armor_kiln: Sand Kiln Ceramic Vest** (Bastel), class 5, thorax front/back, stomach front. Sand #968464.
- Look: heavy ceramic-plate vest: visibly deep front/back plate bags, wide **padded shoulders**, stomach panel in front, heavy-duty buckles, no pouches.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Harness`, `LowerTorso_Flap`. 7k–10k.

**armor_pi5s: Bastel PI-5S plate vest with side plates**, class 5, thorax and stomach all round. Coyote #766248.
- Look: PI-4 family but thicker, with **side plate pockets** in a thick cummerbund, a stomach and lower-back panel, padded shoulders.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Cummerbund`, `UpperTorso_Harness`, `LowerTorso_Flap`. 8k–11k.

**armor_rampart: Kordava Rampart heavy assault armor**, class 6, thorax and stomach all round. **Woodland** (base #464E38).
- Look: heavy eastern assault armour: thick front/back plates, high padded **collar**, wrap-around sides, long stomach and **groin flap**, thick padded shoulder straps, all in woodland print.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Collar`, `UpperTorso_Cummerbund`, `LowerTorso_Flap`. 10k–13k.

**armor_citadel: Kordava Citadel heavy armor with shoulder guards**, class 6, thorax, stomach, both arms. Dark #262724.
- Look: the heaviest suit: very thick plates, collar, groin flap, and **large articulated shoulder guards** down the upper arms (2–3 overlapping plates per side). Bulkiest silhouette in the game.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Collar`, `LowerTorso_Flap`, `LeftUpperArm_Guard`, `RightUpperArm_Guard`. 11k–14k.
- Shoulder guards: wrap the UpperArm box from Y = +0.6 down to about −0.1 studs (arm centre), 0.12–0.2 studs off the arm, outer side only bulging.

**Colourways.** Soft vests in woodland and our two pixel camos (Mossgrid green, Ashgrid grey), like the BRM5 vest shots; solid colours for the rest. Textures per section 7.2.

**armor_flak9_wl: Woodland Flak-9 Vest** (colour variant of armor_flak9): same mesh, Woodland camo print (main colour #464E38); camo: needs its own albedo map.

**armor_flak9_mg: Mossgrid Flak-9 Vest** (colour variant of armor_flak9): same mesh, Mossgrid green pixel camo print (main colour #4E5C3E); camo: needs its own albedo map.

**armor_flak9_ag: Ashgrid Flak-9 Vest** (colour variant of armor_flak9): same mesh, Ashgrid grey pixel camo print (main colour #848880); camo: needs its own albedo map.

**armor_gatekeeper_ag: Ashgrid Gatekeeper Wrap Vest** (colour variant of armor_gatekeeper): same mesh, Ashgrid grey pixel camo print (main colour #848880); camo: needs its own albedo map.

**armor_gatekeeper_bk: Black Gatekeeper Wrap Vest** (colour variant of armor_gatekeeper): same mesh, black #181818; solid colour: tint-ready base meshes, own textures optional.

**armor_pi4_bk: Black PI-4 Patrol Vest** (colour variant of armor_pi4): same mesh, black #181818; solid colour: tint-ready base meshes, own textures optional.

**armor_pi4_mg: Mossgrid PI-4 Patrol Vest** (colour variant of armor_pi4): same mesh, Mossgrid green pixel camo print (main colour #4E5C3E); camo: needs its own albedo map.

**armor_undercover_tn: Tan Undercover Vest** (colour variant of armor_undercover): same mesh, tan #A08C68; solid colour: tint-ready base meshes, own textures optional.

**armor_featherline_bk: Black Featherline Plate Vest** (colour variant of armor_featherline): same mesh, black #181818; solid colour: tint-ready base meshes, own textures optional.

---

## 4. Rigs (23 chest rigs and belts) and plate carriers (25), Rig slot

Common: worn **over** body armor; modelled over the bare uniform with the inner face at 0.10 studs (1.3). Split into `UpperTorso_Front` (all front pouches and the front panel), `UpperTorso_Back` (back panel, back pouches, hydration pocket), `UpperTorso_Harness` (shoulder straps, X- or H-harness, side straps) and `LowerTorso_Belt` where there is a belt. The pouch counts match the stand-ins and the inventory grid (grid size given). Pouches: magazine pouches (open-top with bungee retention or flap with buckle), general-purpose pouches, admin panel, radio pouch, dump pouch on the belt. Front pouch depth ≤ 0.45 studs off the torso.

### 4.1 Chest rigs and belts

**rig_strap: Olive Strap Chest Rig** (product "Strap Chest Rig"), grid 4×1. Olive #545A3E. Colour variants on this mesh: rig_strap_bk Black, rig_strap_cy Coyote (section 7.2).
- Look: simple chest rig: four flapped magazine pouches in one row on a chest panel, **H-harness** over the shoulders and down the back, no belt.
- Meshes: `UpperTorso_Front`, `UpperTorso_Harness`. 4k–6k.

**rig_tactical: Tactical chest rig** (no brand), grid 4×3. Ranger green #60644A.
- Look: classic chest rig: a chest panel with four rifle-magazine pouches in a row plus a row of small utility pouches above, H-harness over the shoulders, belt at the bottom with a dump pouch.
- Meshes: `UpperTorso_Front`, `UpperTorso_Harness`, `LowerTorso_Belt`. 6k–8k.

**rig_bandolier: Oakhurne Crossdraw bandolier**, grid 3×1. Coyote #766248.
- Look: a canvas cartridge bandolier worn diagonally from the left shoulder to the right hip, a row of 5–6 small snap pockets along it, a second thinner strap the other way on the back.
- Meshes: `UpperTorso_Front` (front run of the strap + pockets), `UpperTorso_Back`. 3k–5k.

**rig_beltline: Oakhurne Beltline battle belt**, grid 5×1. Ranger green #60644A.
- Look: padded battle belt with a cobra-style buckle, four pouches round the front (two rifle mag, two pistol mag), a dump pouch at the back, an IFAK pouch on the right side-back, no chest piece.
- Meshes: `LowerTorso_Belt` (all of it). 4k–6k.

**rig_minnow: Black Minnow Placard** (Whitlow; product "Minnow Placard"), grid 3×1. Black #181818. Colour variants on this mesh: rig_minnow_cy Coyote, rig_minnow_rg Ranger Green (section 7.2).
- Look: micro placard: a small slim panel with three magazine pouches in a row, slim X-harness on the back.
- Meshes: `UpperTorso_Front`, `UpperTorso_Harness`. 4k–5.5k.

**rig_fieldman: Woodland Fieldman Chest Rig** (Kordava; product "Fieldman Chest Rig"), grid 5×2. **Woodland** (base #464E38). Colour variants on this mesh: rig_fieldman_od Olive, rig_fieldman_bk Black (section 7.2).
- Look: large full-front canvas chest rig: **two rows** of flapped pouches covering the whole front (five tall mags low, five utility high), a belt, a simple cross harness.
- Meshes: `UpperTorso_Front`, `UpperTorso_Harness`, `LowerTorso_Belt`. 5k–7k.

**rig_recce: Tan Recce Chest Rig** (Oakhurne; product "Recce Chest Rig"), grid 6×1. Tan #A08C68. Colour variants on this mesh: rig_recce_bk Black, rig_recce_vd Veldt (section 7.2).
- Look: wide low recon rig: one low row of four mag pouches across the chest plus a **side wing** pocket at each end, an X-harness.
- Meshes: `UpperTorso_Front`, `UpperTorso_Harness`. 5k–7k.

**rig_split6: Ranger Green Split-6 Chest Rig** (Whitlow; product "Split-6 Chest Rig"), grid 6×2. Ranger green #60644A. Colour variants on this mesh: rig_split6_bk Black, rig_split6_cy Coyote, rig_split6_vd Veldt (section 7.2).
- Look: split-front chest rig: two halves zipping in the middle, six pouches in a 6×2 layout (three columns per half, two rows), an H-harness, a belt.
- Meshes: `UpperTorso_Front`, `UpperTorso_Harness`, `LowerTorso_Belt`. 6k–8k.

**rig_brigand: Kordava Brigand assault chest rig**, grid 5×3. Olive #545A3E.
- Look: large assault rig: two rows of pouches (four mags low, four utility high), a radio pouch, a canteen on the back of the belt, padded harness.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back` (canteen pocket / hydration), `UpperTorso_Harness`, `LowerTorso_Belt`. 7k–9k.

**rig_haul4: Coyote Haul-4 Chest Rig** (Oakhurne; product "Haul-4 Chest Rig"), grid 4×4. Coyote #766248. Colour variants on this mesh: rig_haul4_bk Black (section 7.2).
- Look: heavy load chest rig: two rows of four large pouches, a back panel with a hydration pocket, a padded belt with side pouches.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Harness`, `LowerTorso_Belt`. 7k–9k.

**rig_packmule: Oakhurne Packmule load rig**, grid 6×3. Grey #626462.
- Look: the biggest rig: chest panel with two rows of six pouches, a large back pack panel (flat assault pouch) on the back, padded yoke, belt with side pouches. Clearly the most loaded rig.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Harness`, `LowerTorso_Belt`. 8k–9k.

**Colourways.** Textures per section 7.2.

**rig_strap_bk: Black Strap Chest Rig** (colour variant of rig_strap): same mesh, black #181818; solid colour: tint-ready base meshes, own textures optional.

**rig_strap_cy: Coyote Strap Chest Rig** (colour variant of rig_strap): same mesh, coyote #766248; solid colour: tint-ready base meshes, own textures optional.

**rig_fieldman_od: Olive Fieldman Chest Rig** (colour variant of rig_fieldman): same mesh, olive #545A3E; solid colour of a camo base: needs its own albedo map.

**rig_fieldman_bk: Black Fieldman Chest Rig** (colour variant of rig_fieldman): same mesh, black #181818; solid colour of a camo base: needs its own albedo map.

**rig_recce_bk: Black Recce Chest Rig** (colour variant of rig_recce): same mesh, black #181818; solid colour: tint-ready base meshes, own textures optional.

**rig_recce_vd: Veldt Recce Chest Rig** (colour variant of rig_recce): same mesh, Veldt camo print (main colour #807658); camo: needs its own albedo map.

**rig_split6_bk: Black Split-6 Chest Rig** (colour variant of rig_split6): same mesh, black #181818; solid colour: tint-ready base meshes, own textures optional.

**rig_split6_cy: Coyote Split-6 Chest Rig** (colour variant of rig_split6): same mesh, coyote #766248; solid colour: tint-ready base meshes, own textures optional.

**rig_split6_vd: Veldt Split-6 Chest Rig** (colour variant of rig_split6): same mesh, Veldt camo print (main colour #807658); camo: needs its own albedo map.

**rig_minnow_cy: Coyote Minnow Placard** (colour variant of rig_minnow): same mesh, coyote #766248; solid colour: tint-ready base meshes, own textures optional.

**rig_minnow_rg: Ranger Green Minnow Placard** (colour variant of rig_minnow): same mesh, ranger green #60644A; solid colour: tint-ready base meshes, own textures optional.

**rig_haul4_bk: Black Haul-4 Chest Rig** (colour variant of rig_haul4): same mesh, black #181818; solid colour: tint-ready base meshes, own textures optional.

### 4.2 Plate carriers (armored rigs)

Common: a plate carrier **with pouches** (unlike the slick Armor items): plate bags at the class depth (table 1.6) with the pouch row on top of the front plate. Front plate + pouches = `UpperTorso_Front`. All the class/coverage rules of section 3 apply.

**carrier_patrolman: Bastel Patrolman load-bearing vest**, class 2, thorax and stomach front/back. Navy #2C3240. Shape: soft vest with two big cargo pockets and a radio on the shoulder (no high-vis).
- Look: police load-bearing vest: soft armour panels, radio pouch, two pistol-mag and two rifle-mag pouches, cuff pouch, a stomach extension, blank back-panel label.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Harness`, `LowerTorso_Flap`. 8k–10k.

**carrier_lpv2: Tan LPV-2 Plate Carrier** (Wrenfold; product "LPV-2 Plate Carrier"), class 3, thorax front/back. Tan #A08C68. Shape: low-profile carrier, smooth front with a kangaroo pouch, no external mags. Colour variants on this mesh: carrier_lpv2_bk Black, carrier_lpv2_rg Ranger Green, carrier_lpv2_vd Veldt (section 7.2).
- Look: light plate carrier: thin plates, three-mag pouch row on the front, slim elastic cummerbund, thin shoulder straps.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Cummerbund`, `UpperTorso_Harness`. 8k–10k.

**carrier_drift3: Grey Drift-3 Plate Carrier** (Faircrest; product "Drift-3 Plate Carrier"), class 3, thorax front/back/side. Grey #626462. Shape: asymmetric: radio pouch high left, dump pouch low right, medical pouch centre, hydration back panel. Colour variants on this mesh: carrier_drift3_bk Black, carrier_drift3_cy Coyote (section 7.2).
- Look: chest rig with a thin plate panel inside: five-mag row, side armour in the cummerbund, admin pouch on top.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Cummerbund`, `UpperTorso_Harness`. 8k–11k.

**carrier_lowline4: Black Lowline-4 Plate Harness** (Corran; product "Lowline-4 Plate Harness"), class 4, thorax front only. Black #181818. Shape: single front plate on an H-harness, no back plate. Colour variants on this mesh: carrier_lowline4_cy Coyote (section 7.2).
- Look: low-vis slick plate carrier: plates only, **no pouches** except a flat kangaroo pocket inside the front plate bag and a small admin flap. Clean, minimal.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Cummerbund`, `UpperTorso_Harness`. 7k–9k.

**carrier_rook: Black Rook Plate Carrier** (Wrenfold; product "Rook Plate Carrier"), class 4, thorax and stomach front/back. Dark #262724. Shape: plate carrier with a 6-mag front flap. Colour variants on this mesh: carrier_rook_cy Coyote, carrier_rook_rg Ranger Green, carrier_rook_vd Veldt (section 7.2).
- Look: plate carrier with a stomach panel, six-mag row (two rows of three, short), radio pouch on the left shoulder, drag handle.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Harness`, `LowerTorso_Flap`. 9k–12k.

**carrier_phalanx: Olive Phalanx Plate Carrier** (Lanholm; product "Phalanx Plate Carrier"), class 4, thorax front/back/side, stomach front. Olive #545A3E. Shape: tall plates + side plates + lower kidney flaps; smooth front plate bag, hydration tube over the shoulder. Colour variants on this mesh: carrier_phalanx_bk Black, carrier_phalanx_cy Coyote (section 7.2).
- Look: full plate carrier with two rows of pouches (three mags low, three utility high), side plate pockets, stomach flap.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Cummerbund`, `UpperTorso_Harness`, `LowerTorso_Flap`. 10k–12k.

**carrier_trench5: Woodland Trench-5 Split Carrier** (Kordava; product "Trench-5 Split Carrier"), class 5, thorax front/back, stomach front. **Woodland** (base #464E38). Shape: carrier with an integrated split-front chest rig (zip seam down the middle, mags in two columns). Colour variants on this mesh: carrier_trench5_vd Veldt, carrier_trench5_rg Ranger Green (section 7.2).
- Look: eastern-style heavy carrier in woodland print: thick plates, four flap-top mag pouches, stomach panel, a grenade pouch pair, padded shoulders.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Harness`, `LowerTorso_Flap`. 10k–12k.

**carrier_breacher: Black Breacher Assault Carrier** (Lanholm; product "Breacher Assault Carrier"), class 5, thorax front/back/side, stomach front/back. Dark #262724. Shape: big front admin/breaching pouch, side plates, groin flap. Colour variants on this mesh: carrier_breacher_cy Coyote, carrier_breacher_vd Veldt (section 7.2).
- Look: assault carrier: thick plates, two rows of pouches, a breaching-tool loop and small pry bar sheath on the back, side plates, stomach flap, groin-free.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Cummerbund`, `UpperTorso_Harness`, `LowerTorso_Flap`. 11k–13k.

**carrier_hold6: Ranger Green Hold-6 Wrap Vest** (Bastel; product "Hold-6 Wrap Vest"), class 6, thorax and stomach all round. Ranger green #60644A. Shape: full-coverage wraparound armour vest with collar and lower-back skirt (not a pouch panel). Colour variants on this mesh: carrier_hold6_bk Black (section 7.2).
- Look: heaviest carrier: very thick plates, padded collar, **shoulder guards**, groin flap, two rows of pouches, side plates.
- Meshes: `UpperTorso_Front`, `UpperTorso_Back`, `UpperTorso_Collar`, `LeftUpperArm_Guard`, `RightUpperArm_Guard`, `LowerTorso_Flap`. 12k–14k.

**Colourways.** Black, Coyote, Ranger Green, our Veldt camo and Woodland where the real kit comes in it. Textures per section 7.2.

**carrier_lpv2_bk: Black LPV-2 Plate Carrier** (colour variant of carrier_lpv2): same mesh, black #181818; solid colour: tint-ready base meshes, own textures optional.

**carrier_lpv2_rg: Ranger Green LPV-2 Plate Carrier** (colour variant of carrier_lpv2): same mesh, ranger green #60644A; solid colour: tint-ready base meshes, own textures optional.

**carrier_lpv2_vd: Veldt LPV-2 Plate Carrier** (colour variant of carrier_lpv2): same mesh, Veldt camo print (main colour #807658); camo: needs its own albedo map.

**carrier_drift3_bk: Black Drift-3 Plate Carrier** (colour variant of carrier_drift3): same mesh, black #181818; solid colour: tint-ready base meshes, own textures optional.

**carrier_drift3_cy: Coyote Drift-3 Plate Carrier** (colour variant of carrier_drift3): same mesh, coyote #766248; solid colour: tint-ready base meshes, own textures optional.

**carrier_rook_cy: Coyote Rook Plate Carrier** (colour variant of carrier_rook): same mesh, coyote #766248; solid colour: tint-ready base meshes, own textures optional.

**carrier_rook_rg: Ranger Green Rook Plate Carrier** (colour variant of carrier_rook): same mesh, ranger green #60644A; solid colour: tint-ready base meshes, own textures optional.

**carrier_rook_vd: Veldt Rook Plate Carrier** (colour variant of carrier_rook): same mesh, Veldt camo print (main colour #807658); camo: needs its own albedo map.

**carrier_phalanx_bk: Black Phalanx Plate Carrier** (colour variant of carrier_phalanx): same mesh, black #181818; solid colour: tint-ready base meshes, own textures optional.

**carrier_phalanx_cy: Coyote Phalanx Plate Carrier** (colour variant of carrier_phalanx): same mesh, coyote #766248; solid colour: tint-ready base meshes, own textures optional.

**carrier_trench5_vd: Veldt Trench-5 Split Carrier** (colour variant of carrier_trench5): same mesh, Veldt camo print (main colour #807658); camo: needs its own albedo map.

**carrier_trench5_rg: Ranger Green Trench-5 Split Carrier** (colour variant of carrier_trench5): same mesh, ranger green #60644A; solid colour of a camo base: needs its own albedo map.

**carrier_breacher_cy: Coyote Breacher Assault Carrier** (colour variant of carrier_breacher): same mesh, coyote #766248; solid colour: tint-ready base meshes, own textures optional.

**carrier_breacher_vd: Veldt Breacher Assault Carrier** (colour variant of carrier_breacher): same mesh, Veldt camo print (main colour #807658); camo: needs its own albedo map.

**carrier_hold6_bk: Black Hold-6 Wrap Vest** (colour variant of carrier_hold6): same mesh, black #181818; solid colour: tint-ready base meshes, own textures optional.

**carrier_lowline4_cy: Coyote Lowline-4 Plate Harness** (colour variant of carrier_lowline4): same mesh, coyote #766248; solid colour: tint-ready base meshes, own textures optional.

---

## 5. Backpacks (16), on `UpperTorso`

Five backpack types from the BRM5 pack shots (`design/references/brm5/backpacks/pack-1..5.png`); shapes, sizes and slot rules in **gear-modular-requests.md section 13**. All sit **high and tight** on the back, about torso width, top edge near the shoulder line. Meshes for every pack: `UpperTorso_Back` (bag body, pockets, lid), `UpperTorso_Harness` (shoulder straps down the chest front, sternum strap). Clean factory-new finish like the rest of the gear.

**daypack: Ranger Green Canvas Daypack** (product "Canvas Daypack"), type 1 slim daypack, grid 4×5. Ranger green #60644A, straps #424036. Colour variants on this mesh: daypack_bk Black, daypack_vd Veldt (section 7.2).
- Look: slim daypack: one flat zip-round main compartment, a small zipped front pocket in the lower half, thin side compression straps, slim padded shoulder straps with a sternum strap, grab handle. Depth ≤ 0.35 studs.
- Meshes: `UpperTorso_Back`, `UpperTorso_Harness`. 4k–6k.

**pack_medic: Coyote Medic Assault Bag** (Tarnby; product "Medic Assault Bag"), type 2, grid 5×4. Coyote #766248. Colour variants on this mesh: pack_medic_bk Black, pack_medic_vd Veldt (section 7.2).
- Look: square medical bag: zip-round clamshell opening, MOLLE webbing rows across the face and sides, a blank square ID patch panel (no red cross, no text), two grab handles. Depth ≈ 0.4 studs.
- Meshes: `UpperTorso_Back`, `UpperTorso_Harness`. 5k–7k.

**pack_patrol: Black Patrol Pack** (Kordava; product "Patrol Pack"), type 4 three-day patrol pack, grid 5×5. Black #181818. Colour variants on this mesh: pack_patrol_cy Coyote, pack_patrol_rg Ranger Green (section 7.2).
- Look: tall rounded pack: main bag with a curved zip, **two stacked front pockets**, side compression straps, padded straps. Depth ≈ 0.45 studs.
- Meshes: `UpperTorso_Back`, `UpperTorso_Harness`. 5k–8k.

**pack_assault: Coyote Three-Day Assault Pack** (Fellwright; product "Three-Day Assault Pack"), type 3, grid 5×6. Coyote #766248. Colour variants on this mesh: pack_assault_bk Black, pack_assault_rg Ranger Green, pack_assault_vd Veldt (section 7.2).
- Look: boxy three-day assault pack: full MOLLE face and sides, an admin pocket at the top, side compression straps, hydration port. Depth ≈ 0.5 studs.
- Meshes: `UpperTorso_Back`, `UpperTorso_Harness`. 6k–8k.

**pack_ruck: Black Field Rucksack** (Fellwright; product "Field Rucksack"), type 5, grid 6×7. Black #181818. Colour variants on this mesh: pack_ruck_od Olive, pack_ruck_wl Woodland (section 7.2).
- Look: the big rucksack: tall main bag with a drawstring collar under a **top lid** with a buckle, **two large side pouches**, a front pocket, heavy padded straps. The biggest pack; still within X ±0.95 studs so the arms don't clip. Depth ≈ 0.55 studs.
- Meshes: `UpperTorso_Back`, `UpperTorso_Harness`. 7k–9k.

**Colourways.** Textures per section 7.2.

**daypack_bk: Black Canvas Daypack** (colour variant of daypack): same mesh, black #181818; solid colour: tint-ready base meshes, own textures optional.

**daypack_vd: Veldt Canvas Daypack** (colour variant of daypack): same mesh, Veldt camo print (main colour #807658); camo: needs its own albedo map.

**pack_medic_bk: Black Medic Assault Bag** (colour variant of pack_medic): same mesh, black #181818; solid colour: tint-ready base meshes, own textures optional.

**pack_medic_vd: Veldt Medic Assault Bag** (colour variant of pack_medic): same mesh, Veldt camo print (main colour #807658); camo: needs its own albedo map.

**pack_patrol_cy: Coyote Patrol Pack** (colour variant of pack_patrol): same mesh, coyote #766248; solid colour: tint-ready base meshes, own textures optional.

**pack_patrol_rg: Ranger Green Patrol Pack** (colour variant of pack_patrol): same mesh, ranger green #60644A; solid colour: tint-ready base meshes, own textures optional.

**pack_assault_bk: Black Three-Day Assault Pack** (colour variant of pack_assault): same mesh, black #181818; solid colour: tint-ready base meshes, own textures optional.

**pack_assault_rg: Ranger Green Three-Day Assault Pack** (colour variant of pack_assault): same mesh, ranger green #60644A; solid colour: tint-ready base meshes, own textures optional.

**pack_assault_vd: Veldt Three-Day Assault Pack** (colour variant of pack_assault): same mesh, Veldt camo print (main colour #807658); camo: needs its own albedo map.

**pack_ruck_od: Olive Field Rucksack** (colour variant of pack_ruck): same mesh, olive #545A3E; solid colour: tint-ready base meshes, own textures optional.

**pack_ruck_wl: Woodland Field Rucksack** (colour variant of pack_ruck): same mesh, Woodland camo print (main colour #464E38); camo: needs its own albedo map.

---

## 6. Worn kit (33)

### 6.1 Headsets (6), on `Head`
**Sizes are superseded by gear-modular-requests.md section 9** (bigger cups from the BRM5 shots: 0.6–0.7 studs tall, 0.25–0.3 studs past the head side, band over the top). The rest still holds. Common: must fit **under every helmet**: cups at the ears (X = ±0.6 studs head sides, centred at Y ≈ 0, Z ≈ 0), cup thickness ≤ 0.22 studs off the head; comms headsets use a **behind-the-head nape band** (round the back of the head at Y ≈ −0.2…−0.4 studs), not an over-the-top headband, so helmets sit over them. The ear defenders (headset_shell) keep a thin over-the-top band, 0.02–0.05 studs off the head (it lies under the helmet's 0.08 clearance). Boom mics sit on the character's **left** cup (−X), arm curving forward to the mouth corner (Y ≈ −0.35 studs, Z ≈ −0.62).

**headset_tap1: Quillmere Tap-1 radio earpiece**. Black #181818.
- Look: a single in-ear earpiece in the left ear with a clear coiled acoustic tube running down behind the ear to the collar. Coil ends on the Head (Y ≥ −0.6).
- Meshes: `Head_Earpiece` (earpiece + tube). 400–800.

**headset_shell: Quillmere Shell passive ear defenders**. Olive #545A3E.
- Look: chunky passive ear muffs: large oval cups, thin steel-wire headband over the top, foam cushions.
- Meshes: `Head_Cups`, `Head_Band`. 1.5k–2.5k.

**headset_hush3: Sorvik Hush-3 electronic ear protection**. Black #181818.
- Look: slim electronic hearing protection: low-profile cups with a small battery bulge and two knobs, short stubby antenna-free, nape band.
- Meshes: `Head_Cups`, `Head_Band`. 1.5k–2.5k.

**headset_relay: Quillmere Relay comms headset**. Black #181818. (Operator presets show this look by default: high priority.)
- Look: tactical comms headset: large cups with a cable down the left side, nape band, boom mic on the left, volume knobs.
- Meshes: `Head_Cups`, `Head_Band`, `Head_Mic`. 2k–3k.

**headset_sentinel: Varrow Sentinel-6 comms headset**. Tan #A08C68.
- Look: like the Relay with squarer cups and a fabric-covered nape band, tan.
- Meshes: `Head_Cups`, `Head_Band`, `Head_Mic`. 2k–3k.

**headset_ridgeline: Kordava Ridgeline amplified headset**. Ranger green #60644A.
- Look: amplified headset with ribbed cups, short stub antenna on the right cup, boom mic, nape band.
- Meshes: `Head_Cups`, `Head_Band`, `Head_Mic`. 2k–3k.

### 6.2 Face covers (12), on `Head` (+ `UpperTorso_Neck`)
Common: cloth hugs the head box snugly (0.02–0.04 studs off; shemagh folds up to 0.12), with real fabric folds; openings shaped to the blocky face so the classic face's eyes stay visible (eye line at Y ≈ +0.05…+0.3 studs on the front face). The part that drapes onto the collar is a separate `UpperTorso_Neck` mesh (sits on top of the torso around the neck hole, inside X ±0.4). Must fit under helmets, headsets and eyewear. One mesh per type; other colours of a type are colour variants (same mesh, own textures or a tint). Full brief: gear-modular-requests.md section 12.

**face_balaclava_od: Olive Open-Face Balaclava** (Lowmere). Olive #545A3E. Base of the open-face colourways.
- Look: knit balaclava over crown, sides, back of the head and under the chin, with one large open face from the brows to just under the mouth (face opening X ±0.42, Y +0.27…−0.45 studs), a rolled ribbed edge round the opening, the neck skirt tucked onto the collar.
- Meshes: `Head_Mask`, `UpperTorso_Neck`. 1k–2.5k.
- Finish: fine knit pattern in the normal map, pilling, faded at the forehead.

**face_balaclava_bk: Black Open-Face Balaclava** (Lowmere). Black #181818. Colour variant of face_balaclava_od (same mesh, black dye). (Preset default.)

**face_balaclava_tn: Tan Open-Face Balaclava** (Lowmere). Tan #A08C68. Colour variant of face_balaclava_od (same mesh, tan dye).

**face_balaclava_slot: Black Eye-Slot Balaclava** (Cairnfield). Black #181818.
- Look: knit balaclava covering the whole head and face except one narrow horizontal slot across both eyes (X ±0.43, Y +0.03…+0.24 studs), a slightly thicker nose/mouth panel, flat seam over the crown, neck skirt on the collar.
- Meshes: `Head_Mask`, `UpperTorso_Neck`. 1k–2.5k.
- Finish: fine knit, damp-dark at the mouth, stitched edge round the slot.

**face_skimask: Black Three-Hole Ski Mask** (Cairnfield). Black #181818.
- Look: knit ski mask over the whole head with two separate oval eye holes (each about 0.25 × 0.24 studs, centres X ±0.23, Y ≈ +0.13) and a mouth hole (about 0.36 × 0.19 studs, centre Y ≈ −0.28), ribbed edges round every hole, a short rolled hem at the neck.
- Meshes: `Head_Mask`, `UpperTorso_Neck`. 1k–2.5k.
- Finish: coarser knit than the balaclavas, slight fuzz on the edges.

**face_gaiter: Veldt Neck Gaiter** (Cairnfield). Veldt camo: tan #807658 base with olive and coyote blotches (our own pattern, same as the Veldt Patrol Cap).
- Look: stretchy fabric tube round the neck pulled up over the nose and mouth to Y ≈ −0.03 studs, gathered folds under the chin and at the back of the neck, lower edge bunched on the collar.
- Meshes: `Head_Wrap`, `UpperTorso_Neck`. 1k–2k.
- Finish: thin stretch fabric, printed camo slightly faded where it folds.

**face_gaiter_cy: Coyote Neck Gaiter** (Cairnfield). Coyote #766248, plain. Colour variant of face_gaiter (same mesh, own plain texture).

**face_shemagh_sd: Sand Shemagh** (Cairnfield). Sand #968464. (Preset default.)
- Look: a large cotton scarf wrapped round the lower face and neck: covers mouth and nose up to Y ≈ −0.05 studs, thick knot and loose tail at the left side of the neck, woven grid pattern with a dark border stripe and tassels.
- Meshes: `Head_Wrap`, `UpperTorso_Neck` (folds and tail on the collar). 2k–4k.

**face_shemagh_od: Olive Shemagh** (Cairnfield). Olive #545A3E with black weave. Colour variant of face_shemagh_sd (same mesh).

**face_halfmask: Cairnfield Rook half-mask**. Dark #262724, filter black.
- Look: neoprene half-face mask over nose and mouth with a moulded vent/filter disc at the mouth, elastic straps round the back of the head.
- Meshes: `Head_Mask`. 1k–2k.

**face_visage: Bastel Visage steel face mask**, class 2, face and jaw. Steel #5A5C58.
- Look: pressed steel face mask: smooth curved plate covering the face, eye slot, breathing holes at the mouth, riveted leather straps round the head. Menacing, old-school.
- Meshes: `Head_Mask` (plate + straps). 2k–3.5k.
- Finish: dull painted steel worn to bright metal on the edges, rust in the holes, scratches.

**face_fm3: Varrow FM-3 ballistic face mask**, class 3, face and jaw. Dark #262724, lenses smoke.
- Look: moulded aramid ballistic mask: full face, two separate eye openings with smoked lenses, nose ridge, vent holes at the mouth, padded straps.
- Meshes: `Head_Mask`, `Head_Lens` (alpha 0.4, #282C28). 2.5k–4k.
- Finish: matte painted composite, chips at the edges.

### 6.3 Eyewear (6), on `Head`
Common: lenses just in front of the face (front face is at Z = −0.6 studs; lenses at Z −0.62…−0.70), eye line centred at Y ≈ +0.15 studs, frame temples run back along the head sides to the ears (X ±0.62). Goggle straps wrap the head at 0.02–0.05 studs (under helmets).

**eyes_rimline: Oswin Rimline framed shooting glasses**. Full dark-brown acetate rectangular frame, clear lenses (see gear-modular-requests.md section 11).

**eyes_clearline: Clearholt Clearline shooting glasses**. Clear lens #C8D2D6 (alpha 0.25), black frame.
- Look: wrap-around clear shooting glasses, single shield lens, thin rubber-tipped arms.
- Meshes: `Head_Frame`, `Head_Lens`. 600–1.2k.

**eyes_pilot: Halcyne Pilot sunglasses**. Gold frame #B0965C, smoke lenses #282C28 (alpha 0.75).
- Look: aviator-style sunglasses: teardrop lenses, double bridge, thin metal frame and arms.
- Meshes: `Head_Frame` (metalness 1, worn gold), `Head_Lens`. 800–1.5k.

**eyes_shade2: Halcyne Shade-2 ballistic glasses**. Smoke lens #282C28 (alpha 0.8), black frame. (Preset default.)
- Look: sporty ballistic sunglasses: half-frame, single wrap lens, thick arms.
- Meshes: `Head_Frame`, `Head_Lens`. 600–1.2k.

**eyes_amberline: Brisa Amberline ballistic glasses**. Amber lens #C48C34 (alpha 0.6), black frame.
- Look: like the Shade-2 with an amber lens and a fuller frame.
- Meshes: `Head_Frame`, `Head_Lens`. 600–1.2k.

**eyes_gale: Clearholt Gale ballistic goggles**. Smoke lens #282C28 (alpha 0.85), black frame and strap. (Preset default.)
- Look: low-profile ballistic goggles: wide single lens in a soft rubber frame with vents, wide elastic strap round the head.
- Meshes: `Head_Frame` (frame + strap), `Head_Lens`. 1k–2k.

**eyes_dustguard: Brisa Dustguard goggles**. Amber lens #C48C34 (alpha 0.6), tan strap #A08C68.
- Look: bigger dust goggles: thick foam-lined frame, larger lens, wide tan strap with a slider.
- Meshes: `Head_Frame`, `Head_Lens`. 1.2k–2.5k.

### 6.4 Armbands (4), on `LeftUpperArm`
Common: a fabric band round the left upper arm over the uniform sleeve: height 0.26 studs, centred at Y ≈ +0.12 studs of the UpperArm, 0.08–0.13 studs off the arm box (just over the uniform). One shared script; only the colour differs. Look: a strip of cloth/elastic tape wrapped twice and tied or taped, slightly uneven edges, a bit of hook-and-loop overlap.
- Meshes: `LeftUpperArm_Band`. 200–500.

**armband_red: Red armband**. Colour from data RGB (168, 44, 40), #A82C28.

**armband_blue: Blue armband**. Data RGB (44, 78, 156), #2C4E9C.

**armband_yellow: Yellow armband**. Data RGB (196, 164, 40), #C4A428.

**armband_white: White armband**. Data RGB (220, 220, 214), #DCDCD6; dirt shows most on this one.

### 6.5 Melee (5), worn on the left hip, on `LowerTorso`
Common: sheathed on the belt at the character's **left** hip, front-side corner (X ≈ −0.85…−1.06 studs, Z ≈ −0.2…−0.45), handle up, blade hanging down past the LowerTorso along the outside-front of the left thigh (it stays on `LowerTorso`, so keep it within 0.15 studs of the thigh front-side and not wider than X −1.15). The blade is inside the sheath; only the handle (and the axe/hatchet head) show. Item heights in the inventory hint at length.

**melee_fold9: Greystock Fold-9 multitool knife**. Black #181818 pouch.
- Look: closed folding multitool in a small belt pouch with a flap, the tool's handle end just visible.
- Meshes: `LowerTorso_Sheath`. 800–1.5k.

**melee_k4: Ferrow K-4 fixed-blade knife**. Coyote #766248 sheath, black handle.
- Look: combat knife in a moulded sheath: ribbed rubber handle with a guard and pommel above, belt loop and retention strap.
- Meshes: `LowerTorso_Sheath`, `LowerTorso_Handle`. 1k–2k. Sheath ~0.55 studs long.

**melee_cane: Greystock Cane machete**. Dark #262724 canvas sheath.
- Look: long machete in a canvas sheath with a leather tip, wooden riveted handle with a lanyard hole. Sheath ~1.2 studs long, angled 15° backward.
- Meshes: `LowerTorso_Sheath`, `LowerTorso_Handle`. 1.2k–2.5k.

**melee_splitter: Torvin Splitter hatchet**. Strap #424036 holder.
- Look: small hatchet hung head-up in a belt loop: steel head with a leather edge cover, wooden haft.
- Meshes: `LowerTorso_Handle` (haft + loop), `LowerTorso_AxeHead`. 1.2k–2.5k.
- Finish: steel head painted black with a bright honed edge visible under the cover edge, oiled wood.

**melee_breach2: Torvin Breach-2 tactical axe**. Black #181818.
- Look: tactical breaching axe: black steel head with a spike on the back, long synthetic handle with grip texture, carried in a nylon frog head-up.
- Meshes: `LowerTorso_Handle`, `LowerTorso_AxeHead`. 1.5k–3k.

---

### 6.9 2026-12-21 wearables art batch (28 items)

Built by the art queue from Eren's reference shots, each in art/gear/<id>/ on art/gear3d and shipped as its own `<id>.rbxm` (item data: ItemsGearArt.luau; stand-in looks until the art lands). The hats and backpacks of the same batch are the art of older items (`GearArt.ART_ALIAS`): hat_beret, hat_patrol, hat_boonie, hat_watchcap, pack_hollowmere_needle, pack_grimwald_medic, pack_grimwald_tripack, pack_grimwald_patrol3, pack_grimwald_bergen.

**headset_tolvane_bastion: Tolvane Bastion**: headset slot; tan comms headset with boom mic.

**headset_quillmere_c3: Quillmere Comline III**: headset slot; coyote comms headset with boom mic.

**headset_quillmere_c4: Quillmere Comline IV**: headset slot; coyote open U-frame comms headset with boom mic.

**headset_quillmere_c5: Quillmere Comline V**: headset slot; black comms headset with boom mic.

**headset_strake_g1_mic: Strake G-1 Comms**: headset slot; olive hearing protector with boom mic.

**eyes_ostrin_roamer: Ostrin Roamer**: eyewear slot; full-rim spectacles.

**eyes_ostrin_diffract: Ostrin Diffract**: eyewear slot; wrap-around glasses.

**eyes_ostrin_jshield: Ostrin J-Shield**: eyewear slot; rose shield glasses.

**eyes_lumivane_gk50: Lumivane GK-50 Goggles**: eyewear slot; goggles on an olive strap.

**eyes_ostrin_lowline: Ostrin Lowline Goggles**: eyewear slot; low-profile black goggles.

**eyes_lumivane_crossline: Lumivane Crossline**: eyewear slot; clear shield glasses.

**eyes_ostrin_navigator: Ostrin Navigator**: eyewear slot; thin metal spectacles.

**face_hollowmere_kv_open: Olive Hollowmere KV Hood**: faceCover slot; knit hood worn open.

**face_hollowmere_bala: Black Hollowmere Fleece Balaclava**: faceCover slot; fleece, one eye opening.

**face_hollowmere_ski: Black Hollowmere Knit Ski Mask**: faceCover slot; knit, one eye opening.

**hat_ballcap: Ranger Green Ball Cap**: helmet slot; soft cap worn forwards, no armour, no part slots.

**carrier_hollowmere_slick: Veldt Hollowmere Slick Carrier**: rig slot; class 3 plate carrier.

**carrier_strake_ranger: Ranger Green Strake Ranger Carrier**: rig slot; class 3 plate carrier.

**carrier_strake_lv: Veldt Strake LV Carrier**: rig slot; class 4 plate carrier.

**carrier_grimwald_jump: Veldt Grimwald Jump Carrier**: rig slot; class 4 plate carrier.

**carrier_hollowmere_lasercut: Veldt Hollowmere Lasercut Carrier**: rig slot; class 4 plate carrier.

**carrier_grimwald_assaulter: Veldt Grimwald Assaulter Carrier**: rig slot; class 4 plate carrier.

**armor_grimwald_ot2: Woodland Grimwald OT-2 Vest**: armor slot; class 3 full-coverage vest.

**armor_grimwald_iv: Ashgrid Grimwald IV Vest**: armor slot; class 4 full-coverage vest.

**armor_grimwald_k45: Mossgrid Grimwald K-45 Armour**: armor slot; class 4 vest with collar.

**rig_hollowmere_micro: Veldt Hollowmere Micro Rig**: rig slot; micro chest rig.

**rig_strake_ak5: Ranger Green Strake AK-5 Rig**: rig slot; chest rig.

**rig_hollowmere_mk3: Veldt Hollowmere MK-3 Rig**: rig slot; large chest rig.


### 6.10 2026-12-23 wearables art batch (9 items)

Built in Blender from photos of the real products, approved one by one. Shipped as `<id>.rbxm` through docs/art/IMPORTING.md, "Without the Studio importer". rig_strake_ak5 was redone in the same batch and keeps its id. The helmet parts are in gear-modular-requests.md.

**headset_strake_freeman: Strake Freeman V**: headset slot; tan comms headset with boom mic, buttons on the left cup only, no cable at the back.

**face_strake_respirator: Black Strake Half Respirator**: faceCover slot; half mask, two dark grey filters.

**face_strake_m50: Black Strake M-50 Gas Mask**: faceCover slot; full mask, clear lens, no eyewear under it.

**face_grimwald_gp5: Grey Grimwald GP-5 Gas Mask**: faceCover slot; rubber hood, round clear eye pieces, green canister, no eyewear under it.

**carrier_strake_op6: Coyote Strake OP-6 Carrier**: rig slot; class 4 plate carrier.

**rig_grimwald_t56: Olive Grimwald T-56 Chest Rig**: rig slot; plain canvas chest rig.

**rig_grimwald_harrier: Olive Grimwald Harrier Harness**: rig slot; belt harness with a butt pack (there is no belt slot).

**pack_grimwald_trizip: Coyote Grimwald Tri-Zip Pack**: backpack slot; three-zip pack.

**pack_strake_longgun: Coyote Strake Long-Gun Pack**: backpack slot; tall pack with a rifle sleeve.

---

## 7. Runs

Each run is one Codex job of ~5 items, ordered by what players see most: helmets, then armor and plate carriers, then chest rigs, then the backpack and worn kit. Within a family, items AI and operators wear most come first. Reuse one helper per family (gearkit.py) so later runs only vary parameters.

| Run | Items |
|---|---|
| 1 | helmet_ballistic, helmet_cap, helmet_hc1, helmet_bulwark, helmet_arc3 |
| 2 | helmet_tidewater, helmet_hc4_shield, helmet_steelpot, helmet_picket, helmet_visor |
| 3 | helmet_ridge6, helmet_ridge6_mandible, helmet_anvil, helmet_ventline, helmet_tidewater_tn, helmet_halo_visor |
| 4 | vest_plate, vest_soft, vest_heavy, armor_pi4, helmet_fieldcap |
| 5 | carrier_patrolman, carrier_lpv2, carrier_rook, carrier_breacher, carrier_hold6 |
| 6 | carrier_drift3, carrier_lowline4, carrier_phalanx, carrier_trench5, armor_beat2 |
| 7 | armor_undercover, armor_featherline, armor_flak9, armor_kiln, armor_gatekeeper |
| 8 | armor_slab, armor_pi5s, armor_rampart, armor_citadel, rig_tactical |
| 9 | rig_strap, rig_minnow, rig_recce, rig_fieldman, rig_split6 |
| 10 | rig_brigand, rig_haul4, rig_packmule, rig_bandolier, rig_beltline |
| 11 | daypack, headset_relay, face_balaclava_bk, eyes_shade2, eyes_gale |
| 12 | face_shemagh_sd, face_balaclava_od, face_balaclava_tn, face_shemagh_od, face_halfmask |
| 13 | headset_tap1, headset_shell, headset_hush3, headset_sentinel, headset_ridgeline |
| 14 | face_visage, face_fm3, eyes_clearline, eyes_pilot, eyes_amberline, eyes_rimline |
| 15 | eyes_dustguard, armband_red, armband_blue, armband_yellow, armband_white |
| 16 | melee_fold9, melee_k4, melee_cane, melee_splitter, melee_breach2 |
| 17 (optional, not items) | nvg_shroud, nvg_raised (helmet add-ons: NVG mount plate / raised binocular NVG on a mount arm, `Head_` meshes positioned for the high-cut shroud at Y ≈ +0.45 studs front), kneepads (`LeftLowerLeg_Pad`, `RightLowerLeg_Pad`, hard-cap knee pads at the top front of the lower legs) |
| 18 | helmet_pasgt, helmet_sphere, helmet_beanie (gear variety plan; rebuilt types follow the plan's table) |
| 19 | helmet_beret, helmet_beret_bk, helmet_beret_rg, helmet_beret_tn, helmet_patrolcap, helmet_cap_back (soft caps from the BRM5 shots; beret variants are textures only) |
| 20 | face_balaclava_slot, face_skimask, face_gaiter, face_gaiter_cy (face covers from the BRM5 shots; redo face_balaclava_od/bk/tn as open-face, see gear-modular-requests.md section 12) |
| 21 | daypack (rebuild as the slim daypack), pack_medic, pack_patrol, pack_assault, pack_ruck (backpack types 1-5, gear-modular-requests.md section 13) |
| 22–25 | Colourway albedo maps, section 7.2 (no new meshes) |
| 26 (2026-12-20 helmet batch) | helmet_varrow_hc, helmet_eldmark_ridgeback, helmet_ashby_cs, helmet_kordava_k47, helmet_varrow_sf, helmet_wrenfold_caiman, helmet_calder_railback, helmet_varrow_mt, helmet_clearholt_warden, helmet_eldmark_lb, helmet_eldmark_lw, helmet_kordava_k28, helmet_kordava_lynx, helmet_wrenfold_caiman_bump, helmet_varrow_hc_carbon (one Codex job per helmet, pass-4 recipe, true size) |
| 27 (2026-12-21 wearables batch, done by the art queue) | headset_tolvane_bastion, headset_quillmere_c3, headset_quillmere_c4, headset_quillmere_c5, headset_strake_g1_mic, eyes_ostrin_roamer, eyes_ostrin_diffract, eyes_ostrin_jshield, eyes_lumivane_gk50, eyes_ostrin_lowline, eyes_lumivane_crossline, eyes_ostrin_navigator, face_hollowmere_kv_open, face_hollowmere_bala, face_hollowmere_ski, hat_ballcap, carrier_hollowmere_slick, carrier_strake_ranger, carrier_strake_lv, carrier_grimwald_jump, carrier_hollowmere_lasercut, carrier_grimwald_assaulter, armor_grimwald_ot2, armor_grimwald_iv, armor_grimwald_k45, rig_hollowmere_micro, rig_strake_ak5, rig_hollowmere_mk3 |
| 28 (2026-12-23 wearables batch, done in Blender) | headset_strake_freeman, face_strake_respirator, face_strake_m50, face_grimwald_gp5, carrier_strake_op6, rig_grimwald_t56, rig_grimwald_harrier, pack_grimwald_trizip, pack_strake_longgun |

Run 11 starts with the four worn-kit looks every operator preset shows when its slot is empty (comms headset, black balaclava, smoke glasses, goggles), so it may be worth pulling ahead of the rigs.

### 7.1 Checks per item (write them in CHECKS.md, each with the measured value)
1. `rig.json` mesh boxes read back from the exported FBX; every mesh in the FBX is in rig.json and vice versa; every `part` is an R15 name and matches the name prefix.
2. Axes: in the FBX the front is −Z (after import) and the character's left is −X: render the front preview from Roblox −Z and check left/right gear (boom mic on the left, armband on the left arm, melee on the left hip).
3. Fit: no gear triangle inside its body box (except the inner side of a balaclava/armband touching it); helmet inner clearance ≥ 0.08 studs; armor and rig inner faces at their layer (1.3); nothing on the torso past X ±1.06 below Y 0.6 studs; nothing reaches from one R15 part onto another.
4. Front/Back meshes: `UpperTorso_Front` bbox centre Z < −0.07 m, `UpperTorso_Back` > +0.07 m, `Harness`/`Cummerbund`/`Collar` within ±0.07 m.
5. Triangles within the budget; ≤ 12 meshes; each mesh ≤ 10k.
6. UVs: unique, non-overlapping, inside 0–1, all meshes; four maps present; pbr.json covers every mesh.
7. No real logos, real trademark names or real camo pattern names anywhere (textures, names, README).
8. Previews on the grey R15 dummy: 3/4, front, back, left, plus a close-up of the finish; the class reads (table 1.6).


### 7.2 Colourway textures

Colour variants (`ItemVariants.luau`) are the base's mesh in another colour. They need **no new meshes**, only textures, and come in two kinds:

- **Tint (solid colours: Black, Tan, Coyote, Olive, Ranger Green, Grey).** Export the base's fabric meshes **tint-ready**: attribute `Tint = true`, a neutral light-grey ColorMap that keeps the stitching, webbing and wear detail, and the base colour in `SurfaceAppearance.Color`. The game repaints a solid variant by setting `SurfaceAppearance.Color` to its tint (`GearArt.artTint`). Hardware (buckles, plates, lenses, metal) stays untinted: leave `Tint` off on those meshes. Own textures for a solid variant are optional and win when they exist (`assets/Gear/<variant id>.rbxm`).
- **Own albedo (camo prints: Veldt, Woodland, Mossgrid, Ashgrid).** A tint can't draw a camo print, so every camo variant gets its own **ColorMap** (albedo) on the base's UVs; NormalMap, RoughnessMap and MetalnessMap are shared from the base (same mesh, same UVs). Ship it as `assets/Gear/<variant id>.rbxm` (same mesh names as the base). A **solid variant of a camo base** (for example the Olive Fieldman rig) needs its own albedo too: the base print can't be tinted away. Until a variant has its own art the game shows the **base's art untinted** (`camo = true` on the item turns the tint off), never a flat solid tint over the print.

Our own camo prints (never a real camo name, not in textures, file names or READMEs):
- **Veldt**: multi-tone blotch camo: tan-khaki ground #807658 with soft olive, brown and pale-sand blotches and thin dark branch shapes.
- **Woodland**: large organic blotches of olive #464E38, brown, black and sand, high contrast.
- **Mossgrid**: green pixel (digital) camo: small square pixels in dark green #4E5C3E, mid green, tan and brown.
- **Ashgrid**: grey pixel (digital) camo: small square pixels in light grey #848880, grey-green and pale tan.

Run list per base model (variants that need nothing but the tint-ready base vs those needing their own albedo map):

| Base | Base colour | Tint only (solid) | Own albedo map |
|---|---|---|---|
| helmet_ballistic | Olive | helmet_hc1, helmet_bulwark, helmet_arc3 | – |
| helmet_hc4_shield | Olive | helmet_visor | – |
| helmet_tidewater | Grey | helmet_ventline | – |
| helmet_beret | Maroon | helmet_beret_bk, helmet_beret_rg, helmet_beret_tn | – |
| face_balaclava_od | Olive | face_balaclava_bk, face_balaclava_tn | – |
| face_shemagh_sd | Sand | face_shemagh_od | – |
| face_gaiter | Veldt camo | – | face_gaiter_cy (base is camo) |
| carrier_lpv2 | Tan | carrier_lpv2_bk, carrier_lpv2_rg | carrier_lpv2_vd (camo) |
| carrier_drift3 | Grey | carrier_drift3_bk, carrier_drift3_cy | – |
| carrier_rook | Black | carrier_rook_cy, carrier_rook_rg | carrier_rook_vd (camo) |
| carrier_phalanx | Olive | carrier_phalanx_bk, carrier_phalanx_cy | – |
| carrier_trench5 | Woodland camo | – | carrier_trench5_vd (camo), carrier_trench5_rg (base is camo) |
| carrier_breacher | Black | carrier_breacher_cy | carrier_breacher_vd (camo) |
| carrier_hold6 | Ranger Green | carrier_hold6_bk | – |
| carrier_lowline4 | Black | carrier_lowline4_cy | – |
| rig_strap | Olive | rig_strap_bk, rig_strap_cy | – |
| rig_fieldman | Woodland camo | – | rig_fieldman_od (base is camo), rig_fieldman_bk (base is camo) |
| rig_recce | Tan | rig_recce_bk | rig_recce_vd (camo) |
| rig_split6 | Ranger Green | rig_split6_bk, rig_split6_cy | rig_split6_vd (camo) |
| rig_minnow | Black | rig_minnow_cy, rig_minnow_rg | – |
| rig_haul4 | Coyote | rig_haul4_bk | – |
| armor_flak9 | Olive | – | armor_flak9_wl (camo), armor_flak9_mg (camo), armor_flak9_ag (camo) |
| armor_gatekeeper | Grey | armor_gatekeeper_bk | armor_gatekeeper_ag (camo) |
| armor_pi4 | Ranger Green | armor_pi4_bk | armor_pi4_mg (camo) |
| armor_undercover | Black | armor_undercover_tn | – |
| armor_featherline | Tan | armor_featherline_bk | – |
| helmet_ridge6 | Ranger Green | helmet_ridge6_bk, helmet_ridge6_cy | helmet_ridge6_vd (camo) |
| helmet_pasgt | Woodland camo | – | helmet_pasgt_od (base is camo) |
| helmet_fieldcap | Woodland camo | – | helmet_fieldcap_vd (camo), helmet_fieldcap_tn (base is camo) |
| helmet_beanie | Black | helmet_beanie_od, helmet_beanie_cy | – |
| daypack | Ranger Green | daypack_bk | daypack_vd (camo) |
| pack_medic | Coyote | pack_medic_bk | pack_medic_vd (camo) |
| pack_assault | Coyote | pack_assault_bk, pack_assault_rg | pack_assault_vd (camo) |
| pack_patrol | Black | pack_patrol_cy, pack_patrol_rg | – |
| pack_ruck | Black | pack_ruck_od | pack_ruck_wl (camo) |

Albedo runs (one Codex job each, base mesh and UVs reused; previews on the R15 dummy beside the base):

| Run | Variants |
|---|---|
| 22 | face_gaiter_cy, carrier_lpv2_vd, carrier_rook_vd, carrier_trench5_vd, carrier_trench5_rg, carrier_breacher_vd |
| 23 | rig_fieldman_od, rig_fieldman_bk, rig_recce_vd, rig_split6_vd, armor_flak9_wl, armor_flak9_mg |
| 24 | armor_flak9_ag, armor_gatekeeper_ag, armor_pi4_mg, helmet_ridge6_vd, helmet_pasgt_od, helmet_fieldcap_vd |
| 25 | helmet_fieldcap_tn, daypack_vd, pack_medic_vd, pack_assault_vd, pack_ruck_wl |

---

## 8. Engineering notes (not for Codex)

- **Loader**: `src/shared/GearLook.luau` uses `ReplicatedStorage.Assets.Gear.<art id>` when it exists (`assets/Gear/<id>.rbxm`, mapped by the existing `"Assets": { "$path": "assets" }` entry of both Rojo projects), else the block stand-in. Rules live in `src/shared/GearArt.luau` (pure, tested in `tests/GearArt.spec.luau`):
  - attach part: MeshPart `Attach` attribute, else the name before the first `_`, else the whole name; other meshes are skipped.
  - scale: per axis to the real body part (like WearMesh), uniform by height on the Head (a legacy 2×1×1 head part counts as the 1.2 standard head).
  - pivots: each MeshPart's PivotOffset is its body-part centre, so `PivotTo(bodyPart.CFrame)` + WeldConstraint, cosmetic flags (no collision, query, touch or mass).
  - layering: armor (art or stand-in) reports how far it reaches out of the UpperTorso box; rig and backpack art meshes whose box centre is in front of the torso move forward (behind: backward) by `GearArt.layerShift(depth)`; straps and belts stay.
  - worn-kit slots get look ids (`EquipSlots.wornLooks`, operator presets); `GearArt.artId` maps a look to the item that has it, so art is always filed by **item id** (`face_balaclava_bk.rbxm` also shows for the preset's `balaclava`). Preset-only looks (`nvg_shroud`, `nvg_raised`, `kneepads`) are their own art id.
  - colour variants (`ItemVariants.luau`): `GearArt.artIds` tries the variant's own art id, then its base's; borrowed art is repainted (`GearArt.artTint`) on meshes with `Tint = true`, except camo (`camo = true`: base art shown untinted, section 7.2), and the stand-in is the base's with its tint colour swapped (`GearArt.tint`; a camo shows its main colour).
  - rescue attributes on the art Model: `SwapSides` (Left/Right names swapped) and `Turn180` (meshes face backwards), for a broken export, like the first outfit exports.
- First person: art goes in the same `Gear` folder, which `WeaponController` already hides in first person.
- **Prep**: offline `tools/prepare_gear.luau` (raw import .rbxm + rig.json + pbr.json + uploaded ids -> `assets/Gear/<id>.rbxm`, docs/art/IMPORTING.md), or in Studio `tools/studio_prepare_gear.luau` (paste rig.json; it validates size, axes and layout, then builds the Model with sizes, pivots and `Attach` attributes).
- SurfaceAppearance per MeshPart from `pbr.json` as for the guns. `AssetRig` only touches `Assets.Weapons` and `Assets.Mods`, so it won't recolour gear.
- Helmet add-ons (`nvg_shroud`, `nvg_raised` stand-ins) are positioned for the stand-in helmet; on art helmets they may float or clip until run 17 art lands.
