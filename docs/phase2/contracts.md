# Phase 2 contracts (shared by all parallel work)

Read `docs/phase2/health-ballistics-spec.md` for the pure Health and Ballistics modules (being written separately; code against that API exactly — `Health.applyHit`, `Health.tick`, `Health.useMed`, `Health.eat`, `Health.snapshot`, `Health.moveSpeedMultiplier`, `Health.canSprint`, `Health.swayMultiplier`, `Health.partFromHitbox`, `Ballistics.resolve`, `Ballistics.toHitInfo`). Do not create or edit `src/shared/Health.luau` or `src/shared/Ballistics.luau` — if you need them to compile locally, assume they exist with that API.

Already in place (do not restructure, only extend where your ownership says so):
- `src/shared/Types.luau`: `ItemInstance.rounds/mag/chambered/durability/resource`, `ArmorDef`, `MedDef`, `BodyPart`, `EquipSlot` = primary | holster | helmet | armor | rig | backpack.
- `src/shared/Ammo.luau`: per-round ballistic stats keyed by ammo item id.
- `src/shared/Items.luau`: ammo per caliber, magazines (`capacity`, `caliber`), armor/helmets (`armor`), rigs, meds (`med`, `useTime`), food/drink (`energy`, `hydration`, `useTime`).
- `src/shared/Remotes.luau`: every Phase 2 remote is already declared. Don't add new ones without saying so in your report.
- `src/server/Inventory.luau`: 6 equip slots, `rig` grid, `Inventory.carriedGrids`, `findOnPlayer(data, uid)`, `removeFromPlayer(data, uid)`, `countAmmo`, `consume`.
- `ProfileData.loadout.quickSlots: { [key]: uid }`.

## Item instance rules
- Magazine instance: `rounds: { string }` ammo item ids, bottom → top; `rounds[#rounds]` fires next. Missing `rounds` = empty.
- Weapon instance: `mag: ItemInstance?` (a magazine instance), `chambered: string?` (ammo id).
- Armor/helmet instance: `durability: number?` (nil = full, `def.armor.durability`).
- Medical instance: `resource: number?` (nil = full, `def.med.resource`).

## Server modules and ownership

| Owner | Files |
|---|---|
| Weapons agent | `src/shared/Magazine.luau` (+ `tests/Magazine.spec.luau`), `src/shared/Weapons.luau`, `src/raid/server/Combat.luau`, new `src/server/MagLoading.luau`, `LootSpawner.luau` (mags/ammo variants in loot), `src/shared/LootTables.luau` |
| Health agent | new `src/raid/server/RaidHealth.luau`, new `src/raid/server/Movement.luau`, new `src/shared/Weight.luau` (+ tests), new `src/server/ItemUse.luau` |
| Client agent | everything under `src/client/`, `src/raid/client/`, `src/hideout/client/` |
| Lead (integration) | `src/raid/server/main.server.luau`, `src/hideout/server/main.server.luau`, `Inventory.luau`, `PlayerData.luau`, `Types.luau`, `Items.luau`, `Remotes.luau`, `tests/run.luau` |

If you need a change in a file you don't own, describe it precisely in your report (file, function, exact code) instead of editing. Register your new spec files by telling the lead; do not edit `tests/run.luau`.

## Cross-module API (server)

`RaidHealth` (Health agent):
- `RaidHealth.start()`; `RaidHealth.init(player)` on spawn (fresh `Health.new()` each raid, energy/hydration carried later); `RaidHealth.remove(player)`.
- `RaidHealth.get(player): Health.HealthState?`
- `RaidHealth.applyBulletHit(victim: Player, hitboxName: string, ammoId: string, fromPosition: Vector3) -> { died: boolean, penetrated: boolean, ricochet: boolean, part: BodyPart? }` — finds the victim's armor covering that part (helmet for head, armor slot otherwise), runs `Ballistics.resolve`, reduces armor durability, applies `Health.applyHit`, pushes `HealthState` and `DamageTaken`, and when `died` sets the character `Humanoid.Health = 0` (the existing death flow in main.server then drops the body).
- `RaidHealth.applyNpcHit(model, hitboxName, ammoId)` — for non-player humanoids (future AI): plain `Humanoid:TakeDamage` with part multipliers.
- `RaidHealth.onDied(callback)` optional.
- Humanoid.Health mirrors total HP fraction × 100 (for nameplates/AI), MaxHealth 100; real state is the Health module.
- Fall damage: legs take damage on `Humanoid.StateChanged` Landed when fall speed > threshold, with fracture chance.

`ItemUse` (Health agent): handles `UseItem`, `UseQuickSlot`, `SetQuickSlot`, `CancelAction`. Timed use: fire `ActionProgress(label, seconds)`, wait, re-validate (item still on player, player alive, not cancelled, no other action), then apply via `Health.useMed` / `Health.eat`, decrement `resource` (remove the item when 0), push inventory via the callback passed to `ItemUse.start({ pushInventory = fn, getHealth = fn, ... })`. Movement slows to walk while using meds. One timed action per player at a time — expose `ItemUse.busy(player)` and `ItemUse.beginAction(player, label, seconds, onDone) -> boolean` so MagLoading can share the same single-action lock.

`Movement` (Health agent): server-owned WalkSpeed from base 12 / sprint 18 × `Health.moveSpeedMultiplier` × weight factor × armor speedPenalty; leg stamina (drains while sprinting, regen when not, faster drain when overweight); fires `Movement` state to the client; handles `Sprinting` intent. `Weight.luau` (pure): total carried kg from item defs incl. nested contents, mags with rounds, stacks; thresholds: over 25 kg slower, over 45 kg no sprint, over 60 kg crawl speed.

`MagLoading` (Weapons agent): `LoadMag` / `UnloadMag` functions. Uses `ItemUse.beginAction`-style lock (require `ServerScriptService.Common.ItemUse` lazily — it is under `src/server/`), 0.35 s per round loading, 0.25 s per round unloading, re-checking each step that ammo stack and mag are still on the player. Works in the hideout too (both places).

`Combat` (Weapons agent): fire from the chambered round; after firing, chamber the next round from the mag (pop top). Reload = swap to the fullest compatible mag found in rig → pockets → backpack (the old mag goes back into the spot the new one came from, or anywhere free on the player; if no space it drops... keep it simple: goes where the new one was). Tactical reload keeps the chambered round. Empty-chamber reload costs +0.5 s (chamber the round). `WeaponState` payload: `{ equipped, itemId, magDefId?, chambered: boolean, magCount?: number (server-exact; client shows approximate), magCapacity, reloading }`. `CheckWeapon` returns `{ magDefId, approx: "full" | "most" | "half" | "few" | "empty", chambered: boolean, chamberedAmmo: string? }`. Hits on players go through `RaidHealth.applyBulletHit` (require lazily from `script.Parent.RaidHealth`), on other humanoids through `RaidHealth.applyNpcHit`. `ShotFired` stays the same.

## Client contract
- `HealthState` payload = `Health.snapshot` table.
- `Movement` payload: `{ walkSpeed, sprintSpeed, canSprint, stamina (0..1), weight, weightLimit }`.
- Inventory view: `slots` keyed by slot name (`primary, holster, helmet, armor, rig, backpack`), `quickSlots`, containers `rig, pockets, backpack, secure, stash`.
- Using a med: open the health panel (in the inventory screen, a body silhouette with 7 parts), drag a med onto a body part or right-click item → "Use" then click a part. Food/drink: right-click → Use. Quick slots 4–9 show at the bottom when held keys pressed.
- Mag loading: drag an ammo stack onto a magazine → `LoadMag`; right-click a mag → "Unload" → `UnloadMag`. Progress bar from `ActionProgress`. Esc/movement-key cancel sends `CancelAction`.
- HUD: no constant health bar. Small body silhouette bottom-left appears for 5 s after a change, while any effect is active, or when Tab is open; icons for bleed (light/heavy), fracture, pain, low energy, low hydration. Screen effects: pain = slight blur + desaturation, heavy bleed = red vignette pulse, low HP = muffled audio cue later. Damage direction indicator from `DamageTaken`.
- Style: `src/client/Theme.luau` (dark military). Original look; no copying any other game's UI.
