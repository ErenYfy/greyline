# Phase 3 spec: pure AI modules (BehaviorTree, Perception, AimModel)

Three **pure** Luau modules under `src/shared/` (no `game`, no Instances; plain numbers/tables plus Roblox value types only where noted, and those must be passed in, never constructed via services). `--!strict`, tabs, string requires (`require("./X")`), injected `rng: () -> number` where randomness is needed. Style like `src/shared/Health.luau` and `src/shared/Ballistics.luau`. Tests in `tests/<Name>.spec.luau` registered in `tests/run.luau`. Must pass `lune run tests/run`, `stylua --check src tests`, `selene src tests`, luau-lsp strict.

Vectors: use Luau's native `vector` type is NOT available in Roblox the same way; to stay runnable under Lune and Roblox, take positions as `{ x: number, y: number, z: number }` tables (`export type Vec3 = { x: number, y: number, z: number }`) defined in Perception.luau and reused by the others. The Roblox side converts Vector3 ↔ Vec3.

---

## 1. `src/shared/BehaviorTree.luau`

Tiny behavior-tree runtime for NPC brains. Status: `"success" | "failure" | "running"`.

```luau
export type Status = "success" | "failure" | "running"
export type Node<B> = { tick: (self: Node<B>, bb: B, dt: number) -> Status, reset: (self: Node<B>) -> () }
```
Constructors (all return `Node<B>`):
- `BT.action(fn: (bb: B, dt: number) -> Status, onReset: (() -> ())?)`
- `BT.condition(fn: (bb: B) -> boolean)` → success/failure.
- `BT.sequence(children)` — runs children in order, remembers the running child across ticks; failure resets it.
- `BT.selector(children)` — first child that does not fail; remembers running child; **reactive variant** `BT.reactiveSelector(children)` re-evaluates from the first child every tick and resets a previously running lower-priority child when a higher one succeeds/runs.
- `BT.inverter(child)`, `BT.succeeder(child)`.
- `BT.cooldown(seconds, child)` — after the child returns success, fails for `seconds` of accumulated dt.
- `BT.timeout(seconds, child)` — fails (and resets child) if child keeps running longer than `seconds`.
- `BT.repeatUntilFail(child)`.
Every node's `reset` resets its children.

Tests: ordering, running memory, reactive preemption resets the lower branch, cooldown and timeout timing with fake dt.

## 2. `src/shared/Perception.luau`

```luau
export type Vec3 = { x: number, y: number, z: number }
export type Senses = { viewDistance: number, fovDegrees: number, peripheralDistance: number, hearingMultiplier: number }
```
- `Perception.DEFAULT: Senses` = `{ viewDistance = 320, fovDegrees = 120, peripheralDistance = 18, hearingMultiplier = 1 }`.
- `Perception.inViewCone(eye: Vec3, look: Vec3 (unit), target: Vec3, senses): boolean` — within `peripheralDistance` always true (sensed close behind); else within `viewDistance` and angle ≤ fov/2.
- `Perception.visibility(distance, senses, light: number (0..1, 1 = daylight), targetStance: "stand" | "crouch" | "prone", targetMoving: boolean): number` → 0..1 how fast the target is noticed. Base `1 - (distance / viewDistance)^1.5` clamped 0..1; × light factor `0.35 + 0.65 * light`; stance ×1 / ×0.7 / ×0.45; moving ×1.25 (clamp 1). The caller assumes line of sight was already checked.
- `Perception.noticeRate(visibility): number` — awareness per second = `visibility * 2.2` (so full visibility notices in ~0.45 s).
- Awareness accumulator: `Perception.newAwareness() -> { level: number (0..1), lastSeen: Vec3?, lastHeard: Vec3? }`; `Perception.updateAwareness(a, dt, seenRate: number?, seenPos: Vec3?)` — rises by `seenRate * dt` when seen (records lastSeen), decays by `0.15 * dt` otherwise; clamp 0..1. Thresholds `Perception.SUSPICIOUS = 0.35`, `Perception.ALERT = 1`.
- **Hearing:** sound kinds with base loudness in studs (distance at which an unoccluded listener just hears it): `gunshot = 420`, `suppressed = 110`, `sprint = 38`, `walk = 18`, `crouchWalk = 7`, `land = 30`, `reload = 14`, `door = 40`, `voice = 60`, `explosion = 600` (`Perception.LOUDNESS` frozen table). `Perception.heardStrength(kind, distance, occluders: number, senses): number` → 0..1: `loud = LOUDNESS[kind] * hearingMultiplier * 0.55^occluders`; `0` if distance ≥ loud else `1 - distance / loud`. `Perception.heardPositionError(strength): number` = studs of error radius = `(1 - strength) * 25 + 2` (the AI guesses where a sound came from; caller applies a random offset within this radius).

Tests: cone edges, peripheral, visibility factors, awareness rise/decay/clamp, hearing with occluders, unknown kind errors.

## 3. `src/shared/AimModel.luau`

How accurate an NPC is when it shoots. Original numbers; aim for fair, readable AI.

```luau
export type Skill = { reaction: number (s), baseSpread: number (deg), spreadPerStud: number (deg/stud), recoilControl: number (0..1), burst: number (max rounds per burst), burstPause: number (s) }
```
- `AimModel.TIERS: { [string]: Skill }` frozen: `rookie` (reaction 0.9, baseSpread 2.6, spreadPerStud 0.012, recoilControl 0.35, burst 3, burstPause 0.9), `regular` (0.6, 1.8, 0.008, 0.55, 4, 0.7), `veteran` (0.42, 1.1, 0.005, 0.75, 5, 0.55), `boss` (0.32, 0.9, 0.004, 0.85, 6, 0.45).
- `AimModel.spread(skill, distance: number, shotsInBurst: number, targetMoving: boolean, suppressed: boolean, painOrInjury: number (0..1)): number` (degrees) = `(baseSpread + spreadPerStud * distance) * (1 + (shotsInBurst-1) * 0.18 * (1 - recoilControl)) * (moving ? 1.35 : 1) * (suppressed ? 1.6 : 1) * (1 + painOrInjury * 0.8)`. Also the first shot after acquiring a target within `reaction * 1.5` seconds is handled by the caller via `firstShotPenalty()` → multiply by 1.5.
- `AimModel.firstShotPenalty(): number` = 1.5.
- `AimModel.sampleDirection(aim: Vec3 (unit), spreadDeg, rng): Vec3` — random direction within a cone of half-angle `spreadDeg` using uniform-in-disk sampling (sqrt radius) around `aim`; result is a unit vector. Must be correct for any aim direction (build an orthonormal basis; handle aim ≈ up/down).
- `AimModel.burstLength(skill, distance, rng): number` — integer 1..skill.burst; far targets (> 150 studs) cap at 2; < 30 studs allow full burst.
- `AimModel.aimPoint(targetCenter: Vec3, targetHead: Vec3, skill, rng): Vec3` — veterans/boss aim at head 30%/45% of the time, regular 12%, rookie 5%; otherwise centre mass.

Tests: tiers frozen and ordered by skill, spread monotonic in distance/burst, suppression and movement factors, sampleDirection stays within the cone (check 500 samples with a seeded LCG rng) and is unit length for aim straight up, burst caps by distance, aimPoint head ratio with scripted rng.
