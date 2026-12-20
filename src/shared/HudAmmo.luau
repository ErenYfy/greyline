--!strict
-- Ammo readout for the raid HUD: one pip per carried magazine, filled by how
-- full it is, plus the big round count for the magazine in the gun. Pure
-- module.
--
-- Greyline never counts a magazine for the player. A magazine's fill is only
-- known roughly (Magazine.approx, the same words the inventory and a mag check
-- give), so by default every pip shows the middle of its rough band and the
-- count reads "~N". The magazine in the gun is tracked from the last estimate:
-- a mag check (T) or the reload that seated it sets it, shots the player fires
-- take it down (they pulled the trigger), rounds loaded add to it. With
-- Config.Hud.ExactAmmo the exact counts are shown instead.

local Magazine = require("./Magazine")

type Approx = Magazine.Approx

local HudAmmo = {}

-- Where in each rough band the estimate sits (fraction of capacity).
HudAmmo.APPROX_FRACTION = table.freeze({
	full = 1,
	most = 5 / 6,
	half = 1 / 2,
	few = 1 / 6,
	empty = 0,
} :: { [Approx]: number })

-- How many pips fit; extra magazines show as "+N".
HudAmmo.MAX_PIPS = 10

-- One magazine as the HUD sees it. `count` is the exact round count; with
-- `known` false only its rough band is used.
export type MagReading = {
	capacity: number,
	count: number,
	known: boolean,
	inGun: boolean,
}

export type Pip = {
	fill: number, -- 0..1
	current: boolean, -- the magazine in the gun
	estimated: boolean,
}

export type PipRow = {
	pips: { Pip },
	overflow: number, -- carried magazines that didn't fit
}

-- The round count a player would guess from a rough band: full and empty are
-- exact, anything else sits inside the band and never claims full or empty.
function HudAmmo.estimateCount(approx: Approx, capacity: number): number
	if capacity <= 0 or approx == "empty" then
		return 0
	elseif approx == "full" then
		return capacity
	end
	local guess = math.floor(capacity * HudAmmo.APPROX_FRACTION[approx] + 0.5)
	return math.clamp(guess, 1, math.max(1, capacity - 1))
end

-- Fill fraction of one pip.
function HudAmmo.fillOf(reading: MagReading): number
	if reading.capacity <= 0 then
		return 0
	end
	if reading.known then
		return math.clamp(reading.count / reading.capacity, 0, 1)
	end
	return HudAmmo.APPROX_FRACTION[Magazine.approxOf(reading.count, reading.capacity)]
end

-- Pip row, left to right: carried magazines fullest first, then the one in the
-- gun at the right end, next to the count. Past `maxPips` the emptiest carried
-- magazines are dropped and counted in `overflow`.
function HudAmmo.pips(readings: { MagReading }, maxPips: number?): PipRow
	local limit = maxPips or HudAmmo.MAX_PIPS
	local carried: { Pip } = {}
	local current: Pip? = nil
	for _, r in readings do
		local pip: Pip = { fill = HudAmmo.fillOf(r), current = r.inGun, estimated = not r.known }
		if r.inGun and current == nil then
			current = pip
		else
			pip.current = false
			table.insert(carried, pip)
		end
	end
	table.sort(carried, function(a: Pip, b: Pip): boolean
		return a.fill > b.fill
	end)
	local room = math.max(0, limit - (if current then 1 else 0))
	local pips: { Pip } = {}
	for i = 1, math.min(room, #carried) do
		table.insert(pips, carried[i])
	end
	if current ~= nil and limit > 0 then
		table.insert(pips, current)
	end
	return { pips = pips, overflow = #carried - math.min(room, #carried) }
end

-- The big number: "30" when known, "~25" when estimated, "-" without a mag.
function HudAmmo.countText(count: number?, estimated: boolean): string
	if count == nil then
		return "-"
	end
	local n = math.max(0, math.floor(count + 0.5))
	return if estimated then `~{n}` else tostring(n)
end

-- Estimate for the magazine in the gun.
export type Tracker = {
	magDefId: string?,
	capacity: number,
	lastCount: number?, -- last exact count the server sent (never shown when estimating)
	estimate: number?,
}

function HudAmmo.newTracker(): Tracker
	return { magDefId = nil, capacity = 0, lastCount = nil, estimate = nil }
end

-- A new weapon state. `swapped` is true when a reload just finished, so the
-- magazine in the gun may be a different one of the same kind.
function HudAmmo.observe(
	t: Tracker,
	magDefId: string?,
	count: number?,
	capacity: number,
	swapped: boolean
): Tracker
	if magDefId == nil or count == nil then
		return HudAmmo.newTracker()
	end
	local fresh = swapped or t.magDefId ~= magDefId or t.lastCount == nil or t.estimate == nil
	local estimate: number
	if fresh then
		-- The player felt the magazine as they seated it: its rough band.
		estimate = HudAmmo.estimateCount(Magazine.approxOf(count, capacity), capacity)
	else
		-- Shots fired come off, rounds loaded (tube shells) go on.
		local delta = count - (t.lastCount :: number)
		estimate = (t.estimate :: number) + delta
		if count == 0 then
			estimate = 0
		elseif count >= capacity then
			estimate = capacity
		end
		estimate = math.clamp(estimate, 0, capacity)
	end
	return { magDefId = magDefId, capacity = capacity, lastCount = count, estimate = estimate }
end

-- A mag check answered with a rough band: the estimate restarts from it.
function HudAmmo.checked(t: Tracker, approx: Approx): Tracker
	if t.magDefId == nil then
		return t
	end
	return {
		magDefId = t.magDefId,
		capacity = t.capacity,
		lastCount = t.lastCount,
		estimate = HudAmmo.estimateCount(approx, t.capacity),
	}
end

-- Raid clock text, mm:ss (minutes keep counting past 99).
function HudAmmo.clockText(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	return string.format("%02d:%02d", s // 60, s % 60)
end

return table.freeze(HudAmmo)
