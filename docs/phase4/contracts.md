# Phase 4 contracts: gunplay and weapons

Goal (PLAN.md §6, §11, §13 Phase 4 and the Phase 4 rows of §13a): shooting feels good and mods visibly change handling. Six original weapons, a mod system with a modding panel, ADS through real optics, recoil, sway, ergonomics, lean/crouch/prone, bullet drop and travel time with lag compensation, weapon durability, malfunctions and heat, 3D gun audio with falloff and occlusion. All names and content original. First person only, R15 avatars.

Art (gun meshes) is made separately by the art pipeline and lands later as Roblox models under `ReplicatedStorage.Assets.Weapons.<itemId>` and `ReplicatedStorage.Assets.Mods.<modId>`. Code must work without them (procedural fallback models) and pick them up automatically when present.

Out of scope for this PR (Phase 4b): grenades, NVG/thermal, headsets, voice lines.

Types already added by the lead in `src/shared/Types.luau`: `FireMode`, `ModSlot`, `Malfunction`, `Reticle`, `Stance`, `ModDef`, `Handling`, `ItemDef.modSlot`, `ItemInstance.mods/fireMode/malfunction/heat` (weapon `durability` is 0-100, nil = 100). Remotes added in `src/shared/Remotes.luau`: `ShotFired` (new payload), `BulletImpact`, `SetFireMode`, `FixMalfunction`, `Stance`, `AttachMod`, `DetachMod`. Do not edit those two files; ask the lead.

Units: studs; 1 stud = 0.28 m. Velocities in studs/s. Bullet gravity `Projectile.GRAVITY = 35` studs/s² (≈ 9.8 m/s²).

## Ownership

| Owner | Files |
|---|---|
| **Data agent** (pure, Lune-tested) | `src/shared/Weapons.luau` (edit), new `WeaponMods.luau`, `Projectile.luau`, `WeaponCondition.luau`, `Recoil.luau`, `Stance.luau`; append to `Ammo.luau`, `Items.luau`, `LootTables.luau`, `AILoadouts.luau`, `Perception.luau` (only the LOUDNESS table), `Weight.luau` (mods count toward weight); specs in `tests/`. |
| **Server agent** | `src/raid/server/Combat.luau`, `Movement.luau`, new `HitboxHistory.luau`, `AI/NpcCombat.luau` (switch to the new shot path), new `src/server/ModOps.luau`, `src/server/ProfileView.luau` (serialize mods etc.), `src/server/Inventory.luau` (only if needed for mods), ProximityPrompt key change to F in `Locks.luau` and `WorldContainers.luau` (one line each). |
| **Client agent** | `src/raid/client/WeaponController.luau`, new `src/raid/client/Viewmodel.luau`, `Optics.luau`, `Audio.luau`, `Stance.luau` (client camera side, name it `StanceController.luau`), `StatusHud.luau`, `main.client.luau` (keybinds + remote hookups); `src/client/InventoryScreen.luau`, new `src/client/ModPanel.luau`, `src/client/ItemInfo.luau`; new `src/shared/SoundBank.luau`. |
| **Lead** | `Types.luau`, `Remotes.luau`, `main.server.luau` wiring (raid + hideout), `tests/run.luau` merge, PLAN.md, review. |

Shared-file rule: only **append** to `Items.luau`, `Ammo.luau`, `LootTables.luau`; never reorder or reformat existing entries.

## Pure module APIs (Data agent implements; others code against exactly this)

### Weapons.luau (edit existing `WeaponStats`; keep every existing field)
New fields on every weapon:
```luau
ergonomics: number,        -- 0-100 base
recoilHorizontal: number,  -- degrees; existing `recoil` stays the vertical kick
adsTime: number,           -- seconds hip -> aimed at base ergonomics
adsFov: number,            -- camera FOV aiming over iron sights
fireModes: { Types.FireMode }, -- selectable modes, first is default. Bolt/pump guns: { "bolt" } / { "pump" }
modSlots: { Types.ModSlot },
durabilityPerShot: number, -- durability points lost per shot at normal heat (0-100 scale)
heatPerShot: number,       -- 0-1 heat added per shot; cools at WeaponCondition.COOL_RATE per second
```
`fireMode` field stays for compatibility (= fireModes[1] mapped to "semi"/"auto"). Add three weapons: `k45_bramble` (SMG, caliber "45acp", 650 rpm, semi/auto, 25-rd `mag_k45_25`), `sr308_longrun` (DMR, caliber "308", semi, 10-rd `mag_sr308_10` and 20-rd `mag_sr308_20`), `b338_ridge` (bolt sniper, caliber "338", `pumpTime` = bolt cycle ~1.1 s, 5-rd `mag_b338_5`). `Weapons.get(id)` and `Weapons.secondsPerShot(stats)` keep working.

### WeaponMods.luau
```luau
WeaponMods.get(id: string): Types.ModDef?
WeaponMods.all(): { Types.ModDef }
WeaponMods.canAttach(weaponId: string, modId: string, current: { [string]: string }): (boolean, string?) -- current = slot -> modId; false + reason if wrong weapon, slot not on weapon, or slot taken
WeaponMods.aggregate(weaponId: string, modIds: { string }): Types.Handling -- base stats + every mod; weight = Items weight of weapon + mods; ergonomics clamped 0-100; adsTime scales by (1 - (ergonomics-50)/200) after mod fractions; adsFov = optic's adsFov or weapon adsFov
WeaponMods.modIdsOf(weapon: Types.ItemInstance): { string } -- defIds of installed mods
```
About 16 mods with original names, for example: red dot `optic_rd_pip`, holo `optic_holo_box`, 2× prism `optic_2x_prism`, 4× scope `optic_4x_tube`, 8× scope `optic_8x_long` (DMR/sniper only), suppressors per caliber group (`supp_556`, `supp_9_45`, `supp_308`), compensator `comp_556`, flash hider, vertical grip, angled grip, light stock, heavy stock, handguard rail extension, tactical light `tac_light`, laser `tac_laser`. Every mod also gets an `Items.luau` entry (category "Mod", `modSlot`).

### Projectile.luau
```luau
export type Shot = { position: Vector3, velocity: Vector3, time: number, drag: number } -- uses Vector3 (works in Lune via vector lib? if not, use a tiny Vec3 type like Perception does and document)
Projectile.GRAVITY: number -- 35
Projectile.step(shot: Shot, dt: number): (Vector3, Vector3) -- returns segment start, end; advances shot in place (gravity down -Y, velocity *= exp(-drag*dt))
Projectile.dropAt(speed: number, distance: number, drag: number): number -- studs of drop at a flat distance (for zeroing and tests)
Projectile.segmentHitsBox(a: Vector3, b: Vector3, boxCFrame: CFrame-like, halfSize: Vector3): number? -- slab test; returns t in [0,1] of first hit or nil
```
If `Vector3`/`CFrame` aren't available under Lune, define plain `{x,y,z}` types and conversion helpers; the server converts. Ammo gets `drag: number?` (default 0.08; heavy rounds lower).

### WeaponCondition.luau
```luau
WeaponCondition.COOL_RATE: number
WeaponCondition.afterShot(stats, durability: number, heat: number, ammoId: string): (durability, heat)
WeaponCondition.cool(heat: number, dt: number): number
WeaponCondition.malfunctionChance(durability: number, heat: number, magCount: number?): number -- ~0 above 85 durability and low heat; rises steeply below 60 or above 0.8 heat
WeaponCondition.rollMalfunction(chance: number, roll: number): Types.Malfunction? -- misfeed common, jam rare
WeaponCondition.fixTime(kind: Types.Malfunction, ergonomics: number): number -- misfeed ~0.9 s, jam ~2.6 s, faster with ergonomics
WeaponCondition.heatFireRateMultiplier(heat: number): number -- 1 normally, down to ~0.85 when overheated
WeaponCondition.heatSpreadMultiplier(heat: number): number
```

### Recoil.luau
```luau
Recoil.kick(handling: Types.Handling, shotIndex: number, roll: number): (number, number) -- (pitchDeg, yawDeg) for this shot; first shots of a burst kick less, then a pattern climbs, yaw drifts within ±recoilHorizontal
Recoil.recoverRate(handling): number -- deg/s the kick settles back
Recoil.swayAmplitude(handling, armStamina: number, injury: number, aiming: boolean, stance: Types.Stance): number -- degrees
Recoil.adsTime(handling, armInjured: boolean): number
Recoil.spread(statsSpread: number, handling, aiming: boolean, moving: boolean, stance: Types.Stance, heat: number): number -- degrees of random cone the server applies
```

### Stance.luau
```luau
Stance.SPEED: { [Types.Stance]: number } -- multipliers on walk speed (crouch 0.55, prone 0.2)
Stance.CAMERA_OFFSET: { [Types.Stance]: number } -- studs down from standing eye height
Stance.LEAN_DEGREES: number -- 18
Stance.LEAN_OFFSET: number -- studs of sideways head offset at full lean
Stance.canChange(from: Types.Stance, to: Types.Stance, sprinting: boolean, legsBroken: boolean): boolean
Stance.transitionTime(from, to): number
Stance.noiseKind(stance, sprinting: boolean): string? -- Perception.LOUDNESS key for a footstep, nil = silent (prone crawl is very quiet)
Stance.canSprint(stance): boolean
Stance.canLean(stance): boolean
```

## Network payloads

`ShotFired` (server → all): one table per round (per pellet for shotguns, batched in one event is fine):
```luau
type ShotInfo = { shooter: number (UserId, 0 = AI), weaponId: string, ammoId: string, origin: Vector3, velocity: Vector3, drag: number, suppressed: boolean, tracer: boolean, id: number }
```
Clients simulate the tracer with `Projectile.step` and play the gunshot via `Audio`. `BulletImpact` (server → all): `(position, normal, materialName, hitCharacter)` for impact effects and sounds.

`WeaponState` (server → owner) gains: `weaponId`, `fireMode`, `fireModes`, `malfunction` (nil or kind), `durability` (rounded), `heat` (0-1 rounded to 0.05), `mods` (`{ [ModSlot]: modDefId }`), `handling: Types.Handling`. Existing fields stay.

`Movement` state (server → owner) gains `stance: Types.Stance`, `lean: number`.

Client → server: `Fire(origin, direction)` unchanged; `SetFireMode(mode)`; `FixMalfunction()`; `Stance(stance, lean)` (lean in {-1, 0, 1}). Functions `AttachMod(modUid, fromId, weaponUid, slot) -> (ok, msg?)`, `DetachMod(weaponUid, slot, toId, x?, y?, rotated?) -> (ok, msg?)` (allowed in hideout stash and in raid; not while that weapon is firing/reloading).

## Server behaviour (Server agent)

- **Shots become projectiles.** On a valid Fire: apply spread from `Recoil.spread`, muzzle velocity = ammo velocity × handling.velocity. Queue a projectile; a Heartbeat loop steps all live projectiles (`Projectile.step`), raycasting each segment against the world (exclude shooter) and against **rewound player hitboxes** (`HitboxHistory`). Max flight 3 s or `stats.range`. On hit: same RaidHealth / Npc hit calls as today, then `BulletImpact`. Keep a public `Combat.fireRound(shooterId, origin, direction, ammoId, stats, handling?, params, attacker)` that NpcCombat uses (NPC shots go through the same projectile path; drop the old `traceShot` or make it call `fireRound`).
- **HitboxHistory**: every 1/20 s record each living player's hitbox part CFrames+sizes (R15 parts) for the last 1 s. `HitboxHistory.at(player, time)` interpolates. Rewind amount = clamp(`shooter:GetNetworkPing()`, 0, 0.25) for player shooters (0 for AI). Hits on players are tested with `Projectile.segmentHitsBox` against the rewound boxes; the live raycast handles the world and NPCs. Document how you avoid double hits.
- **Condition**: each shot runs `WeaponCondition.afterShot`; heat cools on Heartbeat for equipped weapons; a malfunction stops firing until `FixMalfunction` (timed with `ActionProgress`, cancelable by moving to another action); fire rate × `heatFireRateMultiplier`.
- **Fire modes**: `SetFireMode` validated against `fireModes`; server rejects auto-rate fire in semi (min interval for semi = max(secondsPerShot, 0.07)); bolt/pump use `pumpTime`.
- **Mods**: `ModOps` validates with `WeaponMods.canAttach`, moves items between grid and `weapon.mods`, pushes inventory; weapon handling = `WeaponMods.aggregate(weaponId, modIdsOf(weapon))` used for spread, velocity, loudness (`Noise.emit(origin, if suppressed then "suppressed" else "gunshot", ...)`). Equipped-weapon visual on the character (`updateVisual`) should show mod parts if Assets exist (else skip).
- **Stance**: `Movement` accepts `Stance(stance, lean)`, validates with `Stance.canChange` (legs broken → no stand-up sprint, etc.), applies after `transitionTime`, sets walk speed multipliers, footstep noise via `Stance.noiseKind`, and poses the character on the server so hitboxes match for everyone: crouch = lower HipHeight + bend via `Motor6D.C0` of hips/knees (R15 `LowerTorso.Root`, `UpperTorso.Waist`, `*UpperLeg.*Hip`, `*LowerLeg.*Knee`), prone = root rotated flat and HipHeight low, lean = Waist C0 roll ±`Stance.LEAN_DEGREES`. Restore on stand/respawn. NPCs ignore stance for now.
- **Prompts**: set `KeyboardKeyCode = Enum.KeyCode.F` on every ProximityPrompt you create (E becomes lean right).

## Client behaviour (Client agent)

- **Viewmodel**: if `ReplicatedStorage.Assets.Weapons[itemId]` exists, clone it (Model, PrimaryPart `Handle`, Attachments `Muzzle`, `AimPoint`, `RightGrip`, `LeftGrip`, mount attachments `Mount_<slot>`), and clone mods from `Assets.Mods[modId]` onto their mounts (mod model's `Mount` attachment aligns to the weapon's `Mount_<slot>`). Otherwise build a **clearly better procedural fallback** per weapon (several shaped parts, cylinders for barrels, wedge parts for stocks, dark metal/polymer colors) plus simple fallback mod shapes so mods are visible. Show the local player's R15 arms in first person (arms only, no full body) holding the gun if feasible; otherwise simple sleeve+glove parts.
- **ADS**: hold right mouse; blend over `Recoil.adsTime(handling, armInjured)`; align `AimPoint` (or the optic's `AimPoint`) to the camera center; FOV → `handling.adsFov`. Optics: red dot/holo draw a reticle (SurfaceGui/BillboardGui-free approach: a small `Frame` ScreenGui reticle at screen center while ADS through that optic is fine); magnified optics use a scope overlay (black vignette with a round sight picture) and FOV from `adsFov`; mouse sensitivity scales with FOV.
- **Recoil and sway**: per shot `Recoil.kick`, applied as a delta to the camera like Phase 2 (no runaway accumulation), settle back at `recoverRate`; visual viewmodel kick; sway from mouse movement, walking bob, breathing, `Recoil.swayAmplitude` (arm stamina, injuries, stance).
- **Keys**: Q/E lean (hold), C crouch toggle, Z prone toggle, B cycle fire mode, V fix malfunction, Alt+T optional. Send `Stance` intents; the camera follows the server-confirmed stance smoothly (`Movement` payload) with local prediction.
- **Audio** (`Audio.luau` + `SoundBank.luau`): gunshot per weapon with near/mid/far variants by distance (≥ 3 tiers), suppressed variants, indoor vs outdoor tail (ceiling raycast above the listener and the shooter), occlusion (raycast listener → source; if blocked, muffle with an `EqualizerSoundEffect` and lower volume), distance falloff via `RollOffMode.InverseTapered`, bullet cracks/whizzes when a ShotFired path passes within 6 studs, impacts by material, footsteps by `Humanoid.FloorMaterial` and stance for all characters (replace default Roblox footsteps: disable `RbxCharacterSounds` running sound or set its volume 0), mag out/in, bolt, dry fire, malfunction clicks. `SoundBank` maps keys to sound ids; fill with **Roblox built-in `rbxasset://sounds/...` files where they exist** and leave clearly marked empty strings for sounds that need uploading later; `Audio` must skip empty ids without errors.
- **Mods UI**: in `InventoryScreen`, a weapon's context action "Modify" (and double-click) opens `ModPanel`: weapon picture/name, each `modSlot` as a drop slot showing the installed mod, drag a mod item from any grid onto a slot to call `AttachMod`, drag a mod out (or right-click → Remove) to call `DetachMod` into the first free place, and a handling table (Recoil, Ergonomics, ADS time, Weight, Loudness, Velocity) with the delta vs base in green/red. Works in hideout and raid.
- **HUD**: fire mode flashes briefly on switch; malfunction shows "MISFEED — press V" / "JAM — press V"; no live ammo counter (unchanged design).
- **ItemInfo**: weapons show durability, fire modes and handling; mods show their stat changes and which weapons they fit.

## Tests and checks

- Data agent: specs for every new pure module and the new data (every weapon has all fields, every mod has an Items entry and fits only existing weapons, mags/ammo calibers line up, drop numbers sane: 5.56 FMJ drops < 3 studs at 300 studs, .338 travel time to 1000 studs < 0.9 s, malfunction chance ~0 at 100 durability).
- Everyone: `stylua` twice, `lune run tests/run.luau`, `rojo build raid.project.json` and `hideout.project.json` must pass. Selene and luau-lsp run in CI only; write strict, typed code (annotate table literals and sort comparators; avoid `table.insert` on union-typed arrays; cast with `::` where needed).
- Commit on your own branch with clear messages. Report: files changed, any change you need in a file you don't own (exact), anything stubbed.
