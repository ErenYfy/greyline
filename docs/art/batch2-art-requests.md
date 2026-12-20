# Batch 2 art requests: guns, magazines, weapon parts

For Codex (Blender scripts). Each entry is one model spec. Data source: `src/shared/ItemsArsenal.luau`, `Weapons.luau`, `WeaponParts.luau` (batch 2 sections). Style benchmark: the approved **AR-556 Sentry** (~9.7k tris, Codex Blender script, FBX + rig.json). Look reference: clean, realistic proportions, crisp bevels, muted colours (see `design/references/eastern-war/eastern-war-breakdown.md`).

**Naming rule:** every brand, model and shape here is fictional. Do not model real logos, trademarks or real model names. Describe and build from the generic shapes below.

---

## 1. Pipeline and rules

### 1.1 Pipeline
1. One Blender **Python script per item** (keep it in `art/<kind>/<id>/build_<id>.py`), run headless, builds the model from primitives with bevels.
2. Export `art/<kind>/<id>/<id>.fbx` plus `art/<kind>/<id>/rig.json`, plus a 3/4 preview PNG for review.
   - `<kind>` = `weapons` (guns), `mods` (weapon parts), `mags` (magazines).
3. Studio import (FBX → Model of MeshParts named after the Blender objects) → save as `assets/Weapons/<id>.rbxm` or `assets/Mods/<id>.rbxm` (`assets/Mags/<id>.rbxm` for magazines, see 1.7).
4. Engineering converts the rig.json into `WeaponArt.luau` (`tools/rig_to_weaponart.luau`, see `docs/art/IMPORTING.md`). `AssetRig` scales, colours and rigs the model at server start.

### 1.2 Units and axes
- Blender **metres, real-world size**. **+X toward the muzzle**, **+Z up**, **+Y to the gun's left**. Bore centre line on **Y = 0**.
- **Weapons:** origin anywhere (Sentry used the trigger area). The gun must be **longest along X** (AssetRig scales the longest side to the rig's X length).
- **Parts and magazines:** **origin = the `Mount` point** (the point that snaps onto the parent's `Mount_<slot>`), part pointing +X like the gun it sits on.
- Apply all transforms, triangulate, one UV set, no unapplied modifiers, no cameras/lights in the export.

### 1.3 rig.json
```json
{ "bboxMin": [x,y,z], "bboxMax": [x,y,z],
  "points": { "Muzzle": [x,y,z], "PistolGrip": [...], ... },
  "groups": { "<mesh object name>": "<slot path>" } }
```
- `bboxMin/bboxMax` = **exact** bounding box of everything exported (points are mapped through it; a wrong box shifts every point).
- `groups` (new key) lists factory-part meshes and the slot path that hides them (see 1.4). Engineering turns it into the `Group` attribute on import.

**Weapon points**
| Point | Where |
|---|---|
| `Muzzle` | centre of the bore at the factory muzzle tip (end of the factory muzzle device if there is one) |
| `PistolGrip` | right-hand grip centre (middle of the pistol grip / wrist, halfway down) |
| `Handguard` | support-hand point (becomes LeftGrip): middle of the handguard underside; pistols: front of the trigger guard |
| `Trigger` | trigger face (Handle sits here) |
| `RearAperture`, `FrontPost` | top of rear notch/aperture and tip of front post, on Y=0. **Only when the gun has irons** (or a bead/rib). The sight line runs between them |
| `Mount_<slot>` | one per **root slot** (except `irons`): the seat where that part's `Mount` lands, on the surface it clamps to |
| `MagWell` | optional, centre of the magazine well opening (future mag swap) |

**Part points**
| Point | Who |
|---|---|
| `Mount` | every part, = origin |
| `Mount_<child slot>` | every child slot the part adds (e.g. `Mount_rail_top`, `Mount_muzzle`, `Mount_buttpad`) |
| `EyeRear`, `EyeFront` | optics: centre of eyepiece and objective on the sight axis (AssetRig turns these into `AimPoint`). For 1x dots/holos put both near the window centre, EyeFront 2 mm ahead |
| `Muzzle` | barrels and muzzle devices: bore centre at the exit |
| `LeftGrip` | handguards and foregrips: support-hand centre |
| `Light` / `Laser` | tactical devices: emitter centre, pointing +X |

### 1.4 Mesh object names
AssetRig colours by **mesh name**, GunModel moves/hides by name.

| Name | Use |
|---|---|
| `Receiver` | **required** on every weapon (main frame/receiver) |
| `Muzzle` | **required** on every weapon: the last piece at the bore exit (crown ring, front of the brake...) |
| `SightFront`, `SightRear` | iron sights (auto-grouped `irons`: hidden when irons are removed or a folding sight sits under an optic). Only ever on the weapon, never baked into a barrel |
| `Slide` / `Bolt` / `Pump` | moving parts, cycled by the viewmodel (pistol slide; reciprocating carrier or handle) |
| `Magazine` | the factory magazine, inserted |
| `ChargingHandle`, `Trigger`, `Hammer`, `Cylinder`, `BoltHandle` | optional static detail pieces |
| `<Role>_<Mat>` | everything else, e.g. `Handguard_Wood`, `Stock_Poly`, `Grip_Rubber`, `DustCover`, `GasTube`, `Barrel`, `Bipod` |
| `Lens` | optic glass (made clear blue glass in game). **Every optic needs ≥1 `Lens`** |

Material suffixes: none = dark steel, `_Poly` = black polymer, `_Wood` = wood, `_Rubber`, `_Tan`, `_Olive`. Keep a weapon at **≤ 20 mesh objects**; merge non-moving pieces of the same material and group.

**Factory parts are baked into the weapon** as separate mesh objects, listed in `groups` with their slot path (`"stock"`, `"handguard"`, `"barrel"`, `"dustcover"`, `"gastube"`, `"pistolgrip"`, `"bipod"`, `"muzzleDevice"` for the muzzle slot). They vanish when the player swaps that slot. Where a factory part is also used on other guns ("Mods asset: also" below), export a copy of the same mesh as its own part model from the same Blender file.

### 1.5 Triangle budgets
| Type | Tris |
|---|---|
| Rifles / SMGs / MGs / shotguns (incl. baked factory parts + factory mag) | 8k-12k |
| Handguns | 5k-8k |
| Big parts (stocks, handguards, barrels, scopes, bipods, chassis) | 1k-3k |
| Small parts (grips, muzzle devices, mounts, dots, rail segments, pads) | 300-1k |
| Magazines | 500-1.5k (drums/belt boxes up to 1.5k) |

### 1.6 Materials and texture
Same as the AR-556: **flat PBR colours, no textures needed**, roughness/metallic per material (steel 0.45/1.0, parkerized 0.6/0.9, polymer 0.7/0, wood 0.6/0, rubber 0.9/0). Shape detail comes from geometry: bevels on every hard edge, real cuts for slots/vents/serrations where they read at arm's length. **No logos, no text, no markings** except an optional small engraved rectangle for the fictional brand stamp (brand word only, e.g. "VARNHOLD"; keep as a recessed plate, text may come later as a decal). In game AssetRig overrides colour/material by mesh name (1.4), so name correctly.

### 1.7 Magazines
Magazine items are new as separate models. Each weapon bakes its **factory magazine** as `Magazine`. Spare magazines get their own model `art/mags/<id>/` with `Mount` = centre of the feed lips (top), body hanging -Z, front of the mag toward +X. Code support for separate mag assets comes later; build them, lower priority.

### 1.8 Order of work
Work top-down through **section 5**: runs of ~5 items. Most common guns first (VK-74, DM-9, VK-47, P9C, PP-9), each with its factory parts baked, then shared parts, then everything else.

---

## 2. Weapons (20)

Common to every weapon: required meshes `Receiver`, `Muzzle`; points `Muzzle`, `PistolGrip`, `Handguard`, `Trigger`, plus `RearAperture`/`FrontPost` when irons are listed, plus `Mount_<slot>` for each slot in "Mount points". "Groups" = factory parts as separate mesh objects → rig.json `groups`. Irons always use `SightFront`/`SightRear`.

### 2.1 Handguns

**p9c_ember: Tesk P9C Ember** (compact 9mm pistol), ~0.18 m, 5-7k tris
- Shape: compact striker-fired pistol, polymer frame, short squared steel slide with front and rear angled serrations, flat-top slide with a low optic cut covered by a plate, short accessory rail under the dust cover, undercut squared trigger guard, textured grip with finger swell, short magazine with pinky extension.
- Groups: `barrel` (barrel hood visible at the ejection port + barrel crown; the crown is the `Muzzle` mesh).
- Irons (factory `irons_p9`): white-dot rear notch at slide rear, front post.
- Mount points: `Mount_barrel` (chamber, inside slide), `Mount_optic` (slide top, ahead of rear sight), `Mount_tactical` (frame rail centre, underside).
- Moving: `Slide`. Factory mag baked: `mag_p9_12`.

**k45p_thorn: Vostrel Arms VA-45 Thorn** (.45 service pistol), ~0.215 m, 5-7k
- Shape: full-size single-stack all-steel service pistol, slim flat-sided slide with rear vertical serrations, exposed rounded hammer, beavertail grip safety, straight front strap, thin dark grip panels with checkering, long flat trigger, slide stop lever on left.
- Groups: `barrel`. Irons `irons_k45p` (squared steel notch and blade). Mount points: `Mount_barrel`, `Mount_optic` (slide top), `Mount_tactical` (short rail cut under frame dust cover).
- Moving: `Slide` (`Hammer` static). Factory mag: `mag_k45p_8` (flush base pad).

**r357_lantern: Redwick R357 Lantern** (.357 revolver), ~0.24 m (4" barrel), 6-8k
- Shape: medium-frame double-action revolver, swing-out six-shot fluted cylinder (`Cylinder`, static), 4" barrel with full-length underlug ejector shroud and ramped front blade, topstrap with adjustable rear notch, exposed hammer spur, rounded trigger guard, **wood grips** (factory `pg_r357_wood`).
- Groups: `barrel` (barrel + underlug + front blade; name the blade `Barrel_Blade`, **not** SightFront, so it swaps with the barrel), `pistolgrip` (`Grip_Wood`).
- Irons: rear notch on topstrap = `SightRear`; `FrontPost` point on the blade tip.
- Mount points: `Mount_barrel` (frame front face, bore line), `Mount_pistolgrip` (grip frame centre).
- Moving: none. No magazine model (built-in cylinder).

**kp18_kestrel: Kessmark KP-18 Kestrel** (9mm machine pistol), ~0.22 m, 6-8k
- Shape: full-size polymer pistol stretched for full auto: longer slide with large lightening cut on top, barrel stub with exposed thread protruding past the slide, frame-mounted selector switch at rear, enlarged trigger guard, accessory rail with a small hand stop, stock lug at the bottom rear of the grip.
- No factory parts besides irons (`irons_kp18`, plain notch + post). Mount points: `Mount_optic`, `Mount_muzzle` (thread tip), `Mount_stock` (grip-bottom lug), `Mount_tactical`.
- Moving: `Slide`. Factory mag: `mag_kp18_20`.

**hn57_wisp: Brevaux BX-57 Wisp** (5.7 pistol), ~0.205 m, 5-7k
- Shape: light angular polymer pistol for a small bottleneck round: long slim grip (long magazine), polymer-covered slide with a flat top and sharp chamfers, ambidextrous mag release, large rounded-square trigger guard, rail with three slots.
- Groups: `barrel`. Irons `irons_hn57` (adjustable rear notch, tall post). Mount points: `Mount_barrel`, `Mount_optic`, `Mount_tactical`.
- Moving: `Slide`. Factory mag: `mag_hn57_20`.

### 2.2 Submachine guns and PDW

**t9_hornet: Draxen Werk DM-9 Hornet** (roller-locked 9mm SMG), ~0.68 m, 8-11k
- Shape: roller-locked SMG, stamped tubular-and-box receiver with a cocking tube running over the barrel, non-reciprocating cocking handle forward-left in a slot, **drum rear sight** (rotary disc with apertures) and a **hooded ring front post**, push-pin lower grip housing with integral trigger guard, slim curved 9mm magazine, short barrel with three lugs at the tip, three welded claw notches on top of the receiver (no rail).
- Groups: `handguard` (slim polymer forend, `Handguard_Poly`), `stock` (fixed polymer stock, `Stock_Poly`).
- Irons `irons_hornet_drum`: `SightRear` drum, `SightFront` hooded post.
- Mount points: `Mount_mount` (claw notches top centre, receiver), `Mount_muzzle` (barrel lug tip), `Mount_handguard` (front of receiver below cocking tube), `Mount_stock` (rear of receiver).
- Moving: none visible (`ChargingHandle` static). Factory mag: `mag_t9_30`.

**pp9_sable: Varnhold PP-9 Sable** (eastern 9mm SMG), ~0.55 m stock open, 8-10k
- Shape: compact stamped-sheet SMG, boxy receiver, side dovetail rail on the **left** of the receiver, short barrel with thread and a cap, simple leaf rear sight and front post on a short block, polymer pistol grip, top-folding stamped-steel stock (factory, modelled **open**), straight 9mm magazine, small rail under the muzzle block.
- Groups: `stock` (`Stock`, butt plate included).
- Irons `irons_vk_tangent` (tangent rear leaf + hooded front post, the Varnhold family sight).
- Mount points: `Mount_mount` (left dovetail centre, +Y side), `Mount_muzzle`, `Mount_stock` (receiver rear hinge), `Mount_tactical` (under muzzle block).
- Moving: `Bolt` (charging knob on the right). Factory mag: `mag_pp9_30`.

**pdw57_gale: Brevaux BX-P57 Gale** (5.7 bullpup PDW), ~0.50 m, 8-11k
- Shape: compact bullpup with a smooth organic polymer shell, integrated thumbhole grip and front hand stop, **translucent horizontal magazine lying along the top** of the receiver (smoke grey, `Magazine`), short barrel with thread, flat top for an optic, short side rails at the front left and right.
- **No factory parts baked**: its ring sight `optic_gale_ring` is a separate part model (see 4.1). No irons, no RearAperture/FrontPost.
- Mount points: `Mount_optic` (top centre above the magazine), `Mount_muzzle`, `Mount_rail_left`, `Mount_rail_right`.
- Moving: none. Factory mag: `mag_pdw57_50`.

### 2.3 Assault and battle rifles

**vk74_stray: Varnhold VK-74 Stray** (5.45 assault rifle), ~0.94 m, 9-12k: **top priority**
- Shape: long-stroke gas rifle with a **long stamped receiver** and **removable ribbed dust cover**, tangent rear sight on the rear trunnion, triangular front sight base near the muzzle, gas tube above the barrel, side dovetail rail on the left of the receiver, safety lever on the right, slightly curved polymer magazine.
- Groups: `dustcover` (`DustCover`), `gastube` (gas tube + upper guard `GasTube_Poly`), `handguard` (lower polymer handguard `Handguard_Poly`), `pistolgrip` (`Grip_Poly`), `stock` (fixed polymer stock `Stock_Poly`), `muzzleDevice` (two-chamber cylindrical brake; its front ring is the `Muzzle` mesh).
- Irons `irons_vk_tangent`: tangent leaf `SightRear`, hooded post `SightFront`.
- Mount points: `Mount_dustcover`, `Mount_mount` (left dovetail), `Mount_muzzle` (thread tip at the front sight base), `Mount_gastube`, `Mount_handguard`, `Mount_pistolgrip`, `Mount_stock`.
- Moving: `Bolt` (carrier with right-side charging handle). Factory mag: `mag_vk74_30`.
- Mods asset also: `hg_vk_poly`, `stock_vk_poly` (export copies).

**vk47_bastion: Varnhold VK-47 Bastion** (7.62x39 assault rifle), ~0.88 m, 9-12k
- Same receiver as VK-74 (reuse the script), with **wood furniture**: `Handguard_Wood` (lower, with finger grooves), `Stock_Wood` (fixed wood stock with steel butt plate), short **slant brake** (angled cut muzzle device, `muzzleDevice`), deeply curved ribbed steel magazine.
- Groups: `dustcover`, `gastube` (same black upper guard as VK-74), `handguard`, `pistolgrip`, `stock`, `muzzleDevice`. Irons `irons_vk_tangent`.
- Mount points: same list as VK-74.
- Moving: `Bolt`. Factory mag: `mag_vk47_30`. Mods asset also: `hg_vk_wood`, `stock_vk_wood`.

**dg556_falke: Aldritz AZ-556 Falke** (5.56 bullpup), ~0.80 m with 16" barrel, 9-12k
- Shape: angular polymer bullpup shell, magazine well behind the pistol grip, long full-length top rail on the receiver, folding charging handle on the left, short lower handguard with a bottom rail and a right rail, cheek riser over the action, barrel protruding from the shell front with a gas block.
- Groups: `barrel` (exposed barrel + gas block; crown = `Muzzle` mesh).
- Irons `irons_falke_flip` (flip-up rear and front on the top rail, modelled **up**; they hide automatically under an optic).
- Mount points: `Mount_optic` (top rail centre), `Mount_barrel` (shell front face on bore), `Mount_rail_bottom`, `Mount_rail_right`.
- Moving: `Bolt` (charging handle). Factory mag: existing AR 30-round magazine (`mag_ar_30`, same shape as the AR-556 one).

**dw308_talon: Draxen Werk DW-308 Talon** (7.62 battle rifle), ~1.02 m, 10-12k
- Shape: roller-delayed battle rifle, long stamped receiver with cocking tube over the barrel and non-reciprocating handle forward-left, **drum rear sight**, hooded ring front post, claw notches on the receiver top, slim ventilated polymer handguard, pistol-grip housing with trigger guard, fixed polymer stock, straight steel box magazine, three-prong flash hider.
- Groups: `handguard` (`Handguard_Poly`), `pistolgrip` (grip housing `Grip_Poly`), `stock` (`Stock_Poly`), `muzzleDevice` (prong flash hider).
- Irons `irons_talon_drum`.
- Mount points: `Mount_optic` (receiver top, claw notches), `Mount_muzzle`, `Mount_handguard`, `Mount_pistolgrip`, `Mount_stock`.
- Moving: none. Factory mag: `mag_dw308_20`.

**vs9_hush: Zarech ZS-9 Hush** (integrally suppressed 9x39), ~0.89 m, 9-12k
- Shape: compact Varnhold-style stamped receiver, front half is a **large integral suppressor tube** (~0.045 m diameter) over the barrel with a front cap (`Muzzle` mesh = cap), short polymer handguard over the suppressor rear, left dovetail, front post on the suppressor top, **open skeleton stock** (wood-laminate frame), straight-ish 9x39 magazine.
- Groups: `handguard` (`Handguard_Poly`), `pistolgrip` (`Grip_Poly`, same as VK grip), `stock` (`Stock_Wood`, skeleton).
- Irons `irons_vk_tangent`.
- Mount points: `Mount_mount` (left dovetail), `Mount_handguard`, `Mount_pistolgrip`, `Mount_stock`.
- Moving: `Bolt`. Factory mag: `mag_vs9_20`.

### 2.4 Shotguns

**vs12_brute: Varnhold VS-12 Brute** (box-fed semi-auto 12 ga), ~1.04 m, 9-12k
- Shape: oversized Varnhold-style receiver with dust cover, long gas tube, large rectangular 12 ga box magazine, ramp front sight post near the muzzle, thread at the muzzle with a thin protector ring.
- Groups: `dustcover` (same as VK `dc_vk_std`, scaled to this receiver only if needed; otherwise identical), `handguard` (`Handguard_Poly`, larger forend), `pistolgrip` (VK grip), `stock` (VK polymer stock).
- Irons `irons_vk_tangent`.
- Mount points: `Mount_dustcover`, `Mount_mount` (left dovetail), `Mount_muzzle`, `Mount_handguard`, `Mount_pistolgrip`, `Mount_stock`.
- Moving: `Bolt`. Factory mag: `mag_vs12_5`.

**b20_coach: Corvel B20 Coach** (side-by-side 12 ga), ~1.12 m, 8-10k
- Shape: boxlock side-by-side double, case-coloured action body (`Receiver`, slightly lighter steel), top lever, double triggers, splinter wood forend clipped under the barrels (keep it in `Receiver_Wood`, it stays with sawn barrels), raised rib with a brass bead.
- Groups: `barrel` (both barrels + rib + bead; crowns = `Muzzle` mesh), `stock` (straight-wrist wood stock with checkered wrist, `Stock_Wood`).
- Sights: `RearAperture` = rear end of the rib, `FrontPost` = bead (points only; no irons slot, no SightFront/SightRear meshes).
- `Muzzle` point: between the two bores at the crowns. Mount points: `Mount_barrel` (action face, on the centre line), `Mount_stock` (rear of action at the wrist).
- Moving: none. No magazine model (built-in breech).

### 2.5 Marksman and bolt rifles

**vd54_steppe: Varnhold VD-54 Steppe** (7.62x54R marksman rifle), ~1.22 m, 10-12k
- Shape: long slim semi-auto, short-stroke piston, two-piece vented **wood handguard**, **skeletonised wood thumbhole stock** with cheek rest (the pistol grip is part of the stock), left dovetail scope rail, tangent rear sight, front post near the muzzle, long slotted flash hider, tapered 10-round box magazine.
- Groups: `handguard` (`Handguard_Wood`), `stock` (`Stock_Wood`, includes the thumbhole grip), `muzzleDevice` (slotted flash hider).
- Irons `irons_vk_tangent`.
- Mount points: `Mount_mount` (left dovetail), `Mount_muzzle`, `Mount_handguard`, `Mount_stock`. `PistolGrip` point inside the thumbhole grip.
- Moving: `Bolt` (carrier handle). Factory mag: `mag_vd54_10`.

**vm91_ploughman: Varnhold VM-91 Ploughman** (old 7.62x54R bolt-action), ~1.23 m, 8-11k
- Shape: long old-pattern bolt rifle, hex-sided receiver, straight bolt handle (`Bolt`), fixed 5-round internal magazine with floorplate, **one-piece full-length wood stock** with straight wrist, two barrel bands, cleaning rod under the barrel, ladder rear sight on the barrel ahead of the receiver, hooded front post at the muzzle.
- Groups: `stock` (stock + barrel bands + butt plate, `Stock_Wood`; the barrelled action stays when it is hidden).
- Irons `irons_vm91` (ladder rear, hooded post).
- Mount points: `Mount_stock` (receiver underside centre, where the action sits in the stock), `Mount_mount` (left side of the receiver, scope base position), `Mount_muzzle` (muzzle tip).
- Moving: `Bolt`. No magazine model (internal).

**hn308_vantage: Corvel CV-308 Vantage** (.308 bolt rifle), ~1.12 m, 9-12k
- Shape: modern bolt action, round receiver with a long integral top rail, fluted bolt with oversized knob, heavy free-floated barrel with thread, flush 5-round detachable box, **hunting stock** (sporter shape with palm swell, olive-grey polymer `Stock_Olive`, soft butt pad).
- Groups: `barrel` (`Barrel`, crown = `Muzzle` mesh), `stock` (whole stock incl. forend).
- No irons (no RearAperture/FrontPost).
- Mount points: `Mount_optic` (rail centre), `Mount_barrel` (receiver front face), `Mount_stock` (action underside), `Mount_tactical` (short rail stub on the receiver front, right side).
- Moving: `Bolt`. Factory mag: `mag_hn308_5`.

### 2.6 Machine guns

**lmg556_anvil: Brevaux BX-249 Anvil** (5.56 LMG), ~1.04 m, 10-12k
- Shape: belt-fed light MG, rectangular stamped receiver with hinged feed-tray cover (rail on top), secondary magazine well angled out the left side under the feed tray, quick-change barrel with carry handle and gas block, ribbed heat-shield handguard, right-side charging handle, plastic belt box hanging under the left.
- Groups: `barrel` (barrel + carry handle + gas block), `handguard` (`Handguard_Poly`), `stock` (fixed ribbed polymer stock `Stock_Poly`), `bipod` (folding bipod, legs folded forward along the barrel).
- Irons `irons_anvil`: rear aperture on the feed cover, front post on the **receiver front** (not on the barrel, so it survives a barrel swap).
- Mount points: `Mount_optic` (feed cover rail), `Mount_barrel` (receiver front face), `Mount_handguard`, `Mount_stock`, `Mount_bipod` (under the receiver front).
- Moving: `Bolt` (charging handle). Factory mag: `mag_anvil_100` (box).

**vp54_thresher: Varnhold VP-54 Thresher** (7.62x54R GPMG), ~1.19 m, 10-12k
- Shape: long stamped receiver with top feed cover, left dovetail, long fluted barrel with carry handle, flash hider, gas regulator block, integral pistol grip, **skeleton stock** (open frame, polymer), bipod under the gas block area, steel belt box hanging under the left.
- Groups: `barrel` (barrel + carry handle + gas block), `muzzleDevice` (flash hider, sits on the barrel), `stock` (`Stock_Poly`), `bipod`.
- Irons `irons_vp54`: rear leaf on the feed cover, front post on the receiver front/gas cylinder.
- Mount points: `Mount_mount` (left dovetail), `Mount_barrel`, `Mount_stock`, `Mount_bipod`.
- Moving: `Bolt` (right-side charging handle). Factory mag: `mag_vp54_100`.
- Mods asset also: `fh_vp54` (it moves to the short barrel).

---

## 3. Magazines (42 items, 39 models)

Size = L (front-back at the feed lips, X) × W (Y) × H (drop below the well, Z), metres. Origin/`Mount` = feed lips centre. Mesh name `Magazine` (+ `Lens` never). Polymer = `_Poly`.

**No model (built in, part of the weapon):** `mag_r357_cyl` (revolver cylinder), `mag_b20_breech` (double-barrel breech), `mag_vm91_internal` (fixed box with floorplate).

| Well | id | Name | Type / shape | Size | Material | Tris |
|---|---|---|---|---|---|---|
| p9 | mag_p9_12 | P9 12-round compact | short double-stack, pinky base pad | 0.03×0.022×0.10 | steel body, polymer pad | 500 |
| p9 | mag_p9_33 | P9 33-round stick | long stick, slight forward curve | 0.035×0.023×0.25 | polymer | 700 |
| k45p | mag_k45p_8 | VA-45 8-round | single stack, flush flat pad | 0.032×0.018×0.12 | steel | 500 |
| k45p | mag_k45p_13 | VA-45 13-round ext. | single stack + polymer extension sleeve | 0.032×0.02×0.17 | steel + polymer | 600 |
| kp18 | mag_kp18_20 | KP-18 20-round | double stack, extended pad | 0.032×0.023×0.13 | polymer | 500 |
| kp18 | mag_kp18_33 | KP-18 33-round | long stick, straight | 0.035×0.023×0.24 | polymer | 700 |
| hn57 | mag_hn57_20 | BX-57 20-round | long slim, flush | 0.035×0.02×0.13 | polymer | 500 |
| hn57 | mag_hn57_30 | BX-57 30-round ext. | slim + stepped extension | 0.035×0.02×0.18 | polymer | 600 |
| t9 | mag_t9_15 | DM-9 15-round | short, slight curve | 0.032×0.024×0.12 | steel | 600 |
| t9 | mag_t9_30 | DM-9 30-round | curved double stack, ribbed sides | 0.035×0.024×0.22 | steel | 800 |
| t9 | mag_t9_50 | DM-9 50-round drum | single round drum (Ø0.11, 0.06 thick) on a 0.07 feed tower | 0.11×0.06×0.18 | polymer | 1.4k |
| pp9 | mag_pp9_20 | PP-9 20-round | straight box | 0.03×0.024×0.13 | steel | 500 |
| pp9 | mag_pp9_30 | PP-9 30-round | straight box, ribbed | 0.03×0.024×0.19 | steel | 600 |
| pdw57 | mag_pdw57_50 | BX-P57 50-round top | flat horizontal box lying along the gun top; `Mount` at the rear underside centre; translucent smoke | 0.30×0.045×0.035 | polymer (smoke) | 800 |
| vk74 | mag_vk74_30 | VK-74 30-round polymer | moderate curve, ribbed, reinforced lips | 0.065×0.028×0.20 | polymer | 900 |
| vk74 | mag_vk74_45 | VK-74 45-round | longer moderate curve | 0.065×0.028×0.27 | polymer | 1k |
| vk74 | mag_vk74_60 | VK-74 60-round quad | widens to a quad stack below the well, slight curve | 0.065×0.045×0.25 | polymer | 1.2k |
| vk47 | mag_vk47_10 | VK-47 10-round | short stubby, curved | 0.07×0.03×0.10 | polymer | 600 |
| vk47 | mag_vk47_30 | VK-47 30-round steel | **deep curve**, stamped ribs, front lug | 0.07×0.03×0.24 | steel | 1k |
| vk47 | mag_vk47_40 | VK-47 40-round | deeper/longer curve | 0.07×0.03×0.31 | polymer | 1k |
| vk47 | mag_vk47_75 | VK-47 75-round drum | round drum (Ø0.17, 0.07 thick) with a curved feed tower | 0.17×0.07×0.24 | polymer + steel lips | 1.5k |
| stanag | mag_ar_40 | AR 40-round | straight-then-slight curve, window | 0.06×0.024×0.25 | polymer | 900 |
| stanag | mag_ar_60 | AR 60-round quad | quad stack, wide body below the well | 0.06×0.045×0.23 | polymer | 1.1k |
| dw308 | mag_dw308_10 | DW-308 10-round | short straight box | 0.075×0.028×0.10 | steel | 600 |
| dw308 | mag_dw308_20 | DW-308 20-round | straight box, waffle ribs | 0.075×0.028×0.19 | steel | 800 |
| dw308 | mag_dw308_50 | DW-308 50-round drum | **twin-lobe** drum (two Ø0.11 lobes either side of the tower) | 0.12×0.15×0.19 | polymer | 1.5k |
| vs9 | mag_vs9_10 | ZS-9 10-round | short, slight curve | 0.07×0.028×0.11 | polymer | 600 |
| vs9 | mag_vs9_20 | ZS-9 20-round | slight curve | 0.07×0.028×0.19 | polymer | 800 |
| vs12 | mag_vs12_5 | VS-12 5-shell | wide flat box | 0.09×0.035×0.12 | polymer | 700 |
| vs12 | mag_vs12_8 | VS-12 8-shell | longer box, slight curve | 0.09×0.035×0.19 | polymer | 800 |
| vs12 | mag_vs12_20 | VS-12 20-shell drum | large round drum (Ø0.22, 0.075 thick) | 0.22×0.075×0.25 | polymer | 1.5k |
| vd54 | mag_vd54_10 | VD-54 10-round | tapered rimmed-round box, steel ribs | 0.085×0.03×0.13 | steel | 700 |
| vd54 | mag_vd54_20 | VD-54 20-round | tapered, curved | 0.085×0.03×0.23 | polymer | 900 |
| hn308 | mag_hn308_5 | CV-308 5-round | flush box | 0.075×0.025×0.06 | polymer | 500 |
| hn308 | mag_hn308_10 | CV-308 10-round | short extended box | 0.075×0.028×0.11 | steel | 600 |
| anvil_box | mag_anvil_100 | BX-249 100-round belt box | hard plastic box + short belt stub to the feed tray; `Mount` = box top at the receiver latch | 0.12×0.06×0.13 | polymer | 1.2k |
| anvil_box | mag_anvil_200 | BX-249 200-round belt box | bigger hard box + belt stub | 0.17×0.08×0.15 | polymer | 1.3k |
| vp54_box | mag_vp54_100 | VP-54 100-round belt box | steel can with folding carry handle + belt stub | 0.17×0.08×0.15 | steel | 1.3k |
| vp54_box | mag_vp54_50 | VP-54 50-round assault box | small steel can + belt stub | 0.12×0.06×0.10 | steel | 1k |

---

## 4. Weapon parts (141)

Columns: **Size** L×W×H m (approx.). **Points** beyond `Mount` (always). **Asset**: `Mods` = needs its own part model; `baked` = factory-only part, already modelled inside its weapon (no separate model); `baked + Mods` = baked in the weapon *and* exported as its own model. Optic points `EyeRear`/`EyeFront` + a `Lens` mesh are implied for every optic.

### 4.1 Optics (9)
| id | Name | Shape | Size | Points | Tris | Asset |
|---|---|---|---|---|---|---|
| optic_gale_ring | Brevaux Gale ring sight | thin round ring (Ø0.045) with a dot emitter at the bottom, on a low curved arm and flat clamp base; shaped to the PDW top | 0.08×0.05×0.06 | Eye*, Lens | 800 | Mods (not baked) |
| optic_dot_tube | Ostrin Comet tube red dot | 30 mm tube dot sight, rear/front lens, turret block on top and right, integral low cross-slot rail mount | 0.13×0.045×0.07 | Eye*, Lens ×2 | 1.5k | Mods |
| optic_dot_closed | Ostrin Halo enclosed micro dot | small enclosed box emitter, square window, pistol slide footprint | 0.045×0.03×0.03 | Eye*, Lens ×2 | 600 | Mods |
| optic_holo_mini | Halveen Wick mini holographic | compact box body, square window with a top hood, side buttons, low QD lever | 0.09×0.045×0.06 | Eye*, Lens ×2 | 1.2k | Mods |
| optic_reflex_rook | Kaltberg Rook reflex sight | eastern reflex: rounded-square open window with thick frame, rubber hood strip, side clamp lever | 0.11×0.045×0.07 | Eye*, Lens | 1.2k | Mods |
| optic_3x_prism | Veyrin Threefold 3x prism | short boxy prism body, 0.025 eyepiece with rubber ring, front objective, integral rail mount | 0.11×0.05×0.07 | Eye*, Lens ×2 | 1.8k | Mods |
| optic_4x_sentinel | Kaltberg Sentinel 4x combat scope | eastern combat scope: long tube with flared objective, long rubber eyecup, side turret housing, low rail clamp base | 0.27×0.05×0.08 | Eye*, Lens ×2 | 2k | Mods |
| optic_6x_ranger | Aurenholt Ranger 6x scope | 30 mm tube, 40 mm objective bell, elevation/windage turrets, two rings on a one-piece base, short rail on top of the rings (backup dot) | 0.30×0.06×0.09 | Eye*, Lens ×2, `Mount_piggyback` | 2.5k | Mods |
| optic_10x_longwatch | Soren & Vale Longwatch 10x scope | long 34 mm tube, 56 mm objective, big turrets + side parallax knob, rings, short top rail | 0.36×0.07×0.10 | Eye*, Lens ×2, `Mount_piggyback` | 3k | Mods |

### 4.2 Iron sights (11): all baked, no separate model
Modelled inside the weapon as `SightRear`/`SightFront`. See each weapon in section 2.
`irons_k45p` (squared notch + blade), `irons_r357` (topstrap notch; blade on the barrel), `irons_kp18` (notch + post), `irons_hn57` (adjustable notch + tall post), `irons_hornet_drum` (rotary drum + hooded ring), `irons_vk_tangent` (tangent leaf + hooded post; PP-9, VK-74, VK-47, ZS-9, VS-12, VD-54), `irons_falke_flip` (flip-up rail sights, folding), `irons_talon_drum` (rotary drum + hooded ring), `irons_vm91` (ladder + hooded post), `irons_anvil` (feed-cover aperture + post), `irons_vp54` (feed-cover leaf + post).

### 4.3 Mounts (7)
| id | Name | Shape | Size | Points | Tris | Asset |
|---|---|---|---|---|---|---|
| mount_dovetail_low | Verrin Saddle dovetail mount | side clamp that grips the left receiver dovetail, arches over the top, short cross-slot rail on top centred on the bore | 0.12×0.06×0.07 | `Mount_optic` (rail top) | 800 | Mods |
| mount_dovetail_rail | Verrin Bridge QD dovetail rail | same side clamp with QD lever, long top rail; second short rail step at the rear-top for a dot | 0.20×0.06×0.08 | `Mount_optic`, `Mount_piggyback` | 1k | Mods |
| mount_cantilever | Verrin Reach cantilever mount | rail clamp base with the ring/rail pushed forward and up on an arm | 0.12×0.035×0.05 | `Mount_optic` | 700 | Mods |
| mount_riser_tall | Verrin Tower tall riser | tall rectangular riser block with lightening cuts, rail on top | 0.08×0.025×0.04 | `Mount_optic` | 500 | Mods |
| mount_claw_hornet | Draxen Werk Hornet claw mount | clamp that hooks the DM-9's claw notches, two lever nuts, rail on top | 0.12×0.035×0.05 | `Mount_optic` | 800 | Mods |
| mount_vm91_side | Varnhold VM-91 side scope mount | offset bracket on the left of the VM-91 receiver, lifts a rail over the bore (clears the bolt) | 0.12×0.05×0.07 | `Mount_optic` (over the bore, Y=0) | 700 | Mods |
| mount_vm91_scout | Verrin Pioneer scout rail | long rail clamped to the rear barrel ahead of the receiver. `Mount` is on the left receiver point, so the rail sits **forward** of origin (~+0.12 m) | 0.20×0.03×0.03 | `Mount_optic` | 600 | Mods |

### 4.4 Dust covers and gas tubes (Varnhold) (5)
| id | Name | Shape | Size | Points | Tris | Asset |
|---|---|---|---|---|---|---|
| dc_vk_std | Varnhold VK dust cover | stamped ribbed cover, rounded rear tab | 0.24×0.04×0.03 | – | 500 | baked |
| dc_vk_rail | Strake Spine railed dust cover | thicker cover with a full-length top rail | 0.24×0.045×0.04 | `Mount_rail_top` | 800 | Mods |
| dc_vk_hinge | Strake Latch hinged rail cover | cover with front hinge block on the rear sight base, rear lock, top rail | 0.25×0.045×0.045 | `Mount_rail_top` | 1k | Mods |
| gt_vk_std | Varnhold VK gas tube and upper guard | gas tube with a polymer upper guard, lever lock at rear | 0.22×0.04×0.035 | – | 600 | baked |
| gt_vk_rail | Strake Overpass railed gas tube | gas tube with an aluminium upper rail block | 0.22×0.04×0.04 | `Mount_rail_top` | 800 | Mods |

### 4.5 Muzzle devices (19)
`Mount` = rear face (thread start), `Muzzle` at the exit, all centred on the bore. Length along X.
| id | Name | Shape | Size | Points | Tris | Asset |
|---|---|---|---|---|---|---|
| brake_vk74 | VK-74 muzzle brake | two-chamber cylinder brake, front cut ports | 0.08×Ø0.025 | Muzzle | 500 | baked |
| fh_vk47_slant | VK-47 slant brake | short cylinder with angled front cut | 0.05×Ø0.022 | Muzzle | 300 | baked |
| fh_talon | Talon flash hider | three-prong open flash hider | 0.07×Ø0.024 | Muzzle | 500 | baked |
| fh_vd54 | VD-54 flash hider | long cylinder with 5 lengthwise slots | 0.09×Ø0.025 | Muzzle | 500 | baked |
| fh_vp54 | VP-54 flash hider | conical flash hider with slots | 0.08×Ø0.028 | Muzzle | 500 | baked + Mods |
| brake_545_shield | Ashgrave Brakeshield 5.45 brake | big ported brake with a round shield plate at the rear | 0.09×Ø0.04 | Muzzle | 800 | Mods |
| comp_vk_vane | Ashgrave Vane VK compensator | compensator with top ports and side fins | 0.07×Ø0.028 | Muzzle | 700 | Mods |
| brake_308_tri | Torrmark Trident .308 brake | three-port side brake, flat sides | 0.08×0.035×0.03 | Muzzle | 700 | Mods |
| comp_54_ridge | Ashgrave Ridgeline 7.62x54R comp | long comp with top slots and a ridge spine | 0.09×Ø0.03 | Muzzle | 700 | Mods |
| fh_57_cone | Brevaux Cone 5.7 flash hider | small cone with slots | 0.045×Ø0.02 | Muzzle | 300 | Mods |
| supp_545 | Quenmoor Kite 5.45 suppressor | slim can with a stepped front cap | 0.17×Ø0.036 | Muzzle | 800 | Mods |
| supp_762x39 | Quenmoor Bough 7.62x39 suppressor | thicker can, wrench flats at the rear | 0.18×Ø0.04 | Muzzle | 800 | Mods |
| supp_54 | Quenmoor Stillwater 7.62x54R suppressor | long heavy can with a heat-sleeve band | 0.22×Ø0.045 | Muzzle | 900 | Mods |
| supp_57 | Brackwater Whisper 5.7 suppressor | short slim can | 0.12×Ø0.03 | Muzzle | 700 | Mods |
| supp_12 | Stillhaven Dampen 12ga suppressor | big boxy-round can, oval front | 0.24×Ø0.055 | Muzzle | 900 | Mods |
| choke_12_full | Corvel full choke | short knurled extended choke tube ring | 0.035×Ø0.026 | Muzzle | 300 | Mods |
| brake_12_port | Torrmark Portcullis 12ga brake | squared brake with large side ports | 0.07×Ø0.034 | Muzzle | 600 | Mods |
| adapter_qd_hub | Tolvane Hub QD adapter | short threaded adapter with lugs and a locking collar | 0.04×Ø0.03 | Muzzle, `Mount_muzzle` (front lug face) | 500 | Mods |
| supp_qd_hub | Hollowmere Lantern QD suppressor | can with a rear QD collar that slips over the hub | 0.19×Ø0.042 | Muzzle | 900 | Mods |

### 4.6 Barrels (21)
`Mount` = chamber end (rear), `Muzzle` at the crown. Threaded barrels have `Mount_muzzle` at the thread tip (same place as Muzzle). Pistol barrels: barrel with chamber hood, only partly visible in the slide.
| id | Name | Shape | Length | Points | Tris | Asset |
|---|---|---|---|---|---|---|
| barrel_p9c_std | Tesk P9C barrel | short pistol barrel, hood | 0.09 | Muzzle | 300 | baked |
| barrel_p9c_thread | Tesk P9C threaded barrel | + 0.015 thread stub past the slide | 0.105 | Muzzle, `Mount_muzzle` | 400 | Mods |
| barrel_k45p_std | Vostrel Arms VA-45 barrel | barrel with bushing ring | 0.13 | Muzzle | 300 | baked |
| barrel_k45p_thread | Vostrel Arms VA-45 threaded barrel | + thread stub | 0.145 | Muzzle, `Mount_muzzle` | 400 | Mods |
| barrel_hn57_std | H&N BX-57 barrel | slim barrel | 0.12 | Muzzle | 300 | baked |
| barrel_hn57_thread | H&N BX-57 threaded barrel | + thread stub | 0.135 | Muzzle, `Mount_muzzle` | 400 | Mods |
| barrel_r357_4 | Redwick R357 4" barrel | barrel + full underlug + ramp blade (`Barrel_Blade`) | 0.12 | Muzzle | 800 | baked |
| barrel_r357_25 | Redwick R357 2.5" snub | short barrel, half lug, small blade | 0.08 | Muzzle | 600 | Mods |
| barrel_r357_6 | Redwick R357 6" railed barrel | long barrel, full lug, short top rail | 0.18 | Muzzle, `Mount_optic` | 1k | Mods |
| barrel_falke_16 | Aldritz Falke 16" barrel | barrel + gas block, exposed part ahead of shell | 0.41 | Muzzle, `Mount_muzzle` | 800 | baked |
| barrel_falke_12 | Aldritz Falke 12" short | same, short | 0.30 | Muzzle, `Mount_muzzle` | 800 | Mods |
| barrel_falke_20 | Aldritz Falke 20" long | same, long | 0.51 | Muzzle, `Mount_muzzle` | 800 | Mods |
| barrel_vantage_22 | H&N Vantage 22" barrel | heavy free-float contour, thread | 0.56 | Muzzle, `Mount_muzzle` | 600 | baked |
| barrel_vantage_16 | H&N Vantage 16" short | heavy, short | 0.41 | Muzzle, `Mount_muzzle` | 600 | Mods |
| barrel_vantage_26 | H&N Vantage 26" match | heavy, fluted | 0.66 | Muzzle, `Mount_muzzle` | 1k | Mods |
| barrel_anvil_std | Brevaux Anvil standard barrel | barrel + carry handle + gas block | 0.47 | Muzzle, `Mount_muzzle` | 1.5k | baked |
| barrel_anvil_para | Brevaux Anvil para barrel | short version, same handle | 0.35 | Muzzle, `Mount_muzzle` | 1.5k | Mods |
| barrel_vp54_std | Varnhold VP-54 barrel | long fluted barrel + carry handle + gas regulator | 0.60 | Muzzle, `Mount_muzzle` | 1.8k | baked |
| barrel_vp54_short | Varnhold VP-54 short barrel | short version | 0.43 | Muzzle, `Mount_muzzle` | 1.6k | Mods |
| barrel_b20_28 | Corvel B20 28" barrels | twin barrels, rib, bead, lugs | 0.71 | Muzzle (between bores) | 1.2k | baked |
| barrel_b20_sawn | Corvel B20 sawn-off barrels | same, cut short, no bead | 0.31 | Muzzle | 1k | Mods |

### 4.7 Handguards (19)
`Mount` = rear end where it meets the receiver/barrel nut, on the bore line. `LeftGrip` on all (underside middle). Rail child points sit on the rail surface centre.
| id | Name | Shape | Length | Points | Tris | Asset |
|---|---|---|---|---|---|---|
| hg_sentry_mlok | Strake Lattice 13" handguard (AR-556) | slim free-float tube with rows of rounded slots at 3, 6, 9 o'clock, full top rail | 0.33 | LeftGrip, `Mount_rail_top`, `Mount_mlok_bottom/left/right` | 2.5k | Mods |
| hg_heavy_mlok | Strake Lattice 15" heavy handguard (TF-308) | same, larger diameter | 0.38 | same | 2.5k | Mods |
| hg_hornet_slim | Draxen Werk Hornet slim handguard | slim round polymer forend | 0.16 | LeftGrip | 600 | baked |
| hg_hornet_rail | Brannoch Hornet tri-rail handguard | aluminium forend with bottom + side rails | 0.17 | LeftGrip, `Mount_rail_bottom`, `Mount_rail_right` | 1.2k | Mods |
| hg_hornet_wide | Draxen Werk Hornet wide forend | wide flat-bottom polymer forend with switch pad, side rails | 0.17 | LeftGrip, `Mount_rail_left`, `Mount_rail_right` | 1k | Mods |
| hg_vk_poly | Varnhold VK polymer handguard | lower polymer handguard, ribbed, finger shelf | 0.23 | LeftGrip | 800 | baked + Mods |
| hg_vk_wood | Varnhold VK wooden handguard | lower wood handguard with finger grooves, steel retainer | 0.23 | LeftGrip | 800 | baked + Mods |
| hg_vk_quad | Strake Quadrail VK handguard | squared aluminium lower with bottom/left/right rails | 0.23 | LeftGrip, `Mount_rail_bottom/left/right` | 1.5k | Mods |
| hg_vk_mlok | Strake Lattice VK slotted handguard | slim slotted lower | 0.25 | LeftGrip, `Mount_mlok_bottom/left/right` | 1.5k | Mods |
| hg_vs12_std | Varnhold VS-12 handguard | large polymer forend | 0.24 | LeftGrip | 800 | baked |
| hg_vs12_rail | Strake Quadrail VS-12 handguard | large railed forend | 0.25 | LeftGrip, `Mount_rail_bottom`, `Mount_rail_right` | 1.5k | Mods |
| hg_vs9_std | Zarech ZS-9 handguard | polymer sleeve around the suppressor rear | 0.17 | LeftGrip | 700 | baked |
| hg_vs9_rail | Strake Quadrail ZS-9 handguard | railed sleeve | 0.18 | LeftGrip, `Mount_rail_bottom/left/right` | 1.2k | Mods |
| hg_talon_std | Draxen Talon polymer handguard | slim ventilated polymer forend | 0.24 | LeftGrip | 900 | baked |
| hg_talon_rail | Strake Quadrail Talon handguard | full four-rail forend | 0.28 | LeftGrip, `Mount_rail_top/bottom/left/right` | 1.8k | Mods |
| hg_vd54_wood | Varnhold VD-54 wooden handguard | two-piece vented wood | 0.25 | LeftGrip | 900 | baked |
| hg_vd54_rail | Strake Quadrail VD-54 handguard | railed two-piece | 0.26 | LeftGrip, `Mount_rail_bottom`, `Mount_rail_right` | 1.5k | Mods |
| hg_anvil_std | Brevaux Anvil heat-shield handguard | ribbed polymer lower + vented heat shield | 0.22 | LeftGrip | 1k | baked |
| hg_anvil_rail | Strake Quadrail Anvil handguard | railed lower | 0.23 | LeftGrip, `Mount_rail_bottom/left/right` | 1.5k | Mods |

### 4.8 Rail segments (3)
`Mount` = underside of the slotted clamp face (sits on a slot row).
| id | Name | Shape | Size | Points | Tris | Asset |
|---|---|---|---|---|---|---|
| rail_seg_short | Strake Notch 3-slot | short cross-slot rail piece, 2 screws | 0.04×0.021×0.01 | `Mount_rail` | 300 | Mods |
| rail_seg_long | Strake Notch 7-slot | longer piece, 3 screws | 0.09×0.021×0.01 | `Mount_rail` | 400 | Mods |
| rail_seg_angled | Strake Notch 45° | short piece on a 45° wedge (offsets to the side) | 0.035×0.025×0.02 | `Mount_rail` (on the angled face) | 400 | Mods |

### 4.9 Foregrips and bipods (8)
Foregrips: `Mount` = top of the rail clamp, body hangs -Z, `LeftGrip` on the grip centre. Bipods: legs **folded forward** along +X.
| id | Name | Shape | Size | Points | Tris | Asset |
|---|---|---|---|---|---|---|
| grip_stubby | Halvik Stub short grip | short cylinder grip, ribbed | 0.03×0.03×0.05 | LeftGrip | 400 | Mods |
| grip_vert_long | Grimwald Column long vertical grip | long vertical grip, finger grooves, end cap | 0.035×0.033×0.11 | LeftGrip | 600 | Mods |
| grip_handstop | Grimwald Stopper handstop | small angled lip | 0.04×0.02×0.025 | LeftGrip (just behind it) | 300 | Mods |
| grip_angle_short | Halvik Wedge short angled grip | wedge grip, rear-sloping | 0.08×0.028×0.04 | LeftGrip | 500 | Mods |
| grip_pod | Halvik Strut bipod grip | thick vertical grip that splits into two short legs (closed) | 0.04×0.04×0.16 | LeftGrip | 900 | Mods |
| bipod_anvil | Brevaux Anvil folding bipod | two telescoping legs with feet, clamp on the receiver/gas block | 0.30×0.05×0.04 | – | 1.2k | baked |
| bipod_vp54 | Varnhold VP-54 bipod | two stamped legs with spade feet | 0.33×0.05×0.04 | – | 1.2k | baked |
| bipod_strider | Grimwald Strider rail bipod | compact rail bipod, swivel base, notched legs | 0.20×0.05×0.04 | – | 1k | Mods |

### 4.10 Pistol grips (9)
`Mount` = top of the grip where it meets the receiver; grip hangs -Z and leans back.
| id | Name | Shape | Size | Points | Tris | Asset |
|---|---|---|---|---|---|---|
| pg_sentry_skel | Halvik Lattice skeleton pistol grip (AR) | open skeleton frame grip | 0.05×0.03×0.11 | – | 600 | Mods |
| pg_vk_std | Varnhold VK pistol grip | classic ribbed polymer grip | 0.05×0.03×0.11 | – | 500 | baked |
| pg_vk_ergo | Grimwald Palm VK grip | ergonomic grip with palm swell, beavertail | 0.055×0.033×0.11 | – | 700 | Mods |
| pg_vk_rubber | Corrowind Hold rubber VK grip | rubber-overmolded grip, finger grooves | 0.055×0.034×0.11 | – | 700 | Mods |
| pg_talon_std | Draxen Talon pistol grip | grip housing with integral trigger guard | 0.11×0.035×0.12 | – | 900 | baked |
| pg_talon_ergo | Grimwald Palm Talon grip | same housing with ergonomic grip | 0.11×0.035×0.12 | – | 1k | Mods |
| pg_r357_wood | Redwick R357 wooden grips | smooth wood revolver grips | 0.045×0.035×0.09 | – | 500 | baked |
| pg_r357_rubber | Redwick R357 rubber grips | finger-groove rubber, wraps the backstrap | 0.05×0.037×0.10 | – | 600 | Mods |
| pg_r357_target | Redwick R357 target grips | oversized wood target grips with thumb rest | 0.055×0.04×0.11 | – | 700 | Mods |

### 4.11 Stocks (26)
`Mount` = front contact face with the receiver/tube, on the stock's attachment axis. `Mount_buttpad` = butt face centre where listed.
| id | Name | Shape | Length | Points | Tris | Asset |
|---|---|---|---|---|---|---|
| stock_sentry_mod | Grimwald modular buttstock (AR) | adjustable tube stock with cheek riser | 0.20 | `Mount_buttpad` | 1.2k | Mods |
| stock_sentry_pdw | Halvik Stub PDW stock (AR) | collapsed short stock with two rods | 0.12 | – | 900 | Mods |
| stock_vk_adapter | Strake TubeLink VK stock adapter | VK trunnion block with a buffer tube | 0.17 | `Mount_stock` (tube rear end) | 600 | Mods |
| stock_vk_poly | Varnhold VK polymer stock | fixed polymer stock, ribbed butt | 0.25 | `Mount_buttpad` | 1k | baked + Mods |
| stock_vk_wood | Varnhold VK wooden stock | fixed wood stock, steel butt plate | 0.25 | `Mount_buttpad` | 1k | baked + Mods |
| stock_vk_fold | Varnhold VK side-folding stock | skeleton tubular side-folder, modelled open | 0.24 | – | 1k | Mods |
| stock_vk_crest | Corrowind Crest VK stock | modern adjustable stock with cheek riser on a folding hinge block | 0.26 | `Mount_buttpad` | 1.5k | Mods |
| stock_hornet_fixed | Draxen Werk Hornet fixed stock | fixed polymer stock | 0.24 | – | 900 | baked |
| stock_hornet_retract | Draxen Werk Hornet retractable stock | two-rail collapsing stock with cupped butt, modelled extended | 0.23 | – | 1k | Mods |
| stock_pp9_fold | Varnhold PP-9 folding stock | stamped top-folder with butt plate | 0.24 | – | 700 | baked |
| stock_kp18_wire | Kessmark KP-18 wire stock | bent wire stock with grip-bottom lug, butt loop | 0.25 | – | 700 | Mods |
| stock_vs9_skel | Zarech ZS-9 skeleton stock | open wood-laminate skeleton | 0.25 | – | 900 | baked |
| stock_talon_fixed | Draxen Talon fixed stock | fixed polymer stock with butt pad | 0.26 | `Mount_buttpad` | 1k | baked |
| stock_talon_retract | Draxen Talon retractable stock | two-strut collapsing stock, extended | 0.24 | – | 1k | Mods |
| stock_talon_prec | Grimwald Marksman Talon precision stock | heavy stock with adjustable cheek and pad | 0.28 | `Mount_buttpad` | 1.5k | Mods |
| stock_vd54_thumb | Varnhold VD-54 thumbhole stock | skeletonised wood thumbhole stock with cheek rest | 0.33 | `Mount_buttpad` | 1.5k | baked |
| stock_vd54_fold | Varnhold VD-54 folding stock | polymer side-folder with separate pistol grip and cheek riser, open | 0.32 | – | 1.5k | Mods |
| stock_vm91_wood | Varnhold VM-91 wooden stock | full-length one-piece wood stock + bands | 0.95 | – | 2k | baked |
| stock_vm91_chassis | Strake Frame VM-91 chassis | aluminium chassis: forend tube, AR grip mount, skeleton adjustable butt | 0.95 | `Mount_pistolgrip`, `Mount_buttpad`, `Mount_rail_bottom` | 2.5k | Mods |
| stock_vantage_hunt | H&N Vantage hunting stock | sporter stock incl. forend | 0.80 | `Mount_buttpad` | 2k | baked |
| stock_vantage_chassis | Strake Frame Vantage chassis | aluminium chassis with AR grip mount, adjustable butt, forend rails | 0.80 | `Mount_pistolgrip`, `Mount_buttpad`, `Mount_rail_bottom`, `Mount_rail_left` | 2.5k | Mods |
| stock_anvil_fixed | Brevaux Anvil fixed stock | ribbed polymer stock | 0.28 | – | 1k | baked |
| stock_anvil_collapse | Brevaux Anvil collapsible stock | tube collapsible stock, extended | 0.24 | – | 1k | Mods |
| stock_vp54_skel | Varnhold VP-54 skeleton stock | open-frame polymer stock | 0.30 | – | 1k | baked |
| stock_b20_wood | Corvel B20 wooden stock | straight-wrist checkered wood stock | 0.36 | – | 1.2k | baked |
| stock_b20_pistol | Corvel B20 pistol-grip stock | cut-down wood pistol grip (wrist only) | 0.12 | – | 700 | Mods |

### 4.12 Buttpad, charging handle, tactical (4)
| id | Name | Shape | Size | Points | Tris | Asset |
|---|---|---|---|---|---|---|
| pad_recoil_pro | Halvik Absorb recoil pad | thick ribbed rubber pad | 0.025×0.045×0.13 | – | 400 | Mods |
| ch_sentry_ambi | Tolvane Twinlatch ambi charging handle (AR) | T-handle with large latches on both sides | 0.07×0.06×0.015 | – | 500 | Mods |
| tac_combo | Corvane Duet light and laser | boxy module: round light head + small laser window side by side | 0.08×0.035×0.035 | Light, Laser | 900 | Mods |
| tac_light_compact | Solveil Glint compact light | short cylinder light on a rail clamp | 0.07×0.025×0.03 | Light | 600 | Mods |

---

## 5. Priority and runs (~5 items per Codex run)

"weapon" runs include its baked factory parts and the factory magazine as `Magazine`. "(export)" = copy a baked part out of the same file as its own Mods model.

| Run | Items |
|---|---|
| 1 | vk74_stray, hg_vk_poly (export), stock_vk_poly (export), mag_vk74_30, mag_vk74_45 |
| 2 | t9_hornet, mag_t9_30, mag_t9_15, mag_t9_50, mount_claw_hornet |
| 3 | vk47_bastion, hg_vk_wood (export), stock_vk_wood (export), mag_vk47_30, mag_vk47_40 |
| 4 | p9c_ember, mag_p9_12, mag_p9_33, barrel_p9c_thread, optic_dot_closed |
| 5 | pp9_sable, mag_pp9_30, mag_pp9_20, mount_dovetail_low, optic_reflex_rook |
| 6 | optic_holo_mini, optic_dot_tube, optic_3x_prism, optic_4x_sentinel, mount_riser_tall |
| 7 | dc_vk_rail, dc_vk_hinge, gt_vk_rail, hg_vk_quad, hg_vk_mlok |
| 8 | supp_545, supp_762x39, comp_vk_vane, brake_545_shield, pg_vk_ergo |
| 9 | pg_vk_rubber, stock_vk_fold, stock_vk_crest, stock_vk_adapter, mag_vk74_60 |
| 10 | grip_stubby, grip_vert_long, grip_handstop, grip_angle_short, tac_light_compact |
| 11 | tac_combo, rail_seg_short, rail_seg_long, rail_seg_angled, mag_vk47_10 |
| 12 | mag_vk47_75, mount_dovetail_rail, mount_cantilever, optic_6x_ranger, optic_10x_longwatch |
| 13 | k45p_thorn, mag_k45p_8, mag_k45p_13, barrel_k45p_thread, supp_qd_hub |
| 14 | hn57_wisp, mag_hn57_20, mag_hn57_30, barrel_hn57_thread, supp_57 |
| 15 | kp18_kestrel, mag_kp18_20, mag_kp18_33, stock_kp18_wire, fh_57_cone |
| 16 | r357_lantern, barrel_r357_25, barrel_r357_6, pg_r357_rubber, pg_r357_target |
| 17 | pdw57_gale, optic_gale_ring, mag_pdw57_50, hg_hornet_rail, hg_hornet_wide |
| 18 | stock_hornet_retract, adapter_qd_hub, mag_ar_40, mag_ar_60, pad_recoil_pro |
| 19 | dg556_falke, barrel_falke_12, barrel_falke_20, bipod_strider, grip_pod |
| 20 | dw308_talon, mag_dw308_20, mag_dw308_10, mag_dw308_50, brake_308_tri |
| 21 | hg_talon_rail, pg_talon_ergo, stock_talon_retract, stock_talon_prec, hg_sentry_mlok |
| 22 | vs9_hush, mag_vs9_20, mag_vs9_10, hg_vs9_rail, hg_heavy_mlok |
| 23 | vs12_brute, mag_vs12_5, mag_vs12_8, mag_vs12_20, hg_vs12_rail |
| 24 | supp_12, choke_12_full, brake_12_port, b20_coach, barrel_b20_sawn |
| 25 | stock_b20_pistol, vd54_steppe, mag_vd54_10, mag_vd54_20, hg_vd54_rail |
| 26 | stock_vd54_fold, comp_54_ridge, supp_54, vm91_ploughman, mount_vm91_side |
| 27 | mount_vm91_scout, stock_vm91_chassis, hn308_vantage, mag_hn308_5, mag_hn308_10 |
| 28 | barrel_vantage_16, barrel_vantage_26, stock_vantage_chassis, pg_sentry_skel, ch_sentry_ambi |
| 29 | lmg556_anvil, mag_anvil_100, mag_anvil_200, barrel_anvil_para, hg_anvil_rail |
| 30 | stock_anvil_collapse, vp54_thresher, fh_vp54 (export), mag_vp54_100, mag_vp54_50 |
| 31 | barrel_vp54_short, stock_sentry_mod, stock_sentry_pdw |

Check after each run: rig.json bbox matches the export, every point in the entry exists, tri count within budget, mesh names exactly as specified, preview PNG for review.

---

## 6. Engineering notes (not for Codex)

Code changes needed before or while this art lands (found while writing this spec):
1. `WeaponArt.ATTACHMENTS` only passes 6 fixed `Mount_*` names through. Batch 2 needs `Mount_barrel`, `Mount_mount`, `Mount_dustcover`, `Mount_gastube`, `Mount_pistolgrip`, `Mount_bipod`, `Mount_rail_left/right/bottom`: pass every `Mount_*` key through.
2. `AssetRig.rigMod` only creates Mount/AimPoint/Muzzle/LeftGrip/Light/Laser. Part child slots (`Mount_rail_top`, `Mount_muzzle`, `Mount_optic`, `Mount_piggyback`, `Mount_buttpad`, `Mount_pistolgrip`, ...) also need passing through, or parts on parts float to the weapon mount.
3. New rig.json key `groups` → set the `Group` attribute on import (FBX drops custom properties).
4. `GunModel.build` draws a factory part again whenever it has Mods art (`hasArt` wins over `inWeaponArt`), and `Combat.mountParts` (third person) draws every part with Mods art. With "baked + Mods" parts (hg_vk_poly, hg_vk_wood, stock_vk_poly, stock_vk_wood, fh_vp54) that duplicates the mesh. Skip Mods art while the slot holds its factory part and the weapon art has that group (keep `FACTORY_NOT_IN_ART` for optic_gale_ring).
5. `WeaponArt.LOOKS` is exact-name only: add material suffixes (`_Wood`, `_Poly`, `_Rubber`, `_Olive`, `_Tan`) or wood furniture renders as dark steel.
6. Separate magazine assets (`assets/Mags/`) are rigged by AssetRig (`WeaponArt.getMag`) but have no consumer yet (see `docs/art/IMPORTING.md`, Gaps).
7. Naming check: item names of `hg_sentry_mlok` / `hg_heavy_mlok` contain a real-world trademarked rail-standard name, and the id `stock_vk_crest` echoes a real accessory brand. This spec avoids them; consider renaming.
