--!strict
-- What is only true of one gun (Guns/Manners) makes it feel like itself and never better at everything.
local harness = require("./harness")
local Guns = harness.shared("Guns")
local Manners = harness.shared("Guns/Manners")

local WORSE = { climb = true, side = true, kick = true, tilt = true, aim = true, load = true } -- more of it is worse

return {
	["nobody is better or worse at everything"] = function()
		for id, own in Manners do
			assert(Guns.get(id), `no gun {id}`)
			local better, worse = 0, 0
			for what, share in own :: { [string]: number } do
				assert(share >= 0.6 and share <= 1.5, `{id}: {what} {share}`)
				local good = if WORSE[what] then share < 1 else share > 1
				better += if good then 1 else 0
				worse += if good then 0 else 1
			end
			assert(better > 0 and worse > 0, `{id}: {better} better, {worse} worse`)
			local both = math.sqrt((own.climb or 1) * (own.side or 1))
			assert(both > 0.94 and both < 1.06, `{id} climbs and wanders {both} times as much`)
		end
	end,
	["the approved AR-556 stays as it is"] = function()
		assert(Manners.ar556_sentry == nil)
	end,
}
