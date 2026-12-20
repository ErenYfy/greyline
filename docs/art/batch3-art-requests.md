# Batch 3 art requests: guns, magazines, weapon parts (gunsmith batch)

For Codex (Blender scripts). Each entry is one model spec. Data source: `src/shared/ItemsBatch3.luau`, `Weapons.luau`, `WeaponParts.luau` (batch 3 sections). Pipeline, axes, rig.json, mesh names and budgets are **the same as batch 2** (`docs/art/batch2-art-requests.md` §1). Only the changes are listed in §1 below.

**Naming rule:** every brand, model name and roll mark here is ours (Brevaux, Draxen Werk, Kessmark, Brannoch, Corvel, Castellan, Varnhold, Zarech, Valdorno, Orvenne, Pellbridge, Strake, Verrin, Ostrin Optics, Halveen, Veyrin, Grimwald, Halvik, Corrowind, Lumivane, Corvane, Tolvane, Hollowmere, Mutewell, Brackwater). The "Ref type" line on each gun names the real-world type **only so you can look up photos for proportions and shape**. Never model a real logo, trademark, model name, proof mark or serial format. Never copy a real roll mark. Never commit reference screenshots to the repo (it is public).

---

## 1. Changes from batch 2

### 1.1 Finish: clean factory PBR, no wear
Same as the latest factory-finish pass (#25): **PBR maps BaseColor / Normal / Roughness / Metalness at 1024**, unique non-overlapping UVs, **no wear, no scratches, no carbon, no dirt**. Guns look new from the box.
- Real-world accurate proportions: build from photos of the ref type (overall length, barrel length, receiver height, grip angle, mag position). Measure, do not guess.
- Colours:
  - **Matte black** for most guns: anodised aluminium about `#2b2c2e` (upper a touch greyer than the lower), black polymer `#1e1f21` with molded micro-texture, black nitride steel.
  - **FDE / tan** `#8b7a5c` (Cerakote satin, or tan polymer): BX-556 Lance, BX-762 Halberd, BX-65 Pike and the DK-762 Gyr furniture. Mesh suffix `_Tan`.
  - **Plum polymer** `#4a2c2c` (Varnhold eastern polymer) on VK-556 Marten and VK-74K Spur furniture; **laminated wood** (orange-brown, visible ply lines in the normal/colour map) on VKU-74 Cinder handguard and ZS-9M Murmur stock/handguard. Suffix `_Plum` / `_Wood`.
  - Steel parts (barrels, muzzle devices, bolts): black nitride or grey phosphate, crisp.
- **Roll marks:** engraved with a light grey/white fill, on the left receiver side (and the slide left side for pistols). Text = our brand + model + caliber, e.g. `DRAXEN WERK  DK-556  5.56`, `BREVAUX  BX-762  7.62`, `VARNHOLD  VK-74K  5.45`. Add the selector markings in our own style (`S / 1 / A` or `0 / 1 / A`). No real-world markings.

### 1.2 New mount points and slot paths
- **Upper receivers (Draxen Werk DK guns):** the DK-556 and DK-762 have an `upper` slot. The weapon file still bakes the whole gun, but the upper half (upper receiver + barrel + handguard + charging handle) is its own groups: `upper`, `upper/barrel`, `upper/barrel/muzzle` (= `muzzleDevice` group name for that path), `upper/handguard`, `upper/charging`. Weapon point `Mount_upper` = the takedown-pin line at the top of the lower. Upper part models (`upper_dk556_std` etc.) have `Mount` there too, plus `Mount_barrel`, `Mount_handguard`, `Mount_charging`.
- **`Mount_magnifier`** on 1x holos/dots that take the new 3x flip magnifier (optic_holo_beacon, and add it to the existing optic_holo_mini, optic_dot_tube if re-exported): a point on the rail behind the sight, on the sight axis height.
- **`Mount_switch`** on tactical devices (tac_ir_box, tac_ir_pointer, tac_light_long): the cable port at the rear. The pressure switch `sw_pressure` has `Mount` at its cable end.
- **`Laser` / `IR`** points: IR devices put the emitter point as `Laser` (pointing +X); tac_ir_box has both `Laser` (visible) and `IR`.
- Other new child slots on parts: `Mount_piggyback` (prism/handle optics), `Mount_rail_aux` (rail_seg_9 second rail), `Mount_rail_top` and `Mount_mlok_*` on slotted handguards, as before.

### 1.3 Budgets
Same as batch 2 §1.5. Rifles 8-12k incl. baked parts and mag, handguns 5-8k, big parts 1-3k, small parts 300-1k, mags 500-1.5k (the twin drum up to 2k).

---

## 2. Weapons (23)

Common: required meshes `Receiver`, `Muzzle`; points `Muzzle`, `PistolGrip`, `Handguard`, `Trigger`, plus `RearAperture`/`FrontPost` when irons are listed, plus `Mount_<slot>` for each root slot except `irons`. "Groups" = factory parts as separate meshes → rig.json `groups` (slot path in brackets). Irons are always `SightFront`/`SightRear`. Factory mag baked as `Magazine`.

### 2.1 Brevaux modular rifles (FDE)

**hn556_lance: Brevaux BX-556 Lance** (5.56 modular rifle), ~0.89 m stock open, 9-11k
- Ref type: SCAR-L / Mk16 class.
- Shape: long monolithic upper with full-length top rail and short side/bottom rails at the front, reciprocating charging handle on the left (side slot), polymer lower with an AR-style mag well and ambi controls, hinged side-folding polymer stock with cheek riser and adjustable length, 14" barrel, flash hider.
- Finish: upper FDE Cerakote, lower and stock tan polymer, barrel black nitride.
- Groups: `barrel` (barrel + gas block), `barrel/muzzle` = muzzleDevice (`fh_hn556`), `pistolgrip` (`pg_hn_std`, tan), `stock` (`stock_hn_fold`).
- Irons `irons_hn_flip`: folding rear aperture at the rear of the top rail, folding front post at the front of it.
- Mount points: `Mount_optic` (top rail centre), `Mount_barrel` (receiver face), `Mount_rail_bottom`, `Mount_rail_left`, `Mount_rail_right` (front short rails), `Mount_pistolgrip`, `Mount_stock` (hinge).
- Moving: `ChargingHandle` (reciprocating, left). Factory mag: `mag_ar_30` (existing model).

**hn762_halberd: Brevaux BX-762 Halberd** (7.62 battle rifle), ~0.99 m, 10-12k
- Ref type: SCAR-H / Mk17 class. Same layout as the Lance, scaled up: taller and longer receiver, bigger straight 20-round steel mag, 16" heavier barrel, wider flash hider.
- Finish, groups, irons, mount points: as the Lance (`barrel_hn762_16`, `fh_hn762`, `pg_hn_std`, `stock_hn_fold`).
- Factory mag: `mag_hn762_20`.

**hn65_pike: Brevaux BX-65 Pike** (6.5 marksman rifle), ~1.08 m, 10-12k
- Ref type: Mk20 SSR class. Heavy receiver with a long 20" barrel and the **precision stock** (`stock_hn_ssr`: fixed-length look, adjustable cheek piece and butt with knobs).
- Groups: `barrel` (`barrel_hn65_20`), `barrel/muzzle` (`fh_hn762`), `pistolgrip`, `stock` (`stock_hn_ssr`). Roll mark `BX-65  6.5`.
- Factory mag: `mag_hn65_20`.

### 2.2 Draxen Werk DK piston rifles (black, DK-762 FDE furniture)

**dk556_osprey: Draxen Werk DK-556 Osprey** (5.56 piston carbine), ~0.80 m, 9-11k
- Ref type: HK416 A5 class. AR-pattern lower, piston upper with a thicker barrel nut, quad-rail free-float handguard, 11" barrel, ambi lower controls, slim buttstock on a buffer tube.
- Groups: `upper` (upper receiver shell + forward assist + ejection port cover), `upper/barrel` (`barrel_dk556_11`), `upper/barrel/muzzle` (`fh_dk556`), `upper/handguard` (`hg_dk556_quad`), `upper/charging` (`ch_sentry_std`), `pistolgrip` (`pg_sentry_std`), `stock` (`stock_dk_slim`).
- Irons `irons_sentry_flip` (existing AR folding pair).
- Mount points: `Mount_upper`, `Mount_optic` (upper top rail), `Mount_pistolgrip`, `Mount_stock` (buffer tube). The upper part carries `Mount_barrel`, `Mount_handguard`, `Mount_charging`.
- Moving: `Bolt` (carrier at the port), `ChargingHandle`. Factory mag: `mag_ar_30`.

**dk762_gyr: Draxen Werk DK-762 Gyr** (7.62 marksman rifle), ~0.97 m, 10-12k
- Ref type: G28 class. Larger version of the Osprey: 7.62 lower with straight mag well, slotted free-float handguard (`hg_dk762_lock`), 16.5" barrel, adjustable stock (`stock_dk_adjust`, cheek + LOP knobs). FDE stock and grip, black receivers.
- Groups/mounts as the Osprey, upper `upper_dk762_std`, `upper/barrel` = `barrel_dk762_16`, muzzle `fh_dk762`.
- Factory mag: `mag_dk762_10`.

**dk46_wasp: Draxen Werk DK-46 Wasp** (4.6 PDW), ~0.59 m stock out (0.42 in), 8-10k
- Ref type: MP7 class. Compact polymer receiver with the mag in the grip, top rail, short side rails, folding front grip under the muzzle, retractable two-rod stock with a flat butt plate.
- Groups: `foregrip` (`grip_dk46_fold`), `stock` (`stock_dk46_retract`).
- Irons `irons_dk46_flip` (folding rear and front on the top rail).
- Mount points: `Mount_optic`, `Mount_muzzle` (thread tip), `Mount_rail_left`, `Mount_rail_right`, `Mount_foregrip`, `Mount_stock`.
- Factory mag: `mag_dk46_30` (in the grip; let the base show).

**dg55_harrier: Draxen Werk DG-55 Harrier** (5.56 assault rifle), ~1.0 m, 9-11k
- Ref type: G36 class. Dark grey-black polymer receiver, integral **carry handle with a 3x sight** on top (`optic_dg55_handle`), side charging handle under the handle, ventilated polymer handguard with bipod sockets, skeletal side-folding stock, translucent smoky mags with lugs on the side.
- Groups: `optic` (`optic_dg55_handle`, with `Lens` ×2 and `EyeRear`/`EyeFront`), `barrel` (`barrel_dg55_18`), `barrel/muzzle` (`fh_dg55`), `handguard` (`hg_dg55_std`), `stock` (`stock_dg55_fold`).
- No irons (the handle sight is the sight).
- Mount points: `Mount_optic` (handle seat on the receiver top), `Mount_barrel`, `Mount_handguard`, `Mount_stock`.
- Factory mag: `mag_dg55_30` (smoky translucent: name `Magazine` and give it roughness 0.3 and slight transparency in the colour).

**dp45_rampart: Draxen Werk DP-45 Rampart** (.45 service pistol), ~0.20 m, 5-7k
- Ref type: USP .45 class. Polymer frame with a short rail, steel slide with rear serrations, exposed hammer, safety/decocker lever, larger trigger guard.
- Groups: `barrel` (`barrel_dp45_std`). Irons `irons_dp45` (three-dot). Mount points: `Mount_barrel`, `Mount_optic`, `Mount_tactical`.
- Moving: `Slide`. Factory mag: `mag_dp45_12`.

### 2.3 Kessmark (black)

**kx556_vigil: Kessmark KX-556 Vigil** (5.56 carbine), ~0.80 m, 9-11k
- Ref type: MCX Spear LT / Virtus class. Flat-sided upper with integral top rail, short-stroke piston, **non-reciprocating side charging handle plus an AR-style rear handle** (`ch_kx_std`), slotted handguard (`hg_kx_std`), folding telescoping stock (`stock_kx_fold`), reduced-angle grip (`pg_kx_std`), 11.5" barrel.
- Groups: `barrel`, `barrel/muzzle` (`fh_kx556`), `handguard`, `charging`, `pistolgrip`, `stock`.
- Irons `irons_kx_flip`.
- Mount points: `Mount_optic`, `Mount_barrel`, `Mount_handguard`, `Mount_charging`, `Mount_pistolgrip`, `Mount_stock` (folding hinge at the receiver rear).
- Factory mag: `mag_ar_30`.

**kx300_vigil: Kessmark KX-300 Vigil** (.300 subsonic carbine), ~0.74 m, 9-11k
- Same receiver as the KX-556 (one Blender file, two exports): 9" barrel, `fh_kx300`, mag `mag_ar300_30` (AR shape with a `.300` paint band near the base). Roll mark `KX-300  .300`.

**kr55_tannen: Kessmark KR-55 Tannen** (5.56 assault rifle), ~1.0 m, 9-11k
- Ref type: SG 550 class. Stamped steel receiver with polymer lower, **diopter drum rear sight** and hooded front post, short polymer handguard with a ribbed shell, side-folding skeleton stock with a solid butt, translucent mags with studs for clipping together.
- Groups: `barrel` (`barrel_kr55_20`, with bipod lugs), `barrel/muzzle` (`fh_kr55`), `handguard` (`hg_kr55_std`), `stock` (`stock_kr55_fold`). Irons `irons_kr55_drum`.
- Mount points: `Mount_optic` (receiver claw rail), `Mount_barrel`, `Mount_handguard`, `Mount_stock`.
- Factory mag: `mag_kr55_30`.

**km9_viper: Brannoch KM-9 Viper** (9mm compact SMG), ~0.52 m stock open, 7-9k
- Ref type: MP9 class. Polymer upper with full top rail, mag in the grip, integral folding vertical grip under the front, thin folding stock on the right, right short rail.
- Groups: `foregrip` (`grip_km9_fold`), `stock` (`stock_km9_fold`). Irons `irons_km9_flip`.
- Mount points: `Mount_optic`, `Mount_muzzle`, `Mount_foregrip`, `Mount_stock`, `Mount_rail_right`.
- Factory mag: `mag_km9_30`.

### 2.4 Bullpups

**br556_corsair: Orvenne OV-556 Corsair** (5.56 bullpup), ~0.76 m, 9-11k
- Ref type: FAMAS F1 class. Long **carry handle** over the whole receiver with the rear aperture inside and the charging lever underneath, polymer shell, folding bipod legs on the sides of the handle (static, folded), trigger guard covering the whole hand, short barrel with a grenade-launcher style ring.
- Groups: `muzzle` (`fh_br556`). Irons `irons_br556_handle` (in the handle; name `SightRear` / `SightFront` inside).
- Mount points: `Mount_optic` (top of the handle, for the `mount_br556_rail` adapter), `Mount_muzzle`, `Mount_bipod`.
- Factory mag: `mag_br556_25` (short straight steel).

**cb556_bulwark: Pellbridge PB-556 Bulwark** (5.56 bullpup), ~0.78 m, 9-11k
- Ref type: L85A2 class. Long steel box receiver with top rail, cocking handle slot on the right, large trigger guard, polymer furniture, railed handguard (`hg_cb556_rail`), AR mag behind the grip.
- Groups: `muzzle` (`fh_cb556`), `handguard` (`hg_cb556_rail`). Irons `irons_cb556_flip`.
- Mount points: `Mount_optic`, `Mount_muzzle`, `Mount_handguard`.
- Factory mag: `mag_ar_30`.

**vd54b_bittern: Zarech ZD-54B Bittern** (7.62x54R bullpup marksman rifle), ~0.90 m, 9-11k
- Ref type: OTs-03 / SVU class. The VD-54 action in a bullpup shell: long plum-black polymer body with a cheek rest, folding iron sights, large slotted muzzle brake, side dovetail for scopes.
- Groups: `muzzle` (`brake_vd54b`). Irons `irons_vd54b`.
- Mount points: `Mount_mount` (left dovetail), `Mount_muzzle`, `Mount_tactical`.
- Factory mag: `mag_vd54_10` (existing).

### 2.5 Varnhold and Zarech eastern (plum polymer / wood)

**vk556_marten: Varnhold VK-556 Marten** (5.56 assault rifle), ~0.94 m, 9-11k
- Ref type: AK-101 class. Same family as vk74_stray: stamped receiver, side dovetail, plum polymer furniture, black 5.56 straight-ish polymer mag, slant brake.
- Groups (same as vk74_stray): `dustcover`, `gastube`, `handguard` (plum `hg_vk_poly`), `muzzle` (`brake_vk556`), `pistolgrip`, `stock` (plum).
- Irons `irons_vk_tangent`. Mount points as vk74_stray.
- Factory mag: `mag_vk556_30`.

**vk74k_spur: Varnhold VK-74K Spur** (5.45 short assault rifle), ~0.82 m, 9-11k
- Ref type: AK-105 class. VK receiver with a shorter barrel and gas block, short conical brake (`brake_vk74k`), plum furniture, side-folding stock.
- Groups/mounts as the Marten. Factory mag: `mag_vk74_30`.

**vku74_cinder: Varnhold VKU-74 Cinder** (5.45 carbine), ~0.73 m, 8-10k
- Ref type: AKS-74U class. Very short barrel with a cylindrical expansion booster, hinged top cover with the rear flip sight, front sight on the gas block, short **laminated wood** handguard, skeleton side-folding stock.
- Groups: `handguard` (`hg_vku_wood`), `muzzle` (`brake_vku`), `pistolgrip` (`pg_vk_std`), `stock` (`stock_vku_fold`). Irons `irons_vku_flip`.
- Mount points: `Mount_mount` (left dovetail), `Mount_muzzle`, `Mount_handguard`, `Mount_pistolgrip`, `Mount_stock`.
- Factory mag: `mag_vk74_30`.

**vs9m_murmur: Zarech ZS-9M Murmur** (9x39 suppressed marksman rifle), ~0.89 m, 9-11k
- Ref type: VSS class. Integral fat suppressor over the whole barrel, short receiver, **wood thumbhole stock** and wood forend, tangent sight on top, side dovetail.
- Groups: `handguard` (`hg_vs9m_wood`), `stock` (`stock_vs9m_thumb`). The suppressor is part of the weapon (`Muzzle` = its end cap). Irons `irons_vk_tangent`.
- Mount points: `Mount_mount`, `Mount_handguard`, `Mount_stock`.
- Factory mag: `mag_vs9_10` (existing).

**vp9_ferret: Zarech ZP-9 Ferret** (9mm PDW), ~0.34 m without stock, 6-8k
- Ref type: PP-2000 class. One-piece polymer body with the grip and the trigger-guard **hand loop** in front, mag in the grip, top rail, threaded muzzle. Clip-on stock is a part (`stock_vp9_detach`), not baked.
- Irons `irons_vp9`. Mount points: `Mount_optic`, `Mount_muzzle`, `Mount_stock` (rear socket), `Mount_tactical`.
- Factory mag: `mag_vp9_20`.

**vs21_lynx: Zarech ZS-21 Lynx** (9x21 compact SMG), ~0.60 m stock open, 7-9k
- Ref type: SR-2M class. Short steel receiver with ribbed top cover and short rail, folding front grip, top-folding stamped stock, straight mag ahead of the trigger guard.
- Groups: `foregrip` (`grip_vs21_fold`), `stock` (`stock_vs21_fold`). Irons `irons_vs21`.
- Mount points: `Mount_optic`, `Mount_muzzle`, `Mount_foregrip`, `Mount_stock`, `Mount_tactical`.
- Factory mag: `mag_vs21_30`.

### 2.6 Shotgun and pistol

**cs12_drover: Castellan CS-12 Drover** (12ga semi-auto shotgun), ~0.89 m stock open, 9-11k
- Ref type: M1014 / M4 Super 90 class. Alloy receiver with a top rail, **ghost-ring** rear and post front, tube magazine under the barrel, collapsible stock with a pistol grip.
- Groups: `stock` (`stock_cs12_collapse`). Irons `irons_cs12_ghost`.
- Mount points: `Mount_optic`, `Mount_muzzle`, `Mount_stock`, `Mount_tactical` (barrel clamp).
- No magazine model (built-in tube).

**bg9_gallant: Valdorno VL-9 Gallant** (9mm service pistol), ~0.22 m, 5-7k
- Ref type: M9 / 92FS class. Open-top steel slide exposing the barrel, slide-mounted safety/decocker, exposed hammer, straight grip with checkered panels, squared trigger guard, short rail on the frame.
- Groups: `barrel` (`barrel_bg9_std`, the visible open-top barrel). Irons `irons_bg9` (three-dot).
- Mount points: `Mount_barrel`, `Mount_optic`, `Mount_tactical`. Moving: `Slide`. Factory mag: `mag_bg9_15`.

---

## 3. Magazines (28 items, 27 models)

Size = L × W × H metres, `Mount` = feed lips centre. **No model:** `mag_cs12_tube` (built-in tube).

| Well | id | Shape | Size | Material | Tris |
|---|---|---|---|---|---|
| hn762 | mag_hn762_10 | short straight 7.62 steel box | 0.07×0.028×0.10 | steel, black | 600 |
| hn762 | mag_hn762_20 | straight 7.62 steel box | 0.07×0.028×0.18 | steel, black | 700 |
| hn65 | mag_hn65_10 | as hn762_10 with `6.5` stamp | 0.07×0.028×0.10 | steel | 600 |
| hn65 | mag_hn65_20 | as hn762_20 with `6.5` stamp | 0.07×0.028×0.18 | steel | 700 |
| dk762 | mag_dk762_10 | short polymer 7.62, ribbed sides | 0.07×0.028×0.10 | polymer | 600 |
| dk762 | mag_dk762_20 | slight curve polymer 7.62 | 0.07×0.028×0.18 | polymer | 700 |
| dg55 | mag_dg55_30 | curved smoky translucent, side lugs | 0.07×0.027×0.22 | translucent polymer | 900 |
| dg55 | mag_dg55_100 | twin round drum (2×Ø0.11) with central feed tower | 0.13×0.12×0.20 | translucent polymer | 2k |
| stanag | mag_ar300_20 | AR 20-round + `.300` colour band | 0.065×0.025×0.13 | aluminium/polymer | 600 |
| stanag | mag_ar300_30 | AR 30-round + `.300` colour band | 0.065×0.025×0.20 | polymer | 700 |
| kr55 | mag_kr55_20 | short translucent with clip studs | 0.065×0.026×0.14 | translucent polymer | 700 |
| kr55 | mag_kr55_30 | curved translucent with clip studs | 0.065×0.026×0.21 | translucent polymer | 800 |
| br556 | mag_br556_25 | short straight steel | 0.065×0.025×0.15 | steel | 600 |
| vk | mag_vk556_30 | AK-style shallow curve, 5.56 | 0.07×0.028×0.22 | black polymer | 800 |
| dk46 | mag_dk46_20 | slim stick, flush with the grip | 0.035×0.022×0.11 | polymer | 500 |
| dk46 | mag_dk46_30 | slim stick, short extension | 0.035×0.022×0.15 | polymer | 500 |
| dk46 | mag_dk46_40 | slim stick, long extension | 0.035×0.022×0.20 | polymer | 600 |
| vp9 | mag_vp9_20 | short double stack | 0.035×0.024×0.13 | polymer | 500 |
| vp9 | mag_vp9_44 | long stick | 0.035×0.024×0.27 | polymer | 700 |
| km9 | mag_km9_15 | short double stack | 0.035×0.024×0.11 | polymer | 500 |
| km9 | mag_km9_30 | long, flush to the grip front | 0.035×0.024×0.22 | polymer | 600 |
| vs21 | mag_vs21_20 | straight steel | 0.04×0.025×0.14 | steel | 600 |
| vs21 | mag_vs21_30 | longer straight steel | 0.04×0.025×0.20 | steel | 600 |
| bg9 | mag_bg9_15 | steel double stack, flat polymer base | 0.035×0.023×0.12 | steel | 500 |
| bg9 | mag_bg9_20 | as 15 + extension sleeve | 0.035×0.023×0.16 | steel + polymer | 600 |
| dp45 | mag_dp45_12 | polymer-coated double stack | 0.037×0.025×0.12 | polymer | 500 |
| dp45 | mag_dp45_16 | as 12 + extension | 0.037×0.025×0.16 | polymer | 600 |

---

## 4. Weapon parts (115)

Columns as batch 2: **Asset** `Mods` = own part model; `baked` = factory-only, modelled inside its weapon; `baked + Mods` = baked and also exported from the same file. Optics imply `EyeRear`/`EyeFront` + `Lens`.

### 4.1 Upper receivers (3)
| id | Shape | Points | Tris | Asset |
|---|---|---|---|---|
| upper_dk556_std | DK-556 piston upper: flat-top rail, forward assist, port cover, barrel nut | `Mount_barrel`, `Mount_handguard`, `Mount_charging` | 1.5k | baked + Mods |
| upper_dk556_ambi | as std + left-side bolt release paddle and ambi port cover | same | 1.6k | Mods |
| upper_dk762_std | larger DK-762 upper | same | 1.8k | baked + Mods |

### 4.2 Optics, magnifier, mounts (8)
| id | Name | Shape | Points | Tris | Asset |
|---|---|---|---|---|---|
| optic_holo_beacon | Halveen Beacon extended holo | long box holo, big square window with hood, battery cap at the side, QD base | Eye*, `Mount_magnifier` | 1.4k | Mods |
| optic_prism_quad | Veyrin Quadrant 4x prism | rounded prism body, big objective, rubber eyecup, rail on top | Eye*, `Mount_piggyback` | 2k | Mods |
| magnifier_3x | Ostrin Tripler 3x flip magnifier | short tube on a flip-to-side mount, the lever on the left | Eye*, Lens ×2 | 1.2k | Mods |
| optic_dg55_handle | DG-55 3x carry-handle sight | carry handle with an integral 3x sight in its rear | Eye*, `Mount_piggyback` | 1.5k | baked + Mods |
| mount_dg55_rail | DG-55 railed carry handle | carry handle with a flat top rail | `Mount_optic` | 900 | Mods |
| mount_br556_rail | Corsair handle rail | short rail that clamps on the OV-556 handle | `Mount_optic` | 500 | Mods |

### 4.3 Barrels (23)
All barrels: `Muzzle` point; threaded ones `Mount_muzzle`. Factory barrels are baked + Mods; alternatives are Mods only.
| id | Length | Notes | Asset |
|---|---|---|---|
| barrel_hn556_14 / _10 | 14" / 10" | with gas block | baked+Mods / Mods |
| barrel_hn762_16 / _13 / _20 | 16 / 13 / 20" | heavier profile | baked+Mods / Mods / Mods |
| barrel_hn65_20 / _16 | 20 / 16" | fluted | baked+Mods / Mods |
| barrel_dk556_11 / _14 / _10 | 11 / 14.5 / 10.4" | piston gas block | baked+Mods / Mods / Mods |
| barrel_dk762_16 / _20 | 16.5 / 20" | heavy | baked+Mods / Mods |
| barrel_dg55_18 / _12 | 18.9 / 12.5" | — | baked+Mods / Mods |
| barrel_kx556_11 / _55 | 11.5 / 5.5" | stub = the Rattler-style short kit | baked+Mods / Mods |
| barrel_kx300_9 / _55 | 9 / 5.5" | — | baked+Mods / Mods |
| barrel_kr55_20 / _9 | 20.8 / 9" | bipod lugs on the long one | baked+Mods / Mods |
| barrel_bg9_std / _thread | pistol | thread = stub with threads | baked+Mods / Mods |
| barrel_dp45_std / _thread | pistol | as above | baked+Mods / Mods |

### 4.4 Muzzle devices (17)
| id | Shape | Size | Tris | Asset |
|---|---|---|---|---|
| fh_hn556, fh_hn762 | slotted bird-cage, hn762 wider | 0.06×Ø0.022 / Ø0.026 | 400 | baked + Mods |
| fh_dk556, fh_dk762 | 4-prong closed, dk762 wider | 0.055 | 400 | baked + Mods |
| fh_dg55 | open 4-prong | 0.06 | 400 | baked + Mods |
| fh_kx556, fh_kx300 | slim 3-slot | 0.05 | 400 | baked + Mods |
| fh_kr55 | bird-cage with a grenade ring | 0.07 | 500 | baked + Mods |
| fh_br556 | short slotted | 0.05 | 400 | baked |
| fh_cb556 | short bird-cage | 0.05 | 400 | baked |
| brake_vk556, brake_vk74k | slant brake; vk74k shorter conical | 0.08 / 0.06 | 500 | baked + Mods |
| brake_vku | cylindrical booster with cone | 0.09×Ø0.034 | 500 | baked |
| brake_vd54b | big slotted box brake | 0.10 | 600 | baked |
| fh_556_prong | Tolvane Fork 3-prong | 0.06 | 400 | Mods |
| brake_556_qd | Tolvane Latch QD brake: 3 side ports + a collar | 0.06, `Mount_muzzle` | 500 | Mods |
| supp_46 | Brackwater Gnat: slim short can | 0.14×Ø0.03 | 600 | Mods |
| supp_300 | Mutewell Lull: long fat can, flat front cap | 0.20×Ø0.04 | 700 | Mods |

### 4.5 Handguards (16)
| id | Shape | Child points | Asset |
|---|---|---|---|
| hg_dk556_quad | quad rail, 9" | `Mount_rail_bottom/left/right` | baked + Mods |
| hg_dk556_lock | slotted 14", top rail | `Mount_rail_top`, `Mount_mlok_*` | Mods |
| hg_dk762_lock | slotted 15", top rail | same | baked + Mods |
| hg_dg55_std | vented polymer, bipod socket | `Mount_bipod` | baked + Mods |
| hg_dg55_k | short vented (K kit) | — | Mods |
| hg_dg55_rail | Strake quad rail for the DG-55 | `Mount_rail_*` | Mods |
| hg_kx_std | slotted 11" | `Mount_mlok_*` | baked + Mods |
| hg_kx_slim | slim short 6" (Rattler-style kit) | `Mount_mlok_bottom` | Mods |
| hg_kr55_std | ribbed polymer | — | baked + Mods |
| hg_kr55_rail | Strake quad rail, short | `Mount_rail_*` | Mods |
| hg_cb556_rail | railed tube | `Mount_rail_*` | baked + Mods |
| hg_cb556_lock | Strake Lattice slotted tube | `Mount_mlok_*` | Mods |
| hg_vk_chassis | Strake Keel full-length VK chassis with top rail | `Mount_rail_top`, `Mount_mlok_*` | Mods |
| hg_vku_wood | short laminated wood | — | baked |
| hg_vku_rail | Strake quad rail, short | `Mount_rail_*` | Mods |
| hg_vs9m_wood | wood forend around the can | — | baked |

### 4.6 Rail segment (1)
| rail_seg_9 | Strake Notch 9-slot twin rail: main rail + small side rail at 45° | `Mount_rail`, `Mount_rail_aux` | 500 | Mods |

### 4.7 Iron sights (14): all baked
irons_hn_flip, irons_kx_flip, irons_kr55_drum, irons_br556_handle, irons_cb556_flip, irons_vku_flip, irons_vd54b, irons_dk46_flip, irons_vp9, irons_km9_flip, irons_vs21, irons_cs12_ghost, irons_bg9, irons_dp45. See each weapon.

### 4.8 Charging handles and grips (7)
| id | Shape | Tris | Asset |
|---|---|---|---|
| ch_kx_std | KX rear T-handle | 300 | baked + Mods |
| ch_kx_ambi | KX handle with latches on both sides | 400 | Mods |
| ch_ar_wing | Tolvane Wingspan: AR T-handle with a long left latch | 400 | Mods |
| pg_hn_std | BX tan grip, straight back strap | 600 | baked + Mods |
| pg_kx_std | KX reduced-angle grip | 600 | baked + Mods |
| pg_ar_battle | Halvik Brawl: AR grip with a trigger-guard ledge in one piece | 700 | Mods |
| pg_ar_low | Halvik Lowline: vertical-angle AR grip | 600 | Mods |

### 4.9 Stocks (16)
| id | Shape | Asset |
|---|---|---|
| stock_hn_fold | BX side-folding telescoping polymer, cheek riser | baked + Mods |
| stock_hn_ssr | BX precision: adjustable cheek and butt with knobs | baked + Mods |
| stock_dk_slim | slim polymer buttstock on a tube | baked + Mods |
| stock_dk_adjust | DK-762 adjustable: cheek + LOP knobs, FDE | baked + Mods |
| stock_dg55_fold | skeletal side folder | baked + Mods |
| stock_kx_fold | KX folding telescoping | baked + Mods |
| stock_kx_mini | KX minimalist folding (two rods + plate) | Mods |
| stock_kr55_fold | KR-55 side folder, skeleton with solid butt | baked + Mods |
| stock_vku_fold | VKU skeleton side folder | baked |
| stock_vs9m_thumb | wood thumbhole | baked |
| stock_dk46_retract | two-rod retractable | baked |
| stock_vp9_detach | clip-on polymer stock | Mods |
| stock_km9_fold | thin side folder | baked |
| stock_vs21_fold | stamped top folder | baked |
| stock_cs12_collapse | collapsible on a tube with a pistol grip | baked + Mods |
| stock_cs12_fixed | fixed pistol-grip stock | Mods |

### 4.10 Foregrips (6)
| id | Shape | Asset |
|---|---|---|
| grip_dk46_fold / grip_km9_fold / grip_vs21_fold | integral folding front grips | baked |
| grip_fold | Halvik Hinge: folding vertical grip | Mods |
| grip_squad | Corrowind Squad: ribbed medium vertical grip | Mods |
| grip_ledge | Halvik Ledge: low finger stop | Mods |

### 4.11 Tactical and switch (4)
| id | Shape | Points | Tris | Asset |
|---|---|---|---|---|
| tac_ir_box | Corvane Nightline: box laser with visible and IR windows, side buttons | `Laser`, `IR`, `Mount_switch` | 900 | Mods |
| tac_ir_pointer | Corvane Shade: small IR pointer | `Laser`, `Mount_switch` | 500 | Mods |
| tac_light_long | Lumivane Floodline: long-body light, big head | `Light`, `Mount_switch` | 700 | Mods |
| sw_pressure | Lumivane Tap: flat rail pad with a short coiled cable | — | 400 | Mods |

---

## 5. Priority and runs (3-4 guns per run, then parts)

Each gun run includes its baked factory parts (and exports for "baked + Mods") and the factory mag as `Magazine`. Spare mags and alternatives come after.

| Run | Items |
|---|---|
| R1 Varnhold VK family | vk556_marten, vk74k_spur, vku74_cinder, vs9m_murmur |
| R2 Brevaux | hn556_lance, hn762_halberd, hn65_pike |
| R3 Draxen Werk | dk556_osprey (+ upper_dk556_std), dk762_gyr (+ upper_dk762_std), dk46_wasp |
| R4 Kessmark rifles | kx556_vigil, kx300_vigil, kr55_tannen |
| R5 Bullpups | br556_corsair, cb556_bulwark, vd54b_bittern |
| R6 Compact | dg55_harrier, km9_viper, vp9_ferret, vs21_lynx |
| R7 Shotgun and pistols | cs12_drover, bg9_gallant, dp45_rampart |
| R8 Optics | optic_holo_beacon, optic_prism_quad, magnifier_3x, mount_dg55_rail, mount_br556_rail |
| R9 Tactical + grips | tac_ir_box, tac_ir_pointer, tac_light_long, sw_pressure, grip_fold, grip_squad, grip_ledge |
| R10 Muzzle | fh_556_prong, brake_556_qd, supp_46, supp_300 |
| R11 AR furniture | upper_dk556_ambi, ch_kx_ambi, ch_ar_wing, pg_ar_battle, pg_ar_low, rail_seg_9 |
| R12 Handguards | hg_dk556_lock, hg_dg55_k, hg_dg55_rail, hg_kx_slim, hg_kr55_rail |
| R13 Handguards 2 + stocks | hg_cb556_lock, hg_vk_chassis, hg_vku_rail, stock_kx_mini, stock_vp9_detach, stock_cs12_fixed |
| R14 Alt barrels 1 | barrel_hn556_10, barrel_hn762_13, barrel_hn762_20, barrel_hn65_16, barrel_dk556_14, barrel_dk556_10 |
| R15 Alt barrels 2 | barrel_dk762_20, barrel_dg55_12, barrel_kx556_55, barrel_kx300_55, barrel_kr55_9, barrel_bg9_thread, barrel_dp45_thread |
| R16-R19 Mags | the 27 magazine models of §3, ~7 per run, rifle mags first |

Check after each run: rig.json bbox matches the export, every point in the entry exists, tris within budget, mesh names exact, roll marks are our brands only, preview PNG for review.

---

## 6. Engineering notes (not for Codex)

1. **Caliber swaps are variant guns, not parts.** Caliber is a weapon-level constant read by client and server (ammo fit, mag fit, ballistics, sounds). A "caliber kit" part would have to change it at runtime everywhere, so the swaps from the reference (MCX 5.56/.300, Mk20 7.62/6.5) are separate guns sharing one platform: KX-556/KX-300 and BX-762/BX-65 share furniture (stock, grip, handguard, charging, rails) but not barrels or mags. The .300 and 6.5 barrels take .308-threaded cans. If a real in-raid caliber swap is wanted later, it needs a `caliber` field on the barrel part and the aggregate to override `stats.caliber`.
2. **Upper receivers:** DK guns use an `upper` root slot; barrel, handguard and charging are child slots of the upper part (`upper/barrel` etc.). `WeaponArt` must pass `Mount_upper` through and `GunModel` must handle the nested paths for groups (`upper/handguard`). Until the art lands, GunModel uses the generic carbine stand-in.
3. **Magnifier:** `WeaponMods.aggregate` switches handling `magnification`/`adsFov` to the magnifier when the main optic is 1x; the reticle stays the optic's. `Optics` / `Viewmodel` still pick `mainOptic` only, so the scope view does not yet render the magnifier's lens. Client follow-up.
4. **IR:** `handling.ir` is set by IR devices (tac_ir_box, tac_ir_pointer). The beam should render only through NVGs: client follow-up (no beam renders yet).
5. **Burst fire is not supported** (`fireModes` are semi/auto/bolt/pump). The OV-556 is auto + semi at 1000 rpm; the DG-55 and KR-55 are auto + semi.
6. **Loot dilution:** the crate table gets 102 new parts and 8 guns. Watch the crate's gun/part share in playtests.
7. `WeaponArt.LOOKS` has `Tan` and `Olive` but no `Plum`: add a `Plum` look (about `#4a2c2c`, plastic) for the `_Plum` suffix, or the Varnhold furniture falls back to the default look when PBR maps are missing.
8. Stand-ins: vk556_marten and vk74k_spur use the VK builder, bg9/dp45 the handgun builder; the rest use the generic fallback until art lands.

### 6.1 Reference type → our gun
| Reference type | Ours |
|---|---|
| AK-74M | vk74_stray (existing) |
| AK-103 | vk47_bastion (existing) |
| AK-101 | vk556_marten |
| AK-105 (+ chassis kit) | vk74k_spur (+ hg_vk_chassis) |
| AKS-74UN | vku74_cinder |
| AUG A3 | dg556_falke (existing) |
| AS Val / VSS | vs9_hush (existing) / vs9m_murmur |
| M4A1 / Mk18 / Mk12 | ar556_sentry + barrels (existing) |
| HK416 type | dk556_osprey |
| G28 | dk762_gyr |
| G36 / G36K | dg55_harrier (+ barrel_dg55_12, hg_dg55_k) |
| SCAR-L / SCAR-H | hn556_lance / hn762_halberd |
| Mk20 6.5 | hn65_pike |
| MCX 5.56 / .300 (Rattler kit) | kx556_vigil / kx300_vigil (+ 5.5" barrels, hg_kx_slim, stock_kx_mini) |
| SG 550 / 553 | kr55_tannen (+ barrel_kr55_9, hg_kr55_rail) |
| FAMAS | br556_corsair |
| L85A2 | cb556_bulwark |
| OTs-03 | vd54b_bittern |
| SVDS / M110 / M24 | vd54_steppe / sr308_longrun / hn308_vantage (existing) |
| MP5 / UMP / P90 | t9_hornet / k45_bramble / pdw57_gale (existing) |
| MP7 | dk46_wasp |
| MP9 | km9_viper |
| PP-2000 | vp9_ferret |
| SR-2M | vs21_lynx |
| M1014 | cs12_drover |
| M9 | bg9_gallant |
| USP .45 | dp45_rampart |
| PKM | vp54_thresher (existing) |
