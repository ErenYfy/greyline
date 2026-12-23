# Modular gear art requests: helmet parts

For Codex (Blender scripts). This brief covers the **bolt-on parts** of the modular gear system (`src/shared/GearParts.luau`, `src/shared/GearMods.luau`, item data in `src/shared/ItemsGearMods.luau`): **15 helmet parts** and the **slot Attachments every helmet shell needs**. Main reference: `design/references/brm5/brm5-breakdown.md` section 4 (helmet = shell + slots).

**Only helmets are modular** (Eren, 2026-12-20). Separate pouches, placards and belts were cut as "too much": plate carriers, chest rigs and body armour keep their built-in pouches and grids, and a belt look belongs to the uniform. Do not build pouch, placard, holster or belt parts, and do not add pouch Attachments to carriers, rigs or armour. Not every helmet takes every part either: the slots follow each helmet's real structure (section 3). Everything else (units, axes, FBX settings, R15 fit dummy, rig.json/pbr.json, maps, previews, Studio import) is exactly as in `docs/art/gear-art-requests.md` section 1. Read that first; this file only lists what is different.

**Look.** Clean, factory-new, real-world colours: no dirt, rust, scuffs or chipped paint (Eren's "make them like how they look irl" rule). Real proportions relative to the blocky R15 body, crisp bevels, real webbing, stitching, bungee, Velcro loop fields, screws and lens tint. Colours are the item's colour name: Black, Tan, Coyote, Olive, Ranger Green, Clear, and our Veldt camo (our own multi-tone blotch pattern, no real camo name or print). No real logos, model names or unit insignia; the flag patch is a plain two-colour field with no country flag.

**Do not make the shells again.** The helmets already exist (or are briefed in `gear-art-requests.md`). For those, only **add the Attachments** listed in section 3 to the existing art.

---

## 1. How parts are built and placed in game

- One Blender script per part, `art/gear/<id>/build_<id>.py`, same outputs as a shell (FBX, rig.json, pbr.json, 4 maps, previews, README.md, CHECKS.md). Parts of one family (NVGs, lights) share `art/gear/gearkit.py`.
- A part is a **separate small Model** `ReplicatedStorage.Assets.Gear.<id>` (`assets/Gear/<id>.rbxm`), not baked into the shell.
- **Pivot = mount point.** The Model's pivot is the point that touches the shell (the shroud's mount plate, the light's rail clamp, the patch's hook back). Orientation: front −Z, up +Y, the character's left −X, the same as the shell it hangs on.
- In game (`GearLook.placeParts`) each fitted part is pivoted onto the shell's **Attachment named after its slot** (section 3) and welded to that mesh. Without art the part shows a tiny block stand-in in its colour. If a shell has no such Attachment, the default mount in section 2 is used.
- Parts are modelled for the standard R15 head (like the helmets) and scale with it.
- **NVGs are modelled flipped DOWN** (tubes in front of the eyes). The pivot is the hinge on the shroud mount: flipped up = the game turns the whole model 80° about the pivot's X axis. Make sure the up position clears the helmet.
- **Lights:** point the lens forward (−Z). The game adds the beam when the light is on.
- Triangle budget per part: ≤ 1,500 tris (NVGs ≤ 3,000). One 512² map set per part (1024² for NVGs).
- `rig.json` for a part: `"part"` is `Head`, mesh names `Head_<Role>` as usual (`Head_Tubes`, `Head_Lens`).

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
| `Visor` | Head | (0, 0.51, −0.63) | 1.7 × 1.0 × 1.0 |

## 3. Attachments each helmet needs (by structure)

Add one `Attachment` per slot, **named exactly as the slot** (case matters), parented to the `Head_Shell` mesh. Put it where the part's pivot should land, on the shell surface, oriented front −Z / up +Y. For a helmet without art yet, nothing to do: the default mounts in section 2 are used.

Not every helmet takes every part (Eren: "it depends on the structure of the helmet"). The slots follow the shell's real build; add **only** the Attachments in its row. Source: `GearParts.SHELLS`.

| Helmet (base id) | Structure | Attachments |
|---|---|---|
| helmet_ballistic | rail high-cut (ears open, side rails, shroud) | `Shroud` `NVG` `LightLeft` `LightRight` `Strobe` `Counterweight` `EarPro` `Goggles` `PatchFront` `PatchSide` `Cover` |
| helmet_tidewater | vented bump shell with side rails and shroud | `Shroud` `NVG` `LightLeft` `LightRight` `Strobe` `Counterweight` `EarPro` `Goggles` `PatchFront` `PatchSide` `Cover` |
| helmet_ridge6, helmet_ridge6_mandible | mid-cut, no rails (covers the ears) | `Shroud` `NVG` `Goggles` `PatchFront` `PatchSide` `Cover` |
| helmet_pasgt, helmet_steelpot, helmet_sphere | full-cut kevlar (PASGT-style) and steel | `Goggles` `Cover` |
| helmet_hc4_shield, helmet_halo_visor, helmet_anvil | visor / faceplate shells | `PatchSide` `Cover` |
| helmet_picket | riot helmet | `PatchSide` |
| helmet_varrow_hc, helmet_eldmark_ridgeback, helmet_varrow_sf, helmet_wrenfold_caiman, helmet_calder_railback, helmet_varrow_mt, helmet_eldmark_lb, helmet_varrow_hc_carbon (2026-12-20 batch) | rail high-cut (ears open, side rails, shroud) | `Shroud` `NVG` `LightLeft` `LightRight` `Strobe` `Counterweight` `EarPro` `Goggles` `PatchFront` `PatchSide` `Cover` |
| helmet_wrenfold_caiman_bump (2026-12-20 batch) | vented bump shell with side rails and shroud | `Shroud` `NVG` `LightLeft` `LightRight` `Strobe` `Counterweight` `EarPro` `Goggles` `PatchFront` `PatchSide` `Cover` |
| helmet_ashby_cs, helmet_kordava_k47, helmet_clearholt_warden (2026-12-20 batch) | full/mid-cut over the ears, NVG bolt or shroud, no rails | `Shroud` `NVG` `Goggles` `PatchFront` `PatchSide` `Cover` |
| helmet_eldmark_lw, helmet_kordava_k28 (2026-12-20 batch) | deep kevlar / steel full cut, no mount | `Goggles` `Cover` |
| helmet_kordava_lynx (2026-12-20 batch) | titanium full cut with temple pivots for its visor | `Goggles` `Cover` `Visor` |

Colour variants (for example `helmet_hc1`, `helmet_bulwark`, `helmet_arc3` of `helmet_ballistic`) share the base model: add the Attachments once, on the base. Caps, beanies, berets, boonies and patrol caps have no slots. Plate carriers, chest rigs, body armour and backpacks have no slots either.

If an earlier run already added more Attachments to a helmet than its row lists, leave them; the game ignores Attachments for slots the helmet doesn't have.

## 4. Helmet parts (24)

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

The 2026-12-21 art batch (built by the art queue, art/gear/<id>/ on art/gear3d). These are modelled in head space on a helmet, flip parts in the UP pose, so the game puts them on the head like a shell and turns the moving meshes about the hinge from rig.json (`GearArt.HEAD_PARTS`) instead of using a slot Attachment:

- **hp_quad18_nvg**: Tan Quad-18 NVG. Slot `NVG` (needs a shroud). Four-tube panoramic goggle on its own flip mount.
- **hp_nvg_d31**: Tan Lumivane D-31 Binocular. Slot `NVG` (needs a shroud). Two-pod binocular on its own flip mount.
- **hp_nvg_b7**: Black Lumivane B-7 NVG. Slot `NVG` (needs a shroud). Single-objective biocular goggle on its own flip mount.
- **hp_nvg_m14**: Black Lumivane M-14 Monocular. Slot `NVG` (needs a shroud). Monocular on a J-arm and flip mount.
- **hp_light_k1**: Tan Lumivane K1 Helmet Light. Slot `LightLeft`. Small round rail light on a ball joint.
- **hp_light_surge**: Tan Lumivane Surge Helmet Light. Slot `LightLeft`. Flat three-emitter rail light.
- **hp_light_duo**: Black Lumivane Duo Helmet Light. Slot `LightLeft`. Compact red/white rail light.
- **hp_cover_caiman**: Veldt Wrenfold Caiman Helmet Cover. Slot `Cover`. Fitted fabric cover modelled on helmet_wrenfold_caiman_bump.
- **hp_lynx_visor**: Black Lynx Armoured Visor. Slot `Visor` (helmet_kordava_lynx only). Armoured face shield with a glass window on two temple pivots; up on the dome or down over the face.

The 2026-12-23 batch, also in head space and flip parts UP. They sit a little differently on each helmet: `GearParts.FITS` holds the offsets from rig.json (`helmetOffsetsStuds`) and the list of helmets each one fits.

- **hp_strake_g24**: Black Strake G-24 Night Vision Mount. Slot `Mount`. Hooks into the shroud built into the helmet; its arm turns down with the device on it and the shoe slides along the arm.
- **hp_thermal_mono**: Black Lumivane T-1 Thermal Monocular. Slot `NVG` (needs the mount in `Mount`).
- **hp_mandible**: Grey Strake Jaw Guard. Slot `Mandible`. No face cover or face shield with it.
- **hp_faceshield_clear**: Clear Strake Face Shield. Slot `Visor`. See-through, flips up on its own rail clamps; no night vision mount or jaw guard with it.
- **hp_k63_visor**: art only until helmet_kordava_k63 is in the game.

## 5. (Retired) Placards and pouches

Cut by Eren on 2026-12-20: carriers, rigs and armour keep their built-in pouches. Nothing to build.

## 6. (Retired) Belts

Cut by Eren on 2026-12-20: a belt look belongs to the uniform, not a separate item. Nothing to build.

## 7. Runs

Do the parts in two runs:

1. Shrouds, NVGs: hp_shroud_bk, hp_shroud_tn, hp_nvg_quad_bk, hp_nvg_dual_bk, hp_nvg_mono_od, hp_counterweight_cy, hp_battery_bk.
2. Rest of the helmet: hp_light_search_bk, hp_light_rail_tn, hp_strobe_bk, hp_earpro_od, hp_earpro_comms_bk, hp_goggles_clear, hp_patch_flag_tn, hp_cover_multicam; plus the helmet Attachments (section 3, per structure) on the existing helmet art.

The old runs 3 and 4 (placards, pouches, belts and carrier/rig/armour Attachments) are cancelled.

## 8. Checks (add to each CHECKS.md)

- The part fits inside its slot's max size (section 2) and its pivot is the mount point.
- Fitted on the dummy wearing a helmet that has its slot (section 3), it touches the shell and doesn't clip into the head box or other slots' parts at their default mounts.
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
