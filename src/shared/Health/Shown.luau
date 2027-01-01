--!strict
-- What others can see of how somebody is doing.
local Body = require("./Body")
local Zones = require("./Zones")

type Zone = Zones.Zone

local Shown = {}

-- How badly hurt, where the most, and which leg and which arm are bad: below 0
-- the left one. In a few steps, so that it is seldom sent.
export type Looks = { hurt: number, wound: Zone?, limp: number, arm: number }

local DULLS = 0.4 -- what a painkiller leaves of a bad leg or arm
local SIDES: { [Zone]: { limb: "leg" | "arm", way: number } } = {
	leftLeg = { limb = "leg", way = -1 },
	rightLeg = { limb = "leg", way = 1 },
	leftArm = { limb = "arm", way = -1 },
	rightArm = { limb = "arm", way = 1 },
}

function Shown.of(body: Body.Body): Looks
	local hp, max = Body.total(body)
	local worst, wound = 0.3, nil :: Zone?
	local bad = { leg = 0, arm = 0 }
	for _, zone in Zones.list do
		local part = body.parts[zone]
		local gone = 1 - part.hp / math.max(part.max, 1)
		local pains = gone + (if part.broken then 0.5 else 0) + (if part.heavy then 0.4 else 0)
		if pains > worst then
			wound, worst = zone, pains
		end
		local side = SIDES[zone]
		if side and pains > 0.45 and math.min(1, pains) > math.abs(bad[side.limb]) then
			bad[side.limb] = math.min(1, pains) * side.way
		end
	end
	local dulled = if body.relief > 0 then DULLS else 1
	local function steps(share: number): number
		return math.round(share * 4) / 4
	end
	local hurt = math.clamp((1 - hp / max) * 1.6 - 0.15, 0, 1)
	return {
		hurt = steps(hurt),
		wound = wound,
		limp = steps(bad.leg * dulled),
		arm = steps(bad.arm * dulled),
	}
end

return Shown
