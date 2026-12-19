# Phase 3 contracts: AI, boss, search and locks

Goal (PLAN.md §8, §13 Phase 3, §13a rows for Phase 3): raids feel alive with fair, readable AI. Drifters patrol, hear, notice, take cover, flank, flee; The Foreman and his Yard Crew hold the factory; AI carries and drops loot; containers take time to search; keys open locked doors and stashes. All original names and content.

Pure modules being written in parallel (code against them exactly; do not create them): `src/shared/BehaviorTree.luau`, `src/shared/Perception.luau`, `src/shared/AimModel.luau` — see `docs/phase3/ai-pure-spec.md`.

Already available: `Health` (per-limb), `Ballistics`, `HitZones`, `Ammo`, `Weapons`, `Magazine`, `Items`, `LootTables`, `Inventory`, `WorldContainers`, `RaidHealth`, `Combat`, `Movement`, `RaidPlayers`, `Greybox` (+ `HalvardLayout` data: buildings with names/rects, roads, forests, landmarks, spawns, extracts).

Server is authoritative for everything. Performance budget: ≤ 24 active NPCs; brains tick at 5–10 Hz (staggered), perception raycasts budgeted (≤ 60 raycasts per server frame total across all NPCs), pathfinding computed on demand with caching; NPCs far (> 600 studs) from every player tick at 1 Hz and skip perception.

## Ownership

| Owner | Files |
|---|---|
| **AI core agent** | new `src/raid/server/AI/Npc.luau` (entity + registry), `AI/NpcBody.luau` (rig creation, R15 via `Players:CreateHumanoidModelFromDescription`, network ownership to server, collision groups), `AI/Navigation.luau` (PathfindingService wrapper, waypoint following, stuck recovery, jump), `AI/Noise.luau` (sound event bus), `AI/Senses.luau` (vision with LOS raycasts using Perception; hearing with occlusion raycast count), `AI/CoverPoints.luau` (runtime generation of cover spots around building walls/crates/trees from the built map; query nearest cover hiding from a threat), `AI/NpcCombat.luau` (NPC firing with AimModel, mags/reload from its own loadout, server raycast, hits players via `RaidHealth.applyBulletHit` and NPCs via `Npc.applyBulletHit`), `AI/DrifterBrain.luau` (BehaviorTree for Drifters); **edit** `RaidHealth.applyNpcHit` to delegate to `Npc.applyBulletHit` (only that function); **edit** `Combat.luau` only to call `Noise.emit` for shots (one line) and to pass NPC hits through `Npc`; **edit** `Movement.luau` only to emit footstep noise (sprint/walk/land). Tests for any pure helpers you add. |
| **Boss + director agent** | new `src/raid/server/AI/Director.luau` (spawning schedule, scaling with player count, zones from HalvardLayout, caps, respawn waves at 4/12/20 min, despawn none), `AI/ForemanBrain.luau` + `AI/GuardBrain.luau` (boss behaviours), `src/shared/AILoadouts.luau` (pure: gear tiers for Drifters rookie/regular/veteran and the Foreman/Yard Crew, built from Items ids; returns item specs, tested), loot additions in `src/shared/LootTables.luau` for AI pockets/backpacks, **shotgun**: `M12 Harrow` (pump, 12ga) + ammo `ammo_12_buck` (8 pellets) and `ammo_12_slug` in `Items.luau`/`Ammo.luau` (add `pellets: number?` to AmmoStats, default 1) + `mag_m12_tube` (internal tube magazine item that can't be removed: simplest is a fixed 6-round mag item fixed in the weapon; document your choice) + `Weapons.luau` entry; **edit** `Combat.luau` for pellets (loop rays per pellet, one ShotFired per pellet or a batched event) and pump cycle time; NPC death → body container (`WorldContainers.create` with the NPC's gear, like player bodies). |
| **World agent** | **edit** `WorldContainers.luau`: search time (items hidden until revealed; reveal one item every 0.6–1.4 s depending on size while the player keeps the container open; revealed state per player-per-container; hidden items are sent as `{ hidden = true, w, h }` placeholders with no defId); new `src/raid/server/Locks.luau` (locked doors and locked stashes with keys: key items have `uses` (new optional `ItemDef.keyUses: number?` and `ItemInstance.usesLeft: number?`), key opens a specific lock id, a use is consumed on unlock, door stays unlocked for the raid; ProximityPrompt "Unlock (needs X)" / "Open"/"Close"); **edit** `Greybox.luau` to add real hinged/sliding door parts in door gaps (a few buildings locked: factory lab room with `key_factory_lab`, warehouse office with `key_yard_office`, one apartment with `key_apartment_3b`) plus 3 locked stashes with lab-tier loot; add the new keys to `Items.luau` and to loot tables (rare); client side of search: **edit** `src/client/InventoryScreen.luau` side panel to draw hidden placeholders and a "searching…" shimmer, using the new `SearchProgress` remote. |
| **Lead** | `main.server.luau` wiring, `Types.luau`, `Remotes.luau`, `tests/run.luau` merges, `PLAN.md`, review. If you need any change in a file you do not own, describe it exactly in your report. |

Shared-file rule: `Items.luau`, `Ammo.luau`, `LootTables.luau` and `Types.luau` may be touched by two agents. Only **append** new entries/fields; never reorder or reformat existing ones; the lead resolves merge conflicts.

## Cross-module APIs

`Noise` (AI core):
```luau
Noise.emit(position: Vector3, kind: string (Perception.LOUDNESS key), source: Instance? (character/model), team: string?)
Noise.listen(callback: (event: { position: Vector3, kind: string, source: Instance?, time: number }) -> ()) -> () -> ()  -- returns disconnect
```

`Npc` (AI core):
```luau
export type Faction = "drifter" | "yard"   -- players are their own faction; drifters and yard crew are hostile to players and to each other? → drifters ignore yard crew and vice versa (both hostile to players) to keep raids readable.
export type Npc = { id: string, model: Model, humanoid: Humanoid, root: BasePart, faction: Faction, kind: "drifter" | "foreman" | "guard", tier: string, health: Health.HealthState, loadout: { primary: ItemInstance?, holster: ItemInstance?, helmet: ItemInstance?, armor: ItemInstance?, rig: ItemInstance?, backpack: ItemInstance?, pockets: GridState }, brain: any, blackboard: any, alive: boolean }
Npc.spawn(spec: { kind, faction, tier, position: Vector3, loadout: <same shape>, brain: (npc) -> BrainHandle }) -> Npc
Npc.all() -> { Npc }; Npc.fromModel(model: Model) -> Npc?; Npc.count(faction?) -> number
Npc.applyBulletHit(npc, hitboxName: string, ammoId: string, fromPosition: Vector3, hitPosition: Vector3?, attacker: Player | Npc | nil) -> { died: boolean, penetrated: boolean, part: BodyPart? }  -- same armor/zone/limb logic as players (reuse Ballistics/HitZones/Health), and tells the brain it was shot (for cover/suppression)
Npc.onDied(callback: (npc: Npc, killer: Player | Npc | nil) -> ())
```
NPC models are named `Drifter`, `The Foreman`, `Yard Crew` with a `Humanoid` (DisplayName hidden: `HumanoidDisplayDistanceType.None`) so players' existing Combat raycast hits them; NPCs collide like players; network owner = server.

Brain handle: `{ tick: (dt) -> (), onShot: (from: Vector3) -> (), onNoise: (event) -> (), destroy: () -> () }`. DrifterBrain exports `DrifterBrain.new(npc) -> BrainHandle`. ForemanBrain/GuardBrain likewise; guards need a reference to their boss npc (pass via the spawn spec `leader: Npc?`).

`NpcCombat`: `NpcCombat.fireAt(npc, targetPos: Vector3, targetVelocity: Vector3?, skill: AimModel.Skill, opts) -> boolean`, `NpcCombat.reloadIfNeeded(npc) -> boolean`, `NpcCombat.hasAmmo(npc) -> boolean`. Uses the npc's equipped weapon and chambered/mag rounds exactly like players; fires `ShotFired` with shooterUserId 0.

`Director`: `Director.start(built: Greybox.Built)`; reads player count from `RaidPlayers.all()`.

Behaviour targets (readability over cheating): NPCs only know what they see or hear; they announce themselves when alerted (a short "voice" noise event the client could later play), give the player a short reaction window, fire in bursts, take cover after being shot, peek, and flank with a partner when the target stays in cover > 8 s; flee and hide when a leg is destroyed or HP < 25%; loot nearby bodies when calm; drifters patrol between building points in groups of 1–3. Foreman: pushes with the shotgun, never leaves the factory compound, guards hold angles around him and suppress (fire at last known position).

## Remotes
New (declared by the lead in `Remotes.luau`): toClient `SearchProgress` — `(containerId, revealedCount, totalCount)`.
NPC shots reuse `ShotFired(0, origin, hitPos, hitCharacter)`.

## Studio testing
`Config.Debug.StudioSpawnNpcs: boolean` (lead adds, default true): in Studio, the Director spawns a small group 40–80 studs from the first player after 8 s so AI can be seen quickly.
