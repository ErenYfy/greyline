# GREYLINE: design doc and phased plan

*Working title. An original extraction shooter for Roblox. Nothing here uses Escape from Tarkov names, maps, factions, art, sounds or UI.*

Status: **draft for Eren's approval** (2026-12-19)

---

## 1. Pitch

You are a contractor working the quarantine line around **Halvard**, an abandoned industrial town that emptied out after a chemical plant incident. You pick gear from your stash, go in, take what you can, and get out before the window closes. Everything you carry in and everything you find is at risk until you reach an extraction point. Die and you keep only your secure container.

Tone: grounded, tense, quiet. Long silences broken by footsteps and distant gunfire. Gritty realism, no cartoon look.

## 2. Core loop

1. **Hideout** (lobby place): stash, loadout, traders, flea market, quests, party up.
2. **Deploy**: pick a map and queue solo or with a squad (up to 4). A reserved raid server fills to 8–16 players.
3. **Raid** (raid place, 35 min timer): loot buildings, crates and bodies; fight AI Drifters, the map boss and other players.
4. **Extract** at one of 4–6 extracts before time runs out.
5. **Result**: extracted means you keep everything. Death or time-out means you lose everything carried except the secure container. Back to the hideout.

## 3. Factions (all original)

| Who | Role |
|---|---|
| **Contractors** | Players. PvPvE: every raid has players and AI. No PvE-only or practice mode. |
| **Drifters** | AI scavengers. Mixed gear, patrol in loose groups of 1–3, hostile to everyone. |
| **The Foreman + Yard Crew** | Map boss and 3 guards. Holds the factory. Heavy armor, good loot, coordinated. |

## 4. Maps

**Map 1: Halvard** (medium, about 2,000 × 2,000 studs, roughly 560 m across). See the top-down plan image for approval before any building starts.

- Zones: chemical factory (boss), rail and warehouse yard, apartment blocks, main street and shops, gas station, sawmill and forest edge, canal and docks.
- Landmarks visible from far away: factory smokestacks, water tower, radio mast, canal bridge.
- Multiple routes between every zone (street, rail line, forest path, canal bank, rooftops/tunnels).
- 8 spawn points around the edge; spawns rotate so squads never spawn in sight of each other.
- **6 extracts:**
  1. **Rail Tunnel** (east): always open.
  2. **Logging Road** (northwest): always open.
  3. **Canal Barge** (south): random, open in about half of raids; you see whether it is open at raid start.
  4. **Factory Freight Gate** (north): needs the *Freight Gate Key* (found in the raid or bought).
  5. **South Checkpoint** (southeast): pay a bribe of 3,000 Marks from your raid money.
  6. **Radio Mast Pickup** (west hill): use a *Field Radio* item at the mast; pickup arrives 60 s later and you must hold the spot.

Later maps only after Halvard is polished.

## 5. Inventory and stash

- **Grid inventory**, items have sizes (pistol 2×1, rifle 5×2, ammo box 1×1, armor 3×3 and so on). Rotate with R.
- Equipment slots: primary, secondary, holster, helmet, body armor, chest rig, backpack, pockets (4 × 1×1), **secure container** (2×2 to start, upgradeable via quests).
- Containers nest (rig and backpack have their own grids; cases inside the stash).
- **Stash**: 10 × 30 grid to start, 4 upgrade levels to 10 × 70.
- Server owns all inventory state. The client only sends intents ("move item X to slot Y"); the server validates and replies.

## 6. Weapons and ammo

A large roster is the goal (many guns per class, added in batches). The first batch is six original weapons, each with its own model and sound:

| Type | Name (working) | Notes |
|---|---|---|
| Pistol | **P9 Warden** | 9 mm, 15-round mag |
| SMG | **K-45 Bramble** | .45, fast fire, low pen |
| Rifle | **AR-556 Sentry** | 5.56 mm, most moddable |
| Shotgun | **M12 Harrow** | 12 gauge pump, buckshot or slug |
| DMR | **SR-308 Longrun** | 7.62 mm semi-auto |
| Sniper | **B-338 Ridge** | .338 bolt action |

- **Mods are a part tree** (genre depth, data-driven): every gun is built from parts (barrel, gas block, handguard, pistol grip, stock, buttpad, charging handle, mounts, optics, muzzle devices, foregrips, rail pieces, tactical devices). Each part fills a slot and can add its own slots (a long handguard adds more rails, a riser adds an optic slot, a scope adds a piggyback dot). Each part says which guns, platforms or parent parts it fits, and some conflict with others, so many attachments only fit some guns. Required parts (barrel, handguard...) must be present to fire. Parts change recoil, ergonomics, ADS speed, accuracy, velocity, weight and loudness. Adding a gun or a part is a data entry (see docs/phase4/contracts.md, "Mod tree"). First batch: 50 parts; many more come with each new gun batch.
- **More guns** arrive in later batches (more pistols, SMGs, rifles, DMRs, shotguns, snipers, LMGs), each with its own parts and some cross-platform parts.
- **Ammo**: 2–4 types per caliber with damage, penetration, armor damage and speed. Example 5.56: soft-point (high flesh damage, low pen), FMJ (middle), AP (high pen, low flesh damage).
- **Magazines** are real items: load rounds by hand in the inventory (takes time), and a mag can hold mixed ammo in order.
- Hits: server-side raycast validation with lag compensation (rewind player hitboxes to shot time, check distance, line of sight, fire rate and ammo).

## 7. Health, armor and survival

- **Body parts**: head, thorax, stomach, left/right arm, left/right leg, each with its own HP. Head or thorax at zero is death. Other parts at zero are "destroyed" and spill damage to the rest.
- **Status effects**: light bleed, heavy bleed, fracture (legs: slow and no sprint; arms: more sway), pain (screen effects, shaky aim).
- **Medical items**: bandage (light bleed), tourniquet (heavy bleed), splint (fracture), painkillers, medkits (heal HP), surgery kit (restore a destroyed part).
- **Armor** classes 1–6, durability that drops with each hit, chance to block depends on ammo pen vs class and current durability. Helmets protect the head with ricochet chance.
- **Hunger and hydration** drop over the raid; low levels slow stamina regen and then do damage. Food and drink are loot.
- Status is shown subtly: a small body silhouette when hurt, icons only when an effect is active.

## 8. AI

- **Drifters**: patrol routes between points of interest, investigate gunshots and footsteps (sound with distance and occlusion), take cover when shot, flank with a partner, loot bodies, and sometimes surrender-shout and flee when low. Different gear tiers.
- **The Foreman**: tough, armored, uses a shotgun, pushes aggressively with 3 guards who hold angles and suppress. Spawns at the factory in most raids.
- Built with a simple behavior tree on the server, NPC pathfinding with precomputed cover points per map. AI count scales with player count to keep performance stable.

## 9. Progression and economy

- **Currency**: Marks (main), plus one foreign currency for one trader.
- **Traders** (4 at launch, all original): *Quartermaster* (weapons, ammo), *Doc Ilse* (medical, food), *Tinker* (mods, tools), *Broker* (barter trades, keys, uses the foreign currency). Each has **reputation levels 1–4** that unlock better stock, raised by quests and spending.
- **Quests**: fetch, kill, find-in-raid, place-item, extract-from-X. Rewards: money, rep, item unlocks.
- **Flea market**: player listings with a listing fee based on price vs base value. Unlocks at level 10. Only items found in raid can be listed (anti-abuse).
- **Levels** from XP (kills, loot, extracts, quests). **Skills** that improve with use (Endurance, Strength, Recoil Control, Medic, Search speed and so on), capped and decaying slowly.

## 10. Squads and matchmaking

- Party up to 4 in the hideout. Leader queues; everyone in the party goes to the same raid server and spawns together.
- Matchmaking per map: collects parties until 8–16 players or a 60 s timeout (minimum players can be lower while the game is small), then `TeleportService:ReserveServer` + `TeleportAsync` the group.

## 11. Camera, feel, audio and UI

- **First person only** (Eren, 2026-12-19). No third-person mode.
- Characters are **R15 in-game operators**, not the player's Roblox avatar: everyone plays a plain operator built from a fixed HumanoidDescription. On first join the player picks one of a few basic operator presets (saved in the profile). **Cosmetics** (outfits, headwear, patches) are bought for looks only, never stats, and can have level or quest requirements (later phase; details to discuss). Players, Drifters and the boss all use R15; gear (vests, helmets, rigs, backpacks) is worn on top as accessories. Everything else (guns, map, lighting, sound) aims for a realistic look. Guns get properly modeled original meshes in Phase 4 (preview one first).
- When publishing: Game Settings → Avatar → R15 only.
- Weapon sway (mouse and movement), procedural recoil pattern plus random spread, inertia from weight, leaning (Q/E).
- 3D sounds with distance falloff and simple occlusion (muffled through walls), surface-based footsteps, distinct indoor/outdoor gunshot tails.
- Minimal HUD: ammo only when checked or reloading (no live counter, you check your mag), compass strip, raid timer only on request. Dark military menus with a restrained color palette.

## 12. Tech architecture

- **Two places in one experience**: `Hideout` (lobby) and `Raid_Halvard`. Shared code in `ReplicatedStorage/Shared`.
- **Rojo** project, Luau `--!strict` everywhere, **Selene** (lint) and **StyLua** (format), **luau-lsp** type check, all run in **GitHub Actions** on every PR.
- **Wally** for packages: ProfileStore, plus a small networking layer.
- **ProfileStore** for saves: stash, equipped loadout, money, level/XP, skills, trader rep, quests, flea listings. Raid state lives only on the raid server; on extract or death the raid server writes the result to the profile, using session locking so the hideout and raid never write at the same time.
- **Server-authoritative**: damage, hits, loot spawns and pickups, inventory, money, extracts, AI. Clients send intents only; every remote is rate-limited and validated.
- **StreamingEnabled** on the raid place, models grouped for streaming, LOD on props, AI and loot only simulated near players where possible. Target 60 fps on a mid-range PC.
- Item, weapon, ammo and loot tables are typed data modules, so balance is in one place.

## 13. Phased plan

Each phase ends with a pull request with screenshots, merged once checks pass.

| Phase | Goal | Done when |
|---|---|---|
| **0. Foundation** | Repo, Rojo project with the two places, Wally, ProfileStore, Selene, StyLua, luau-lsp, CI, networking + data modules skeleton. | CI green, both places build. |
| **1. Greybox raid** (playable) | Hideout with a basic stash grid and loadout. Teleport to a reserved raid server. Greybox Halvard blockout. First-person movement, 1 rifle + 1 pistol with server hit validation, basic HP. Loose loot and crates, grid inventory, bodies lootable. 2 always-open extracts, raid timer, death loses gear except secure container. Stash saved with ProfileStore. | You can gear up, raid, loot, extract and see the loot in your stash, or die and lose it. |
| **2. Gear depth** | Full slots (rig, backpack, pockets, nested containers), hand-loaded mags, ammo types and penetration, armor/helmets, body-part health, bleeds/fractures/pain, meds, hunger and hydration. | The survival and gear systems work end to end in the greybox. |
| **3. AI** | Drifters (patrol, hearing, cover, flank), the Foreman and guards, AI loot. | Raids feel alive with fair, readable AI. |
| **4. Gunplay and weapons** | All 6 weapons as properly modeled original meshes (one previewed first), modding UI, ADS, recoil, sway, lean, gunshot and footstep audio with falloff and occlusion. | Shooting feels good; mods visibly change handling. |
| **5. Halvard art pass** | Realistic buildings, props and foliage on the approved layout, Future lighting, atmosphere, fog, color grading, streaming and perf. **Preview shown before.** | Map looks finished and holds 60 fps on mid-range PC. |
| **6. Hideout and economy** | Polished menus, 4 traders with rep, quests, flea market with fees, stash upgrades, levels and skills. | Full meta loop between raids. |
| **7. Squads and matchmaking** | Parties up to 4, queue, 8–16 players per raid, all 6 extracts including key, payment, random and radio. | Friends can raid together in full lobbies. |
| **8. Hardening and polish** | Anti-cheat review of every remote, load tests, balance pass, bug sweep, onboarding. | Ready for a public test. |

## 13a. Full mechanics checklist (added 2026-12-19)

Eren wants the full depth of the hardcore extraction genre, done our own way. Everything below is folded into the phases. All names, numbers, UI and content stay original.

| Mechanic | Phase |
|---|---|
| Per-limb health (7 parts), per-limb bleeds/fractures, limb-targeted treatment, destroyed limbs and surgery | 2 |
| Weight and encumbrance (overweight slows, kills sprint, drains stamina faster) | 2 |
| Stamina for legs (sprint, jump) and arms (holding ADS) | 2 |
| Quick-use slots (keys 4-9 for meds, food, mags), item use timers that can be cancelled | 2 |
| Hand-loaded mags with mixed rounds, chambered round, check chamber and mag | 2 |
| Item examine: unknown items show "?" until examined (takes a few seconds) | 2 |
| Container search time, keys with limited uses, locked doors and stashes | 3 |
| Crouch (variable height), prone, lean and side-step peeks | 4 |
| Weapon durability, malfunctions (misfeed, jam) with clear actions, overheating on long bursts | 4 |
| Bullet drop and travel time, ammo speed, subsonic rounds with suppressors | 4 |
| Flashlights and lasers, night vision and thermal optics, headsets that boost footsteps | 4 |
| Grenades (frag, flash, smoke), tinnitus and flash blindness | 4 |
| Written callouts (no voices) and friendly-fire rules for squads | 4 / 7 |
| Day and night raids, weather (rain, fog) that affects sound and sight | 5 |
| Map boundary dangers (minefields, a sniper zone at the quarantine line) | 5 |
| Insurance: pay to get uninsured-but-not-looted gear back after a few hours | 6 |
| Hideout modules (generator, medbay, workbench, water filter, server rack) that craft and give passive income | 6 |
| Daily and weekly tasks, trader loyalty, barter trades, quest items | 6 |
| Drifter run: play as an AI drifter on a cooldown with a random kit, with a karma score | 6 |
| Skills that level from actions and decay; overweight trains Strength, etc. | 6 |
| Squad-only: shared extract requirement, friendly-fire penalties | 7 |
| Anti-cheat on every remote, speed and teleport checks, loot duplication checks | 8 |

## 14. What I need from you

- Approve or change this plan and the map layout.
- Approve the working title *Greyline* and map name *Halvard*, or give your own.
- Before Phase 1 can be tested live: create the experience in Roblox Creator Hub with two places (Hideout, Raid) and send me the place IDs, since publishing needs your Roblox account. Until then I build and test with Rojo against local place files.
- Screenshots need Roblox Studio running. I can take them on your computer through the linked device, or you can send them.
