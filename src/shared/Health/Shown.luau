--!strict
-- What others can see of how somebody is doing.
local Body = require("./Body")
local Zones = require("./Zones")

type Zone = Zones.Zone

local Shown = {}

-- How badly hurt, where the most, and which leg drags: below 0 the left one. In a
-- few steps, so that it is seldom sent.
export type Looks = { hurt: number, wound: Zone?, limp: number }

function Shown.of(body: Body.Body): Looks
	local hp, max = Body.total(body)
	local limp, worst, wound = 0, 0.3, nil :: Zone?
	for _, zone in Zones.list do
		local part = body.parts[zone]
		local gone = 1 - part.hp / math.max(part.max, 1)
		local pains = gone + (if part.broken then 0.5 else 0) + (if part.heavy then 0.4 else 0)
		if pains > worst then
			wound, worst = zone, pains
		end
		if (zone == "leftLeg" or zone == "rightLeg") and pains > 0.45 then
			local drags = math.min(1, pains)
			if drags > math.abs(limp) then
				limp = if zone == "leftLeg" then -drags else drags
			end
		end
	end
	if body.relief > 0 then
		limp *= 0.4
	end
	local hurt = math.clamp((1 - hp / max) * 1.6 - 0.15, 0, 1)
	return { hurt = math.round(hurt * 4) / 4, wound = wound, limp = math.round(limp * 4) / 4 }
end

return Shown
