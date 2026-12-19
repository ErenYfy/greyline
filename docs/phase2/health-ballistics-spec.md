# Phase 2 spec: Health and Ballistics modules

Two **pure** Luau modules (no Roblox services, no `game`, no `Instance`), so they run under Lune tests and on the server.
Both use `--!strict`, tabs, string requires like `require("./Types")`, and take randomness as an injected `rng: () -> number` (returns 0..1) so tests are deterministic.
Follow the style of `src/shared/Grid.luau` and `src/shared/Ammo.luau`. Must pass `stylua --check`, `selene` (std roblox) and luau-lsp strict.

Types already exist in `src/shared/Types.luau`: `BodyPart`, `ArmorDef`, `MedKind`, `MedDef`. Ammo stats: `src/shared/Ammo.luau` (`AmmoStats`).

---

## 1. `src/shared/Health.luau`

### Data

```luau
export type PartState = {
	hp: number,
	max: number,
	lightBleed: boolean,
	heavyBleed: boolean,
	fracture: boolean, -- arms and legs only
}
export type HealthState = {
	parts: { [Types.BodyPart]: PartState },
	energy: number, -- 0..100
	hydration: number, -- 0..100
	painUntil: number, -- time until which recent-hit pain lasts
	painkillerUntil: number,
	dead: boolean,
}
export type HitInfo = {
	damage: number,
	lightBleedChance: number, -- 0..1
	heavyBleedChance: number,
	fractureChance: number,
}
```

Max HP: head 35, thorax 85, stomach 70, leftArm 60, rightArm 60, leftLeg 65, rightLeg 65.
`Health.PARTS` = frozen ordered list `{ "head", "thorax", "stomach", "leftArm", "rightArm", "leftLeg", "rightLeg" }`.
A part is **destroyed** when `hp <= 0`.

### Functions

- `Health.new(): HealthState`: full HP, energy 100, hydration 100, no effects, painUntil 0, painkillerUntil 0.
- `Health.partFromHitbox(name: string): BodyPart?`: Roblox R15/R6 part names. `Head`→head, `UpperTorso`/`Torso`/`HumanoidRootPart`→thorax, `LowerTorso`→stomach, `LeftUpperArm`/`LeftLowerArm`/`LeftHand`/`Left Arm`→leftArm, same for right, `LeftUpperLeg`/`LeftLowerLeg`/`LeftFoot`/`Left Leg`→leftLeg, same for right. Anything else → nil.
- `Health.applyHit(state, part, hit: HitInfo, now: number, rng): HitResult` where
  `export type HitResult = { died: boolean, newEffects: { string } }` (effect names: `"lightBleed"`, `"heavyBleed"`, `"fracture"`, `"destroyed"`).
  1. If `state.dead`, return `{ died = false, newEffects = {} }` and change nothing.
  2. Damage the part (`damageInternal` below). Set `painUntil = math.max(painUntil, now + 15)` when damage > 0.
  3. Roll effects only if damage > 0 and the part was not already destroyed before the hit: one `rng()` each, in this order: heavy bleed (`rng() < heavyBleedChance`), then light bleed only if no heavy bleed was added this hit, then fracture (arms and legs only). Already-present effects are not re-added and not reported. A part reaching 0 in this hit reports `"destroyed"`.
- **Damage rule (`damageInternal`, local):**
  - head or thorax reaching 0 → `dead = true`, hp clamped to 0.
  - other part: subtract from hp; any amount beyond 0 (or the whole amount if it was already 0) is **spilled**: `overflow * 0.7` split evenly across all parts that still have hp > 0 (including head and thorax). Spill can kill via head/thorax. Spill does not cascade further (a spilled share that takes a part below 0 just clamps it to 0, except head/thorax which kills).
- `Health.tick(state, dt: number, now: number): boolean` (true if the player died this tick):
  - Light bleed: 0.4 HP/s on that part; heavy bleed: 1.2 HP/s (both if both). Bleeds on a destroyed part spill per the damage rule.
  - Energy drops 0.05/s, hydration 0.07/s, clamped at 0.
  - Energy at 0: 0.15 HP/s; hydration at 0: 0.3 HP/s; this damage is split evenly across parts with hp > 0 (no spill multiplier).
  - Does nothing if dead.
- `Health.isDead(state): boolean`.
- `Health.inPain(state, now): boolean`: `now < painkillerUntil` → false. Otherwise true if `now < painUntil`, any fracture, or any destroyed part.
- `Health.moveSpeedMultiplier(state, now): number`: start 1. Per leg: fracture ×0.8, destroyed ×0.7 (destroyed wins over fracture for the same leg). Hydration 0 → ×0.9. Clamp ≥ 0.4.
- `Health.canSprint(state): boolean`: false if any leg is fractured or destroyed, or energy or hydration is 0.
- `Health.swayMultiplier(state, now): number`: start 1. Each arm fractured ×1.35 or destroyed ×1.6; `inPain` ×1.25.
- `Health.total(state): (number, number)`: sum of hp and sum of max.

### Medical (each returns how much of the item's resource was used; 0 means nothing to do)

`part` is optional; when nil, pick the first matching part in `Health.PARTS` order.

- `Health.bandage(state, part?): number`: removes a light bleed. Uses 1.
- `Health.tourniquet(state, part?): number`: removes a heavy bleed. Uses 1.
- `Health.splint(state, part?): number`: removes a fracture. Uses 1.
- `Health.painkiller(state, now, duration): number`: sets `painkillerUntil = now + duration`. Uses 1.
- `Health.medkit(state, budget: number, part?): number`: heals HP on parts that are **not destroyed**, up to `budget` total. Also removes light bleeds on healed parts at a cost of 15 from the budget each (only if the budget allows). Order: given part first, else head, thorax, stomach, then limbs. Returns HP + bleed cost used.
- `Health.surgery(state, part): number`: only on a destroyed part that is not head/thorax: sets hp 1, `max = math.max(1, math.floor(max * 0.7))`, clears its bleeds and fracture. Uses 1.
- `Health.useMed(state, med: Types.MedDef, resourceLeft: number, now, part?): number`: dispatches on `med.kind` (medkit uses `resourceLeft` as budget, painkiller uses `med.duration or 240`).
- `Health.eat(state, energy: number, hydration: number)`: adds, clamps 0..100.

### Snapshot for the client

`Health.snapshot(state, now)` returns a plain table: `{ parts = { [part] = { hp, max, lightBleed, heavyBleed, fracture } }, energy, hydration, pain = inPain, painkiller = now < painkillerUntil, dead }`, with hp values rounded to 1 decimal.

### Tests: `tests/Health.spec.luau` (register in `tests/run.luau`)

At least: new state totals 440; partFromHitbox mapping; thorax lethal hit; arm overflow spill math (e.g. 60-hp arm takes 80 → arm 0, 20 × 0.7 = 14 split over 6 parts); hit on a destroyed limb spills everything; bleed and fracture rolls with a scripted rng; no fracture on thorax; tick drains bleeds, energy and hydration; starvation damage; medkit budget and order; surgery rules; inPain with painkiller; moveSpeedMultiplier and canSprint.

---

## 2. `src/shared/Ballistics.luau`

```luau
export type ArmorState = { def: Types.ArmorDef, durability: number }
export type HitOutcome = {
	penetrated: boolean,
	ricochet: boolean,
	bodyDamage: number,
	armorLoss: number, -- durability to remove from the armor piece
	lightBleedChance: number,
	heavyBleedChance: number,
	fractureChance: number,
}
```

- `Ballistics.resolve(ammo: Ammo.AmmoStats, part: Types.BodyPart, armor: ArmorState?, rng): HitOutcome`
  - **No armor, or armor that does not list `part` in `zones`, or durability <= 0:** penetrated, bodyDamage = ammo.damage, armorLoss 0.
  - **Armor:** `durFrac = durability / def.durability` (clamped 0..1). `protection = def.class * 10 * (0.4 + 0.6 * durFrac)`.
    1. Ricochet (only if `def.ricochet`): chance `def.ricochet * clamp(1 - ammo.penetration / 80, 0, 1)`; roll `rng()`. On ricochet: bodyDamage 0, armorLoss `ammo.armorDamage * 0.5`, no effects, penetrated false.
    2. Penetration chance `clamp(0.5 + (ammo.penetration - protection) / 20, 0.03, 0.97)`; roll `rng()`.
    3. Penetrated: bodyDamage `ammo.damage * (1 - 0.25 * clamp(protection / 60, 0, 1))`, armorLoss `ammo.armorDamage`.
    4. Blocked: bodyDamage `ammo.damage * (0.08 + 0.03 * (6 - def.class))` (blunt trauma), armorLoss `ammo.armorDamage * 0.85`.
  - **Effect chances** (only when penetrated, else all 0):
    `lightBleedChance = clamp(bodyDamage / 110, 0, 0.5) * ammo.bleed`, clamped to ≤ 0.9
    `heavyBleedChance = clamp(bodyDamage / 380, 0, 0.22) * ammo.bleed`, clamped to ≤ 0.5
    `fractureChance` = arms and legs only: `clamp(bodyDamage / 240, 0, 0.3) * ammo.fracture`; others 0.
  - Exactly the rng calls described: ricochet roll only when `def.ricochet` is set and the armor applies; penetration roll only when the armor applies.
- `Ballistics.toHitInfo(outcome): Health.HitInfo` convenience (require `./Health` is fine since both are shared).

### Tests: `tests/Ballistics.spec.luau` (register in `tests/run.luau`)

Unarmored hit; zone not covered; armor durability 0; high-pen vs class 2 penetrates with rng 0.9; low-pen vs class 5 blocked with rng 0.1 and blunt damage; durability lowers protection; ricochet on helmet with scripted rng order; fracture chance only on limbs; chance clamps.
