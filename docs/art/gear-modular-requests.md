# Modular gear art requests: helmet parts, placards, pouches, belts

For Codex (Blender scripts). This brief covers the **bolt-on parts** of the modular gear system (`src/shared/GearParts.luau`, `src/shared/GearMods.luau`, item data in `src/shared/ItemsGearMods.luau`): **15 helmet parts, 13 placards/pouches/holster, 2 belts**, and the **slot Attachments every shell needs**. Main reference: `design/references/brm5/brm5-breakdown.md` sections 4 and 5 (helmet = shell + slots; carrier/rig/belt = shell + pouch slots). Everything else (units, axes, FBX settings, R15 fit dummy, rig.json/pbr.json, maps, previews, Studio import) is exactly as in `docs/art/gear-art-requests.md` section 1. Read that first; this file only lists what is different.

**Look.** Clean, factory-new, real-world colours: no dirt, rust, scuffs or chipped paint (Eren's "make them like how they look irl" rule). Real proportions relative to the blocky R15 body, crisp bevels, real webbing, stitching, bungee, Velcro loop fields, screws and lens tint. Colours are the item's colour name: Black, Tan, Coyote, Olive, Ranger Green, Clear, and our Veldt camo (our own multi-tone blotch pattern, no real camo name or print). No real logos, model names or unit insignia; the flag patch is a plain two-colour field with no country flag.

**Do not make the shells again.** The helmets, carriers, rigs and armour already exist (or are briefed in `gear-art-requests.md`). For those, only **add the Attachments** listed in section 3 to the existing art.

---

## 1. How parts are built and placed in game

- One Blender script per part, `art/gear/<id>/build_<id>.py`, same outputs as a shell (FBX, rig.json, pbr.json, 4 maps, previews, README.md, CHECKS.md). Parts of one family (NVGs, pouches) share `art/gear/gearkit.py`.
- A part is a **separate small Model** `ReplicatedStorage.Assets.Gear.<id>` (`assets/Gear/<id>.rbxm`), not baked into the shell.
- **Pivot = mount point.** The Model's pivot is the point that touches the shell (the shroud's mount plate, a pouch's MOLLE back, the light's rail clamp). Orientation: front −Z, up +Y, the character's left −X, the same as the shell it hangs on.
- In game (`GearLook.placeParts`) each fitted part is pivoted onto the shell's **Attachment named after its slot** (section 3) and welded to that mesh. Without art the part shows a tiny block stand-in in its colour. If a shell has no such Attachment, the default mount in section 2 is used.
- Parts are modelled for the standard R15 body (like the shells) and scale with the body part they hang on.
- **NVGs are modelled flipped DOWN** (tubes in front of the eyes). The pivot is the hinge on the shroud mount: flipped up = the game turns the whole model 80° about the pivot's X axis. Make sure the up position clears the helmet.
- **Lights:** point the lens forward (−Z). The game adds the beam when the light is on.
- Triangle budget per part: helmet parts ≤ 1,500 tris (NVGs ≤ 3,000), pouches ≤ 1,200, belts ≤ 3,500. One 512² map set per part (1024² for NVGs and belts).
- `rig.json` for a part: `"part"` is the R15 part of its slot (table in section 2), mesh names `<Part>_<Role>` as usual (`Head_Tubes`, `UpperTorso_Pouch`, `LowerTorso_Holster`).

## 2. Slots, default mounts and size limits

Positions are the slot's default mount point relative to the centre of the R15 part (studs, Roblox axes: +X character right, +Y up, −Z front). **Max size** is the box the whole part must fit in (studs, standard body). Source: `GearArt.MOUNTS`.

| Slot (Attachment name) | R15 part | Default mount (x, y, z) | Max size (x × y × z) |
|---|---|---|---|
| `Shroud` | Head | (0, 0.432, −0.672) | 0.35 × 0.25 × 0.12 |
| `NVG` | Head | (0, 0.57, −0.75) | 0.6 × 0.35 × 0.45 |
| `LightLeft` | Head | (−0.648, 0.27, −0.18) | 0.15 × 0.2 × 0.45 |
| `LightRight` | Head | (0.648, 0.27, −0.18) | 0.15 × 0.2 × 0.45 |
| `Strobe` | Head | (0, 0.672, 0.21) | 0.2 × 0.12 × 0.2 |
| `Counterweight` | Head | (0, 0.33, 0.69) | 0.45 × 0.35 × 0.2 |
| `EarPro` | Head | (0, −0.03, 0) | 1.5 × 0.6 × 0.6 |
| `Goggles` | Head | (0, 0.372, −0.648) | 1.3 × 0.3 × 0.35 |
| `PatchFront` | Head | (0, 0.36, −0.678) | 0.3 × 0.2 × 0.04 |
| `PatchSide` | Head | (−0.66, 0.36, 0.06) | 0.04 × 0.2 × 0.3 |
| `Cover` | Head | (0, 0.48, 0) | 1.5 × 0.7 × 1.5 |
| `Placard` | UpperTorso | (0, −0.24, −0.69) | 1.3 × 0.55 × 0.3 |
| `Flap` | UpperTorso | (0, −0.68, −0.68) | 1.1 × 0.5 × 0.25 |
| `LeftChest` | UpperTorso | (−0.6, 0.36, −0.66) | 0.35 × 0.5 × 0.25 |
| `RightChest` | UpperTorso | (0.6, 0.36, −0.66) | 0.35 × 0.5 × 0.25 |
| `LeftSide` | UpperTorso | (−0.8, −0.4, 0.65) | 0.3 × 0.55 × 0.35 |
| `RightSide` | UpperTorso | (0.8, −0.4, 0.65) | 0.3 × 0.55 × 0.35 |
| `Back` | UpperTorso | (0, −0.08, 0.7) | 1.1 × 1.1 × 0.45 |
| `Holster` | LowerTorso | (0.8, −0.3, −0.65) | 0.35 × 0.8 × 0.45 |
| `Dump` | LowerTorso | (−0.6, −0.12, 0.6) | 0.6 × 0.8 × 0.4 |
| `MagPouch` | LowerTorso | (−0.7, −0.04, −0.6) | 0.4 × 0.6 × 0.3 |

Rules that still apply from the main brief: nothing on `UpperTorso`/`LowerTorso` may stand out sideways past X = ±1.06 studs below shoulder height (the arms), so side pouches sit on the cummerbund's back corners and the holster at the front of the right hip. Torso parts are modelled over the bare-uniform rig position; the game moves them out with the rig over armour.

## 3. Attachments each shell needs

Add one `Attachment` per slot, **named exactly as the slot** (case matters), parented to the shell mesh that carries it (helmet parts: the `Head_Shell` mesh; pouches: the front panel / cummerbund / back panel mesh they hang on; belt slots: the belt mesh). Put it where the part's pivot should land, on the shell surface, oriented front −Z / up +Y. For a shell without art yet, nothing to do: the default mounts in section 2 are used.

Colour variants (for example `helmet_hc1`, `helmet_bulwark`, `helmet_arc3` of `helmet_ballistic`) share the base model: add the Attachments once, on the base.

| Shell (base id) | Kind | Attachments |
|---|---|---|
| helmet_ballistic | high-cut rail helmet | `Shroud` `NVG` `LightLeft` `LightRight` `Strobe` `Counterweight` `EarPro` `Goggles` `PatchFront` `PatchSide` `Cover` |
| helmet_tidewater | vented bump helmet | `Shroud` `NVG` `LightLeft` `LightRight` `Strobe` `Counterweight` `EarPro` `Goggles` `PatchFront` `PatchSide` `Cover` |
| helmet_ridge6, helmet_ridge6_mandible | mid-cut (covers the ears: no ear pro) | `Shroud` `NVG` `LightLeft` `LightRight` `Strobe` `Counterweight` `Goggles` `PatchFront` `PatchSide` `Cover` |
| helmet_hc4_shield, helmet_halo_visor, helmet_anvil | visor / faceplate shells | `Shroud` `NVG` `LightLeft` `LightRight` `Strobe` `Counterweight` `PatchSide` |
| helmet_pasgt, helmet_steelpot, helmet_sphere | full-cut (PASGT-style) and steel | `Goggles` `PatchSide` `Cover` |
| helmet_picket | riot helmet | `PatchSide` |
| carrier_patrolman, carrier_lpv2, carrier_drift3, carrier_lowline4, carrier_rook, carrier_phalanx, carrier_trench5, carrier_breacher, carrier_hold6 | plate carriers (armoured rigs) | `Placard` `Flap` `LeftChest` `RightChest` `LeftSide` `RightSide` `Back` |
| rig_strap, rig_tactical, rig_fieldman, rig_recce, rig_split6, rig_brigand, rig_haul4, rig_packmule | plain chest rigs | `Flap` `LeftChest` `RightChest` `LeftSide` `RightSide` |
| rig_minnow | micro placard rig | `Flap` `LeftChest` `RightChest` |
| rig_beltline | battle-belt rig | `LeftSide` `RightSide` `Back` |
| vest_plate, vest_heavy, armor_featherline, armor_slab, armor_pi4, armor_pi5s, armor_kiln | body armour worn under a rig (front covered) | `LeftSide` `RightSide` `Back` |
| belt_cobra | battle belt (new, section 6) | `Holster` `Dump` `MagPouch` |
| belt_duty | duty belt (new, section 6) | `Holster` `MagPouch` |

Caps, beanies, boonies, soft vests and the bandolier have no slots.

## 4. Helmet parts (15)

- **hp_shroud_bk**: Black Helmet Shroud. Slot `Shroud`. A three-hole NVG shroud plate bolted to the helmet front: anodised black aluminium, two screw heads, the dovetail socket facing forward. Flat, about 0.3 × 0.2 studs.
- **hp_shroud_tn**: Tan Helmet Shroud. Same shape as hp_shroud_bk in tan (Flat Dark Earth) anodising.
- **hp_nvg_quad_bk**: Black Quad-Tube NVG. Slot `NVG` (needs a shroud). Four-tube panoramic goggle: two forward tubes, two angled outer tubes, a centre housing with the dovetail arm up to the mount, black polymer, green-tinted lenses with a faint reflection. Modelled flipped down. The biggest part; respect the NVG max size.
- **hp_nvg_dual_bk**: Black Dual-Tube NVG. Slot `NVG`. Binocular goggle with two separate articulating tube pods on a bridge, black, green lens tint. Modelled flipped down.
- **hp_nvg_mono_od**: Olive Mono-Tube NVG. Slot `NVG`. A single tube monocular on a J-arm, olive drab polymer, one green lens, rubber eyecup. Modelled flipped down.
- **hp_light_search_bk**: Black Helmet Searchlight. Slots `LightLeft` / `LightRight`. A long cylindrical light on a short all-direction rail mount, black, clear lens with a reflector. Lens forward.
- **hp_light_rail_tn**: Tan Helmet Rail Light. Slots `LightLeft` / `LightRight`. A compact weapon-style light with a low rail clamp, tan body, black bezel. Lens forward.
- **hp_strobe_bk**: Black IR Strobe. Slot `Strobe`. A small square marker with a dome lens on a Velcro pad, black housing, dark clear dome.
- **hp_counterweight_cy**: Coyote Counterweight Pouch. Slot `Counterweight`. A small rectangular Cordura pouch with a hook-and-loop flap holding lead weights, coyote brown, stitched edges.
- **hp_battery_bk**: Black NVG Battery Pack. Slot `Counterweight`. A hard black battery box on the back of the helmet with a short coiled cable that runs forward over the shell (keep the cable inside the part's max size).
- **hp_earpro_od**: Olive Helmet Ear Pro. Slot `EarPro`. Electronic hearing protection on helmet rail adapters: two olive ear cups on short arms that clamp to both side rails, no headband over the top. Cups stand out up to 0.25 studs at the ears.
- **hp_earpro_comms_bk**: Black Helmet Comms Ear Pro. Slot `EarPro`. Same layout as hp_earpro_od in black, with a boom microphone on the left cup and a down-lead cable.
- **hp_goggles_clear**: Clear Helmet Goggles. Slot `Goggles`. Ballistic goggles worn up on the helmet brim: black frame, clear lens, wide elastic strap around the shell.
- **hp_patch_flag_tn**: Tan Flag Patch. Slots `PatchFront` / `PatchSide`. A small rectangular hook-backed patch, tan with a darker border, no real flag or insignia.
- **hp_cover_multicam**: Veldt Helmet Cover (the id predates the rename). Slot `Cover`. A fitted fabric cover over the dome with cut-outs for the shroud and rails and a loop field on top; our own Veldt blotch print (tan base, brown and green blotches).

## 5. Placards, pouches and the holster (13)

Pouches are modelled empty-looking but full-shaped (as if a magazine or kit were inside), MOLLE back flat against the panel at the pivot.

- **pc_placard_triple_cy**: Coyote Triple Mag Placard. Slot `Placard`. A front placard with three open-top rifle mag pouches, each with a bungee pull tab, coyote Cordura.
- **pc_placard_closed_bk**: Black Closed Placard. Slot `Placard`. A placard with one long zip/flap pocket across the front, black.
- **pc_placard_pistol_rg**: Ranger Green Pistol Mag Placard. Slot `Placard`. A placard with three rifle mag pouches and two smaller pistol mag pouches on top, ranger green.
- **pc_admin_tn**: Tan Admin Flap. Slot `Flap`. A thin zip admin pouch on the front flap with a loop field for patches, tan.
- **pc_dump_cy**: Coyote Dump Pouch. Slots `Flap`, `Dump`, `Back`. A roll-up dump pouch with a drawstring top, coyote, rolled and strapped.
- **pc_radio_bk**: Black Radio Pouch. Slots `LeftChest` / `RightChest`. A tall narrow radio pouch with an adjustable bungee top and a short stubby antenna, black.
- **pc_tq_bk**: Black Tourniquet Pouch. Slots `LeftChest` / `RightChest`. An open-top tourniquet holder with a red pull tab, black (the red tab is the only bright colour).
- **pc_med_cy**: Coyote Med Pouch. Slots `LeftSide`, `RightSide`, `Back`, `Dump`. A rip-away medical pouch with a pull handle and a small cross-shaped area of loop (no red cross symbol), coyote.
- **pc_frag_od**: Olive Grenade Pouch. Slots `LeftSide`, `RightSide`, `MagPouch`. A small round-bottom grenade pouch with a snap flap, olive.
- **pc_mag_double_cy**: Coyote Double Mag Pouch. Slots `LeftSide`, `RightSide`, `MagPouch`. Two open-top rifle mag pouches side by side with bungee pulls, coyote.
- **pc_bottle_rg**: Ranger Green Bottle Pouch. Slots `LeftSide`, `RightSide`, `Back`. A tall cylindrical water bottle pouch with a cinch top, ranger green.
- **pc_hydration_tn**: Tan Hydration Carrier. Slot `Back`. A flat hydration bladder carrier on the back panel with a drink tube over the right shoulder (tube stays inside the max size), tan.
- **pc_holster_bk**: Black Belt Holster. Slot `Holster`. A polymer pistol holster on a short drop paddle with a hood retention, black, sitting at the front of the right hip.

## 6. Belts (2), new shells in the belt slot, on `LowerTorso`

Belts are shells: build them like the rigs in `gear-art-requests.md` (mesh names `LowerTorso_Belt`, `LowerTorso_Buckle`), max 0.12 studs off the LowerTorso box all round, and add the Attachments from section 3.

- **belt_cobra**: Coyote Cobra Battle Belt. A padded two-layer battle belt with MOLLE rows, a black metal cobra-style quick-release buckle at the front, coyote. Attachments `Holster`, `Dump`, `MagPouch`.
- **belt_duty**: Black Duty Belt. A plain stiff nylon duty belt with a black polymer buckle and two keepers. Attachments `Holster`, `MagPouch`.

## 7. Runs

Do the parts in four runs of 7-8 items:

1. Shrouds, NVGs: hp_shroud_bk, hp_shroud_tn, hp_nvg_quad_bk, hp_nvg_dual_bk, hp_nvg_mono_od, hp_counterweight_cy, hp_battery_bk.
2. Rest of the helmet: hp_light_search_bk, hp_light_rail_tn, hp_strobe_bk, hp_earpro_od, hp_earpro_comms_bk, hp_goggles_clear, hp_patch_flag_tn, hp_cover_multicam; plus the helmet Attachments (section 3) on the existing helmet art.
3. Placards and chest pouches: pc_placard_triple_cy, pc_placard_closed_bk, pc_placard_pistol_rg, pc_admin_tn, pc_dump_cy, pc_radio_bk, pc_tq_bk; plus the carrier/rig/armour Attachments.
4. Side, back and belt: pc_med_cy, pc_frag_od, pc_mag_double_cy, pc_bottle_rg, pc_hydration_tn, pc_holster_bk, belt_cobra, belt_duty.

## 8. Checks (add to each CHECKS.md)

- The part fits inside its slot's max size (section 2) and its pivot is the mount point.
- Fitted on the dummy wearing the matching shell, it touches the shell and doesn't clip into the head or torso box, the arms (X = ±1.06) or other slots' parts at their default mounts.
- NVGs: flipped down covers both eyes; turned 80° up about the pivot X axis it clears the helmet top.
- Clean factory finish, real colour of the item name, no logos or real insignia.
- Triangles within budget; four maps present; previews include the part alone and fitted on its shell.

## 9. Headsets (standalone, `headset` slot): every one its own shape

The main look reference is Black Hawk Rescue Mission 5 (Roblox). There, over-ear comms headsets and ear pro are a big part of the operator look, both worn alone (with a cap or bare head) and under helmets. Build **our own** models from the real-world product types below: clean, factory-new, real colours, no logos. Each one is its own silhouette (no recolours as separate types). They are worn on the `Head`. Mesh names are `Head_Cups`, `Head_Band` and `Head_Mic`. The budget is ≤ 2,500 tris (tap1 ≤ 800).

**Size (from Eren's new BRM5 headset shots, design/references/brm5/headsets/headset-1..8.png).** Model them at this size; the game adds no extra scale (`GearArt.HEAD_FIT.headset.scale` is 1). Numbers are on our standard 1.2 stud head (head sides at X = ±0.6, top at Y = +0.6, chin at Y = −0.6, face at Z = −0.6):
- **Ear cups** are about as tall as eye-to-chin: **0.6–0.7 studs tall**, about 0.5–0.6 studs front to back, centred on the ear (Y ≈ −0.1, Z ≈ +0.05). The low-profile hush3 may sit at the bottom of that range.
- **They stick out 0.25–0.3 studs past the head side**, so the cup's outer face is at X ≈ ±0.85–0.9, with thick ear pads where the cup meets the head.
- **Headband** arcs over the top of the head, 0.02–0.05 studs off it (under a helmet's 0.08 clearance), from cup to cup.
- **Boom mic** (on most of them): from the left cup (−X), the arm reaches forward to the mouth corner (about X −0.3, Y −0.35, Z −0.62), and ends in a foam or slim mic tip.
- **Back band style** (sentinel): instead of the top band, a band runs round the back of the head at Y ≈ −0.2…−0.35, about 0.03 studs off it.
- **Max size: 1.85 × 1.3 × 1.45 studs** (width across the cups × height × depth with the mic). tap1 stays small: a single earpiece with its tube and clip.
- They must still sit with helmets: the band goes under the shell, and the cups sit outside the helmet's ear cut-out (high-cut) or the game hides them under ear-covering helmets.

- **headset_tap1**: a single radio earpiece on the right ear: a clear acoustic tube down to a small black push-to-talk clip. The smallest one.
- **headset_shell**: passive ear defenders: big round olive cups and a thick padded headband over the top.
- **headset_hush3**: slim electronic ear protection: low-profile black cups with two small knobs and a thin wire band.
- **headset_relay**: an active comms headset: chunky black square-ish cups, a boom mic on the left, a down-lead cable and a padded band.
- **headset_sentinel**: a premium comms headset: coyote/tan cups, a neck-band style band behind the head (no top band, so it fits under helmets), a boom mic and a volume dial.
- **headset_ridgeline**: an amplified hunting-style muff: ranger green rounded cups with a ribbed outer shell and a short stubby antenna.

Run 0 (do it first, Eren asked for headphones): all 6 headsets, then fit-check each one under helmet_ballistic and with no helmet.

Run H2 (new BRM5 shots): **redo all 6 bigger to these numbers** (cup height 0.6–0.7, cups 0.25–0.3 studs past the head side, band over the top, boom to the mouth corner, sentinel's back band). Overwrite the run 0 art and ids, then fit-check each one bare-head, under helmet_ballistic and with a balaclava, and put a measured cup height and cup stick-out per item in CHECKS.md.

## 10. Guns: style for every gun run from now on

Same reference. Guns there are **accurate real-world replicas**, and that is the bar.
- **Proportions:** true proportions.
- **Detail you can read at gunsmith zoom:** rail teeth, slots, screws, pins, takedown pins, charging handle, selector, bolt release, sling points, roll marks (our own fictional brand text), crisp bevels.
- **Finish:** a clean factory finish (Eren's rule):
  - Most guns are matte black (phosphate steel, anodised aluminium, black polymer with a slight texture difference between materials).
  - Some come in FDE/tan furniture or full FDE.
  - Eastern guns use black polymer or plum-tinted polymer, and a few use wood.
- **Parts are separate meshes on real slots,** so the gunsmith click points land on them: muzzle device, handguard, rail sections, optic, grip, stock, magazine, charging handle.
- **Batch-2 runs (docs/art/batch2-art-requests.md, runs 5+)** continue in this style. When reviewing the 10 already-imported guns against this bar, note in CHECKS.md anything that is off (proportions, missing small parts, finish too glossy or flat), but do not rebuild them unless asked.

## 11. Eyewear (`eyewear` slot): 7 items, each its own shape

Reference: Eren's Black Hawk shots of eyewear. The look is: thin real-product eyewear sitting flat on the front face of the blocky head at eye level. The lenses are centred on the face's eyes. The frame is a little wider than the face, and the arms run straight back along the head sides to about the middle. Mesh names are `Head_Frame` and `Head_Lens`. Lens transparency comes from the Lens material (AlphaMode Transparency, as for visors). Size limit: 1.4 × 0.45 × 1.3 studs. Budget: ≤ 1,200 tris, goggles ≤ 2,000. They must still fit under the helmets' brim and over a face cover.

- **eyes_rimline**: rectangular framed glasses with a full dark-brown acetate frame and clear lenses. Square, everyday shooting-glasses shape.
- **eyes_clearline**: one-piece clear wraparound shooting shield with a thin black top bar and black arms.
- **eyes_shade2**: half-frame ballistic glasses with the frame only on top, black, and dark smoke lenses with a slight wrap.
- **eyes_amberline**: half-frame ballistic glasses with a slimmer top bar, grey, amber/orange lenses, and straighter, sportier lenses.
- **eyes_pilot**: aviator sunglasses with thin gold wire frames, teardrop dark-green-grey lenses and a double bridge.
- **eyes_gale**: ballistic goggles with a clear single lens and a black frame, a wide olive-green elastic strap around the head, and vents on top.
- **eyes_dustguard**: ballistic goggles with a dark smoke lens and a tan frame, plus a tan strap and a foam edge.

Run E (after the current queue item): all 7, fit-checked bare-head, under helmet_ballistic, and with a balaclava face cover.

## 12. Face covers (`faceCover` slot): every type its own shape

Reference: Eren's Black Hawk shots of face covers (design/references/brm5/facewear/face-1..3.png): an open-face olive balaclava, a black balaclava with only an eye slot, and a black three-hole ski mask, each wrapping the whole blocky head snugly. Build **our own** models: clean, factory-new, real colours, no logos. Every type is its own mesh; another colour of the same type is a colour variant (same mesh, its own textures or a tint), not a new model. Mesh names are `Head_Mask` or `Head_Wrap`, plus `UpperTorso_Neck` for the part on the collar. Budget: cloth ≤ 2,500 tris, shemagh ≤ 4,000, masks ≤ 4,000.

**Size.** Snug: the cloth sits **0.02–0.04 studs off the head box** on every side (shemagh folds may reach 0.12), with soft rounded edges where the blocky head's corners are. **The classic face's eyes stay visible through the openings**: eye line at Y ≈ +0.05…+0.3 studs on the front face (Z = −0.6), eyes centred at X ≈ ±0.23. Max size: 1.3 × 1.3 × 1.3 studs on the head, plus the `UpperTorso_Neck` piece inside X ±0.4 on top of the torso.

**Look.** Real fabric: knit balaclavas and ski masks with a fine rib in the normal map and ribbed edges round the openings, stretch fabric for the gaiter, woven cotton for the shemagh. Clean, not dirty or torn; slight soft folds where the cloth bunches (under the chin, at the back of the neck).

- **face_balaclava_od** (Olive Open-Face Balaclava; variants **face_balaclava_bk** black, **face_balaclava_tn** tan): crown, sides, back and under the chin covered; one big open face from the brows to just under the mouth (X ±0.42, Y +0.27…−0.45), rolled edge round it. One mesh, three colours.
- **face_balaclava_slot** (Black Eye-Slot Balaclava): whole head and face covered except a narrow slot across both eyes (X ±0.43, Y +0.03…+0.24), stitched edge.
- **face_skimask** (Black Three-Hole Ski Mask): whole head covered, two separate oval eye holes (about 0.25 × 0.24 studs each, centres X ±0.23, Y +0.13) and a mouth hole (about 0.36 × 0.19, centre Y −0.28), ribbed edges round each.
- **face_gaiter** (Veldt Neck Gaiter; variant **face_gaiter_cy** plain coyote): stretch tube round the neck pulled up over the nose and mouth to Y ≈ −0.03, gathered folds under the chin, lower edge bunched on the collar. Veldt is our own camo: tan base with olive and coyote blotches.
- **face_shemagh_sd** (Sand Shemagh; variant **face_shemagh_od** olive): keep the brief in gear-art-requests.md 6.2; one mesh, two colours.
- **face_halfmask**, **face_visage**, **face_fm3**: keep their gear-art-requests.md 6.2 briefs; check them against the fit rules below.

**Fit checks (add to CHECKS.md, measured).** Each cover on the dummy: bare head; under helmet_ballistic, helmet_ridge6 and helmet_beanie (no cloth pokes through the shell or brim); with headset_relay and headset_sentinel on (cups and bands sit over the cloth, not inside it); with eyes_rimline and eyes_gale on (frames and goggle straps sit over the cloth, lenses still in front of the eye openings). Report the largest gap off the head box and confirm both eyes of the classic face show through.

Run F (after the headset redo): face_balaclava_od (and its black and tan textures), face_balaclava_slot, face_skimask, face_gaiter (and the coyote texture). Then re-check face_shemagh_sd, face_halfmask, face_visage and face_fm3 against the fit checks.

## 13. Backpacks (`backpack` slot): five types, each its own shape

Reference: Eren's BRM5 pack shots (`design/references/brm5/backpacks/pack-1..5.png`): a slim daypack, a medical bag with MOLLE, a three-day assault pack, a patrol pack and a big rucksack with side pouches. Build **our own** models (no real product names, logos or real camo prints). Every type is its own mesh; other colours are colour variants on that mesh (`ItemVariants.luau`, textures per gear-art-requests.md section 7.2). Packs have no modular slots. Meshes: `UpperTorso_Back` (bag), `UpperTorso_Harness` (shoulder straps, sternum strap); full item briefs in gear-art-requests.md section 5.

**Fit (all five).** Packs sit **high and tight**: the top edge at Y ≈ +0.55…+0.7 studs (just under the shoulder line), the inner face 0.04–0.06 studs off the torso's back (Z = +0.54), about **torso width** (X ±0.65…±0.75; nothing past X ±0.95 so the arms don't clip), not hanging below the LowerTorso. Shoulder straps run over the top of the shoulders and down the chest front to the bottom of the UpperTorso, 0.02–0.04 studs off it. Over a plate carrier the game moves the bag back with the layer rule (gear-art-requests.md section 8), so model it on the bare uniform.

| Type | Item (base id) | Stand-in today | Size (W × H × D studs) | Shape |
|---|---|---|---|---|
| 1. Slim daypack | `daypack` (Ranger Green Canvas Daypack; Black, Veldt) | slim slab, one low pocket, side straps | 1.3 × 1.25 × 0.32 | flat zip-round bag, small zipped front pocket low, thin side compression straps |
| 2. Medical bag | `pack_medic` (Coyote Medic Assault Bag; Black, Veldt) | squarer slab with webbing rows | 1.3 × 1.1 × 0.4 | square clamshell, MOLLE rows on face and sides, blank ID patch panel, two grab handles |
| 3. Three-day assault pack | `pack_assault` (Coyote Three-Day Assault Pack; Black, Ranger Green, Veldt) | deep box with webbing rows | 1.4 × 1.35 × 0.5 | boxy, full MOLLE face and sides, admin pocket on top, compression straps, hydration port |
| 4. Patrol pack | `pack_patrol` (Black Patrol Pack; Coyote, Ranger Green) | tall body, two stacked pockets | 1.35 × 1.4 × 0.45 | tall rounded body, curved main zip, two stacked front pockets, compression straps |
| 5. Rucksack | `pack_ruck` (Black Field Rucksack; Olive, Woodland) | tallest body with a lid and two side pouches | 1.45 × 1.5 × 0.55 | main bag with drawstring collar, buckled top lid, **two large side pouches**, front pocket, heavy padded straps |

Inventory (bigger shape, bigger grid): daypack 4×5, medic 5×4, patrol 5×5, assault 5×6, rucksack 6×7. The old "Canvas daypack" brief (medium canvas pack with a top flap) is replaced by type 1: rebuild `daypack` as the slim daypack.

Budget: 4k–9k tris per pack (daypack lowest, rucksack highest), one 1024² map set. Run 21 in gear-art-requests.md section 7 builds the five shells; colourway albedo maps follow in runs 22–25.
