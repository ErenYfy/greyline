--!strict
-- Client-side reading of the server's HealthState snapshot (Health.snapshot).
-- The client never decides health; it only turns the snapshot into colours,
-- flags and the local aim-sway multiplier.

local Theme = require(script.Parent.Theme)

export type PartSnapshot = {
	hp: number,
	max: number,
	lightBleed: boolean,
	heavyBleed: boolean,
	fracture: boolean,
}

export type Snapshot = {
	parts: { [string]: PartSnapshot },
	energy: number,
	hydration: number,
	pain: boolean,
	painkiller: boolean,
	dead: boolean,
}

export type Flags = {
	lightBleed: boolean,
	heavyBleed: boolean,
	fracture: boolean,
	destroyed: boolean,
	pain: boolean,
	lowEnergy: boolean,
	lowHydration: boolean,
}

local HealthView = {}

HealthView.PARTS = table.freeze({ "head", "thorax", "stomach", "leftArm", "rightArm", "leftLeg", "rightLeg" })

HealthView.LABELS = table.freeze({
	head = "Head",
	thorax = "Thorax",
	stomach = "Stomach",
	leftArm = "Left arm",
	rightArm = "Right arm",
	leftLeg = "Left leg",
	rightLeg = "Right leg",
} :: { [string]: string })

HealthView.LOW_ENERGY = 20
HealthView.LOW_HYDRATION = 20

local DESTROYED = Color3.fromRGB(28, 22, 22)

-- Colour of a part from its hp fraction: worn green -> brass -> dull red.
function HealthView.partColor(hp: number, max: number): Color3
	if hp <= 0 then
		return DESTROYED
	end
	local f = math.clamp(hp / math.max(max, 1), 0, 1)
	local c = Theme.Colors
	if f >= 0.5 then
		return c.Accent:Lerp(c.Good, (f - 0.5) * 2)
	end
	return c.Bad:Lerp(c.Accent, f * 2)
end

function HealthView.total(snap: Snapshot): (number, number)
	local hp, max = 0, 0
	for _, name in HealthView.PARTS do
		local p = snap.parts[name]
		if p ~= nil then
			hp += math.max(0, p.hp)
			max += p.max
		end
	end
	return hp, max
end

function HealthView.flags(snap: Snapshot): Flags
	local f: Flags = {
		lightBleed = false,
		heavyBleed = false,
		fracture = false,
		destroyed = false,
		pain = snap.pain and not snap.painkiller,
		lowEnergy = snap.energy < HealthView.LOW_ENERGY,
		lowHydration = snap.hydration < HealthView.LOW_HYDRATION,
	}
	for _, p in snap.parts do
		f.lightBleed = f.lightBleed or p.lightBleed
		f.heavyBleed = f.heavyBleed or p.heavyBleed
		f.fracture = f.fracture or p.fracture
		f.destroyed = f.destroyed or p.hp <= 0
	end
	return f
end

-- True while anything worth showing on the HUD is going on.
function HealthView.anyEffect(snap: Snapshot): boolean
	local f = HealthView.flags(snap)
	return f.lightBleed
		or f.heavyBleed
		or f.fracture
		or f.destroyed
		or f.pain
		or f.lowEnergy
		or f.lowHydration
end

-- Same factors as the server's Health.swayMultiplier, from the snapshot.
function HealthView.swayMultiplier(snap: Snapshot): number
	local m = 1
	for _, name in { "leftArm", "rightArm" } do
		local p = snap.parts[name]
		if p ~= nil then
			if p.hp <= 0 then
				m *= 1.6
			elseif p.fracture then
				m *= 1.35
			end
		end
	end
	if snap.pain and not snap.painkiller then
		m *= 1.25
	end
	return m
end

-- A short signature used to tell whether a new snapshot changed anything visible.
function HealthView.signature(snap: Snapshot): string
	local bits = {}
	for _, name in HealthView.PARTS do
		local p = snap.parts[name]
		if p ~= nil then
			table.insert(
				bits,
				`{math.floor(p.hp)}{if p.lightBleed then "l" else ""}{if p.heavyBleed then "h" else ""}{if p.fracture
					then "f"
					else ""}`
			)
		end
	end
	table.insert(bits, if snap.pain then "p" else "")
	return table.concat(bits, ",")
end

return HealthView
